'use strict';
const test = require('node:test');
const assert = require('node:assert');
const crypto = require('node:crypto');

// قاعدة بيانات وهمية في الذاكرة تدعم ما يستعمله المساهمون والاسترجاع والكاشير.
const tables = {};
let nextId = 1;
const DEFAULTS = {
  kashier_partners: { is_active: true },
  kashier_partner_products: { is_active: true, expires_on: null },
  kashier_partner_sales: { settlement_id: null },
};
function fakeQuery(name) {
  const rows = () => (tables[name] ||= []);
  const filters = [];
  let mode = 'select';
  let payload = null;
  let single = false;
  let limit = Infinity;
  let order = null;
  let offset = 0;
  let countHead = false;
  let conflict = null;
  const q = {
    select(_cols, opts = {}) { countHead = opts.count === 'exact' && opts.head === true; return q; },
    eq(c, v) { filters.push((r) => r[c] === v); return q; },
    neq(c, v) { filters.push((r) => r[c] !== v); return q; },
    is(c, v) { filters.push((r) => (r[c] ?? null) === v); return q; },
    ilike(c, v) { filters.push((r) => String(r[c] || '').toLowerCase() === String(v).toLowerCase()); return q; },
    gte(c, v) { filters.push((r) => String(r[c]) >= v); return q; },
    lte(c, v) { filters.push((r) => r[c] !== undefined && r[c] !== null && String(r[c]) <= v); return q; },
    lt(c, v) { filters.push((r) => String(r[c]) < v); return q; },
    gt(c, v) { filters.push((r) => r[c] !== undefined && r[c] !== null && String(r[c]) > v); return q; },
    in(c, v) { filters.push((r) => v.includes(r[c])); return q; },
    order(c, o = {}) { order = [c, o.ascending !== false]; return q; },
    limit(n) { limit = n; return q; },
    range(a, b) { offset = a; limit = b - a + 1; return q; },
    insert(p) { mode = 'insert'; payload = p; return q; },
    upsert(p, o = {}) { mode = 'upsert'; payload = p; conflict = String(o.onConflict || 'id').split(','); return q; },
    update(p) { mode = 'update'; payload = p; return q; },
    delete() { mode = 'delete'; return q; },
    maybeSingle() { single = true; return q; },
    then(resolve, reject) { return Promise.resolve().then(run).then(resolve, reject); },
  };
  function run() {
    if (mode === 'insert' || mode === 'upsert') {
      const list = Array.isArray(payload) ? payload : [payload];
      const out = [];
      for (const p of list) {
        if (mode === 'upsert' && rows().some((r) => conflict.every((c) => r[c] === p[c]))) continue;
        nextId += 1;
        const stamp = new Date(Date.now() + nextId).toISOString();
        const row = { ...(DEFAULTS[name] || {}), id: p.id || crypto.randomUUID(), created_at: stamp, updated_at: stamp, ...p };
        rows().push(row);
        out.push(row);
      }
      return { data: single ? out[0] || null : out, error: null };
    }
    let matched = rows().filter((r) => filters.every((f) => f(r)));
    if (countHead && mode === 'select') return { data: null, count: matched.length, error: null };
    if (mode === 'delete') {
      tables[name] = rows().filter((r) => !matched.includes(r));
      return { data: matched, error: null };
    }
    if (mode === 'update') {
      matched.forEach((r) => Object.assign(r, payload));
      return { data: single ? matched[0] || null : matched, error: null };
    }
    if (order) {
      const [c, asc] = order;
      matched = [...matched].sort((a, b) => (String(a[c]) < String(b[c]) ? -1 : 1) * (asc ? 1 : -1));
    }
    matched = matched.slice(offset, offset + limit);
    return { data: single ? matched[0] || null : matched, error: null };
  }
  return q;
}

const common = require('../supabase_repo/common');
common.resolvePhoneKey = async (p) => String(p);
common.assertSupabaseAdmin = () => ({ from: fakeQuery });
const market = require('../supabase_repo/kashier_market');
const partners = require('../supabase_repo/kashier_partners');

const MANAGER = market.actorOf(null);
const WORKER = { key: 'st1', name: 'سالم', role: 'stock' };
const CASHIER = { staffId: 'c1', displayName: 'علي', role: 'cashier' };

let storeNo = 10;
function freshStore() {
  for (const k of Object.keys(tables)) delete tables[k];
  const phone = `+96477000002${storeNo++}`;
  tables.merchant_profiles = [{ phone, store_name: 'الغيث', pos_enabled: true, pos_config: { selfManagedOrders: true } }];
  tables.merchant_products = [
    { id: 'm1', phone, name_ar: 'رز', price: 2000, stock_quantity: 0, barcode: '111', is_available: false, created_at: '2026-01-01', updated_at: '2026-01-01' },
  ];
  return phone;
}

/** بيع كما يفعله مسار POST /sales. */
async function sell(store, items, staff = null) {
  const ids = items.map((i) => i.productId);
  const [own, partnerItems] = await Promise.all([market.listStoreProductsByIds(store, ids), partners.saleProducts(store, ids)]);
  const { sale, duplicate } = await market.recordSale(store, staff, { id: `sale-${crypto.randomUUID()}`, items }, [...own, ...partnerItems]);
  if (!duplicate && sale.partnersTotal > 0) await partners.decrementSaleStock(store, sale);
  if (sale.partnersTotal > 0) await partners.recordSaleLines(store, sale);
  return sale;
}

test('مساهم: منتجه في الكاشير فقط، يُباع مع منتجات الماركت، ومبيعاته منفصلة بنسبته', async () => {
  const STORE = freshStore();
  const partner = await partners.createPartner(STORE, { name: 'أبو علي', commissionPct: 15 });
  await assert.rejects(partners.createPartner(STORE, { name: 'x', commissionPct: 10 }), /اسم المساهم/);
  await assert.rejects(partners.createPartner(STORE, { name: 'سعد', commissionPct: 150 }), /النسبة/);
  // موظف الإدخال يضيف مساهماً ويصل الإشعار للمدير.
  const byWorker = await partners.createPartner(STORE, { name: 'سعد', commissionPct: 12 }, WORKER);
  assert.equal(byWorker.commissionPct, 12);
  assert.match(JSON.stringify(tables.merchant_profiles[0].pos_config), /أضاف مساهماً جديداً: سعد/);

  const honey = await partners.createPartnerProduct(STORE, partner.id, { nameAr: 'عسل', price: 10000, quantity: 5 }, WORKER);
  assert.ok(honey.barcode);
  // الباركود لا يتكرر مع منتجات الماركت.
  await assert.rejects(
    partners.createPartnerProduct(STORE, partner.id, { nameAr: 'عسل 2', price: 1000, quantity: 1, barcode: '111' }, WORKER),
    /مسجّل لمنتج آخر/,
  );

  // يظهر في مزامنة الكاشير (لا في منتجات الماركت).
  const sync = await market.syncStoreProducts(STORE);
  const pos = sync.items.find((p) => p.id === honey.id);
  assert.equal(sync.count, 2);
  assert.deepEqual([pos.partnerId, pos.isAvailable, pos.stockQuantity], [partner.id, true, 5]);
  assert.equal((await market.listStoreProducts(STORE)).length, 1);

  tables.merchant_products[0].stock_quantity = 10;
  const sale = await sell(STORE, [
    { productId: 'm1', quantity: 2 },
    { productId: honey.id, quantity: 2 },
  ]);
  assert.deepEqual([sale.total, sale.storeTotal, sale.partnersTotal], [24000, 4000, 20000]);
  const line = sale.items.find((l) => l.partnerId);
  assert.equal(line.commissionPct, 15);
  assert.equal(tables.kashier_partner_products[0].stock_quantity, 3);

  // التقرير: مبيعات الماركت وحدها، والمساهمون منفصلون.
  const report = await market.buildReport(STORE, {});
  assert.deepEqual([report.totals.posTotal, report.totals.partnersTotal], [4000, 20000]);

  // النسبة الجديدة للمبيعات القادمة فقط.
  await partners.updatePartner(STORE, partner.id, { commissionPct: 20 });
  await sell(STORE, [{ productId: honey.id, quantity: 1 }]);
  const account = await partners.partnerAccount(STORE, partner.id);
  assert.deepEqual([account.qty, account.total, account.commission, account.net], [3, 30000, 3000 + 2000, 25000]);
  assert.deepEqual(account.stock.map((s) => s.qty), [2]);

  const list = await partners.listPartners(STORE);
  assert.deepEqual([list[0].soldTotal, list[0].net, list[0].stock], [30000, 25000, 2]);
  assert.deepEqual(await partners.listPartners(STORE, { full: false }), [
    { id: partner.id, name: 'أبو علي' },
    { id: byWorker.id, name: 'سعد' },
  ]);
});

test('تسوية المساهم: كشف ثابت ويبدأ الحساب من الصفر', async () => {
  const STORE = freshStore();
  const partner = await partners.createPartner(STORE, { name: 'أم محمد', commissionPct: 10 });
  const p = await partners.createPartnerProduct(STORE, partner.id, { nameAr: 'مخلل', price: 3000, quantity: 10 }, MANAGER);
  await sell(STORE, [{ productId: p.id, quantity: 4 }]);
  const account = await partners.partnerAccount(STORE, partner.id);
  await assert.rejects(partners.settlePartner(STORE, partner.id, { asOf: account.asOf, expectedTotal: 1 }, MANAGER), /تغيّر الحساب/);
  const st = await partners.settlePartner(STORE, partner.id, { asOf: account.asOf, expectedTotal: 12000, note: 'نقداً' }, MANAGER);
  assert.deepEqual([st.total, st.commission, st.net, st.items.length, st.items[0].qty], [12000, 1200, 10800, 1, 4]);
  const after = await partners.partnerAccount(STORE, partner.id);
  assert.deepEqual([after.total, after.items.length], [0, 0]);
  await assert.rejects(partners.settlePartner(STORE, partner.id, { asOf: after.asOf }, MANAGER), /لا مبيعات/);
  assert.equal((await partners.listSettlements(STORE, partner.id)).length, 1);
  assert.equal((await partners.getSettlement(STORE, st.id)).net, 10800);
});

test('بضاعة المساهم: استلام وإرجاع، وإيقاف المساهم يخفي منتجاته من البيع', async () => {
  const STORE = freshStore();
  const partner = await partners.createPartner(STORE, { name: 'خالد', commissionPct: 5 });
  const p = await partners.createPartnerProduct(STORE, partner.id, { nameAr: 'صابون', price: 1500, quantity: 3 }, MANAGER);
  await partners.movePartnerStock(STORE, p.id, { kind: 'in', quantity: 2 }, MANAGER);
  await assert.rejects(partners.movePartnerStock(STORE, p.id, { kind: 'out', quantity: 9 }, MANAGER), /5 فقط/);
  const out = await partners.movePartnerStock(STORE, p.id, { kind: 'out', quantity: 5 }, WORKER);
  assert.equal(out.stockQuantity, 0);
  const moves = await partners.listMoves(STORE, partner.id);
  assert.deepEqual(moves.map((m) => m.kind).sort(), ['in', 'in', 'out']);
  await partners.movePartnerStock(STORE, p.id, { kind: 'in', quantity: 1 }, MANAGER);
  await partners.updatePartner(STORE, partner.id, { isActive: false });
  assert.deepEqual(await partners.saleProducts(STORE, [p.id]), []);
  const [pos] = await partners.posProducts(await market.requirePosStore(STORE));
  assert.equal(pos.isAvailable, false);
});

test('invoice-linked return uses the database quote and updates cashier and report totals', async () => {
  const STORE = freshStore();
  tables.kashier_shifts = [{ id: 'sh1', merchant_phone: STORE, staff_id: 'c1', opening_cash: 5000, opened_at: '2000-01-01T00:00:00.000Z', closed_at: null }];
  tables.kashier_returns = [];
  const original = common.assertSupabaseAdmin;
  const quoted = {saleId:'sale-1',productId:'m1',quantity:1,unitPrice:1250,amount:1250};
  common.assertSupabaseAdmin = () => ({from:fakeQuery,rpc:async(name,args)=>{
    if(name==='kashier_invoice_return_quote')return {data:quoted,error:null};
    assert.equal(name,'kashier_commit_invoice_return');
    assert.equal(args.p_sale,'sale-1');assert.deepEqual(args.p_expected,quoted);
    const row={id:args.p_id,merchant_phone:STORE,staff_id:'c1',product_id:'m1',product_name:'Test product',qty:1,amount:1250,unit_price:1250,sale_id:'sale-1',created_at:new Date().toISOString()};
    if(!tables.kashier_returns.some(r=>r.id===row.id)){tables.kashier_returns.push(row);tables.merchant_products[0].stock_quantity+=1;tables.merchant_products[0].is_available=true;}
    return {data:{return:row,stockQuantity:tables.merchant_products[0].stock_quantity},error:null};
  }});
  try {
    await assert.rejects(market.recordReturn(STORE,CASHIER,{productId:'m1',quantity:1}),/الفاتورة الأصلية/);
    const body={saleId:'sale-1',productId:'m1',quantity:1,operationId:crypto.randomUUID(),confirmed:true,expected:quoted};
    const r=await market.recordReturn(STORE,CASHIER,body);
    assert.deepEqual([r.stockQuantity,r.return.amount],[1,1250]);
    assert.equal(tables.merchant_products[0].is_available,true);
    const shift=await market.currentShiftSummary(STORE,CASHIER);
    assert.deepEqual([shift.refundsTotal,shift.expectedCash],[1250,3750]);
    const report=await market.buildReport(STORE,{});
    assert.deepEqual([report.totals.returnsTotal,report.totals.returnsCount],[1250,1]);
  } finally {common.assertSupabaseAdmin=original;}
});
