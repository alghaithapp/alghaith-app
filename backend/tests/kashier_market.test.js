'use strict';
const test = require('node:test');
const assert = require('node:assert');

// قاعدة بيانات وهمية في الذاكرة تدعم ما يستعمله kashier_market.
const tables = {};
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
  const q = {
    select(_cols, opts = {}) { countHead = opts.count === 'exact' && opts.head === true; return q; },
    eq(c, v) { filters.push((r) => r[c] === v); return q; },
    neq(c, v) { filters.push((r) => r[c] !== v); return q; },
    is(c, v) { filters.push((r) => (r[c] ?? null) === v); return q; },
    gte(c, v) { filters.push((r) => String(r[c]) >= v); return q; },
    lt(c, v) { filters.push((r) => String(r[c]) < v); return q; },
    gt(c, v) { filters.push((r) => r[c] !== undefined && r[c] !== null && String(r[c]) > v); return q; },
    in(c, v) { filters.push((r) => v.includes(r[c])); return q; },
    order(c, o = {}) { order = [c, o.ascending !== false]; return q; },
    limit(n) { limit = n; return q; },
    range(a, b) { offset = a; limit = b - a + 1; return q; },
    insert(p) { mode = 'insert'; payload = p; return q; },
    update(p) { mode = 'update'; payload = p; return q; },
    maybeSingle() { single = true; return q; },
    then(resolve, reject) { return Promise.resolve().then(run).then(resolve, reject); },
  };
  function run() {
    if (mode === 'insert') {
      const row = { id: payload.id || `id${rows().length + 1}`, created_at: new Date().toISOString(), ...payload };
      if (name === 'kashier_pos_sales' && rows().some((r) => r.id === row.id)) {
        return { data: null, error: { message: 'duplicate key value violates unique constraint' } };
      }
      if (name === 'kashier_shifts') row.opened_at ||= new Date().toISOString();
      rows().push(row);
      return { data: single ? row : [row], error: null };
    }
    let matched = rows().filter((r) => filters.every((f) => f(r)));
    if (countHead && mode === 'select') return { data: null, count: matched.length, error: null };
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
let damageRpc;
common.resolvePhoneKey = async (p) => String(p);
common.assertSupabaseAdmin = () => ({ from: fakeQuery, rpc: (...args) => damageRpc(...args) });
const market = require('../supabase_repo/kashier_market');
const { verifyPin } = require('../supabase_repo/kashier_staff');

const STORE = '+9647700000027';
// الصلاحية إجبارية عند الإدخال والاستلام.
const EXP = new Date(Date.now() + 30 * 86_400_000).toISOString().slice(0, 10);
function reset() {
  for (const k of Object.keys(tables)) delete tables[k];
  tables.merchant_profiles = [
    { phone: STORE, store_name: 'الغيث', pos_enabled: true, pos_config: { selfManagedOrders: true } },
    { phone: '+9647700000099', store_name: 'آخر', pos_enabled: false, pos_config: {} },
  ];
}

test('أيام التقرير بتوقيت بغداد', () => {
  const r = market.dayRange('2026-12-03', '2026-12-04');
  assert.equal(r.startIso, '2026-12-02T21:00:00.000Z');
  assert.equal(r.endIso, '2026-12-04T21:00:00.000Z');
  assert.equal(market.baghdadToday(new Date('2026-12-03T22:30:00Z')), '2026-12-04');
  assert.throws(() => market.dayRange('2026-12-05', '2026-12-01'));
});

test('المدير ينشئ موظفين ويغيّر كلمة المرور ويوقف الحساب', async () => {
  reset();
  const ali = await market.createStaff(STORE, { displayName: 'علي', username: 'Ali1', password: '123456' });
  assert.equal(ali.username, 'ali1');
  await assert.rejects(market.createStaff(STORE, { displayName: 'آخر', username: 'ali1', password: '123456' }), /مستعمل/);
  await assert.rejects(market.createStaff(STORE, { displayName: 'قصير', username: 'sara', password: '123' }), /6/);
  await assert.rejects(market.createStaff(STORE, { displayName: 'مسافة', username: 'a b', password: '123456' }), /اسم المستخدم/);
  await assert.rejects(market.createStaff('+9647700000099', { displayName: 'س', username: 'x1x', password: '123456' }), /غير مفعّل/);

  const row = tables.kashier_staff[0];
  assert.ok(verifyPin('123456', row.pin_hash));
  assert.ok(!String(row.pin_hash).includes('123456'));

  const iat = Math.floor(Date.now() / 1000) + 2;
  await market.assertStaffTokenValid({ staffId: ali.id, iat, merchantPhone: STORE });
  await assert.rejects(
    market.assertStaffTokenValid({ staffId: ali.id, iat, merchantPhone: '+9647700000099' }),
    /انتهت/,
  );

  const issuedNow = Math.floor(Date.now() / 1000);
  await market.updateStaff(STORE, ali.id, { password: 'abcdef' });
  assert.ok(verifyPin('abcdef', row.pin_hash));
  // توكن صدر في الثانية نفسها قبل التغيير لم يعد صالحاً.
  await assert.rejects(market.assertStaffTokenValid({ staffId: ali.id, iat: issuedNow, merchantPhone: STORE }), /انتهت/);

  await market.updateStaff(STORE, ali.id, { isActive: false });
  const later = Math.floor(Date.now() / 1000) + 60;
  await assert.rejects(market.assertStaffTokenValid({ staffId: ali.id, iat: later, merchantPhone: STORE }), /انتهت/);
  await assert.rejects(market.updateStaff('+9647700000099', ali.id, { displayName: 'سرقة' }), /غير مفعّل/);
});

test('قفل الدخول بعد 5 محاولات خاطئة', () => {
  const key = market.loginLockKey(STORE, 'Ali1');
  market.clearLoginFailures(key);
  const now = Date.now();
  for (let i = 0; i < 4; i++) market.recordLoginFailure(key, now);
  market.assertNotLocked(key, now);
  market.recordLoginFailure(key, now);
  assert.throws(() => market.assertNotLocked(key, now), /محاولات كثيرة/);
  market.assertNotLocked(key, now + 11 * 60_000);
  market.clearLoginFailures(key);
});

test('طلب التطبيق: أول من يقبل يأخذه، والآخر لا يراه ولا يتصرف به', () => {
  const ali = { staffId: 'a', displayName: 'علي' };
  const sara = { staffId: 's', displayName: 'سارة' };
  const fresh = { statusKey: 'pending', payload: {} };
  assert.ok(market.visibleToStaff(fresh, ali) && market.visibleToStaff(fresh, sara));
  market.assertCanActOnOrder(fresh, ali, 'take');

  const taken = { statusKey: 'accepted', payload: { handledBy: market.actorStamp(ali) } };
  assert.ok(market.visibleToStaff(taken, ali));
  assert.ok(!market.visibleToStaff(taken, sara));
  assert.throws(() => market.assertCanActOnOrder(taken, sara, 'take'), /علي/);
  assert.throws(() => market.assertCanActOnOrder(taken, sara, 'continue'), /ليس من طلباتك/);
  market.assertCanActOnOrder(taken, ali, 'continue');
  market.assertCanActOnOrder(taken, null, 'continue'); // المدير

  const adjusted = { statusKey: 'pending', payload: { handledBy: market.actorStamp(ali) } };
  market.assertCanActOnOrder(adjusted, ali, 'take');
  assert.throws(() => market.assertCanActOnOrder(adjusted, sara, 'take'), /مع علي/);
  assert.equal(market.actorStamp(null).name, 'المدير');
});

test('قبول متزامن من موظفين: واحد فقط ينجح', async () => {
  const order = { statusKey: 'pending', payload: {} };
  const accept = (staff) =>
    market.withOrderLock('o1', async () => {
      market.assertCanActOnOrder(order, staff, 'take');
      await new Promise((r) => setTimeout(r, 5));
      order.statusKey = 'accepted';
      order.payload.handledBy = market.actorStamp(staff);
    });
  const results = await Promise.allSettled([
    accept({ staffId: 'a', displayName: 'علي' }),
    accept({ staffId: 's', displayName: 'سارة' }),
  ]);
  assert.deepEqual(results.map((r) => r.status).sort(), ['fulfilled', 'rejected']);
  assert.equal(order.payload.handledBy.staffId, 'a');
});

test('سعر البيع من منتجات المتجر لا من البرنامج', () => {
  const products = [{ id: 'p1', nameAr: 'رز', price: 2500 }];
  const { lines, total } = market.priceSale([{ productId: 'p1', quantity: 2, unitPrice: 1 }], products);
  assert.equal(total, 5000);
  assert.equal(lines[0].unitPrice, 2500);
  assert.throws(() => market.priceSale([{ productId: 'other-store', quantity: 1 }], products), /غير موجود/);
  assert.throws(() => market.priceSale([{ productId: 'p1', quantity: 0 }], products), /كمية/);
  assert.throws(() => market.priceSale([], products), /فارغة/);
});

test('الدوام والمبيعات والتقرير منفصلة لكل موظف', async () => {
  reset();
  const products = [
    { id: 'p1', nameAr: 'رز', price: 2000 },
    { id: 'p2', nameAr: 'سكر', price: 1000 },
  ];
  const aliRow = await market.createStaff(STORE, { displayName: 'علي', username: 'ali', password: '123456' });
  const saraRow = await market.createStaff(STORE, { displayName: 'سارة', username: 'sara', password: '123456' });
  const ali = { staffId: aliRow.id, displayName: 'علي' };
  const sara = { staffId: saraRow.id, displayName: 'سارة' };

  await assert.rejects(market.recordSale(STORE, ali, { items: [{ productId: 'p1' }] }, products), /افتح النظام/);
  await market.openStaffShift(STORE, ali, 10000);
  await market.openStaffShift(STORE, sara, 5000);
  assert.equal((await market.openStaffShift(STORE, ali, 999)).opening_cash, 10000);

  const first = await market.recordSale(STORE, ali, { id: 'sale-retry-0001', items: [{ productId: 'p1', quantity: 2 }] }, products);
  const again = await market.recordSale(STORE, ali, { id: 'sale-retry-0001', items: [{ productId: 'p1', quantity: 2 }] }, products);
  assert.equal(again.duplicate, true);
  assert.equal(again.sale.id, first.sale.id);
  await market.recordSale(STORE, ali, { items: [{ productId: 'p2' }], paymentMethod: 'card' }, products);
  await market.recordSale(STORE, sara, { items: [{ productId: 'p2', quantity: 3 }] }, products);
  await market.recordSale(STORE, null, { items: [{ productId: 'p2' }] }, products); // المدير

  const summary = await market.currentShiftSummary(STORE, ali);
  assert.equal(summary.salesTotal, 5000);
  assert.equal(summary.expectedCash, 14000); // النقد فقط: 10000 + 4000

  tables.customer_orders = [
    { id: 'o1', merchant_phone: STORE, status_key: 'completed', created_at: new Date().toISOString(),
      order_payload: { price: 9000, itemsSubtotalIqd: 7000, handledBy: { staffId: ali.staffId, name: 'علي' } } },
    { id: 'o2', merchant_phone: STORE, status_key: 'rejected', created_at: new Date().toISOString(),
      order_payload: { handledBy: { staffId: sara.staffId, name: 'سارة' } } },
    { id: 'o3', merchant_phone: STORE, status_key: 'pending', created_at: new Date().toISOString(), order_payload: {} },
  ];

  const all = await market.buildReport(STORE, {});
  const by = Object.fromEntries(all.byStaff.map((p) => [p.name, p]));
  assert.equal(by['علي'].posTotal, 5000);
  assert.equal(by['علي'].ordersCompleted, 1);
  assert.equal(by['علي'].ordersTotal, 7000);
  assert.equal(by['سارة'].posTotal, 3000);
  assert.equal(by['سارة'].ordersRejected, 1);
  assert.equal(by['المدير'].posTotal, 1000);
  assert.equal(all.totals.posTotal, 9000);
  assert.equal(all.totals.ordersWaiting, 1);

  const mine = await market.buildReport(STORE, { staffId: sara.staffId });
  assert.deepEqual(mine.byStaff.map((p) => p.name), ['سارة']);
  assert.equal(mine.totals.posTotal, 3000);
  assert.equal(mine.sales.length, 1);
  assert.equal(mine.totals.ordersWaiting, 0);

  const closed = await market.closeStaffShift(STORE, ali, 13500, 'نقص 500');
  assert.equal(closed.expected_cash, 14000);
  assert.equal(closed.closing_cash, 13500);
  assert.equal(await market.getOpenStaffShift(STORE, ali.staffId), null);
  assert.ok(await market.getOpenStaffShift(STORE, sara.staffId));
  await assert.rejects(market.closeStaffShift(STORE, ali, 0), /النظام مغلق/);
});

test('تسجيل الإتلاف يحدّث المخزون وتقرير الخسارة دون تغيير البيع أو الصندوق', async () => {
  reset();
  const product = { id: 'damage-p1', phone: STORE, name_ar: 'علبة زيت', price: 1500, stock_quantity: 10, is_available: true };
  tables.merchant_products = [product];
  const staff = await market.createStaff(STORE, { displayName: 'علي', username: 'ali', password: '123456' });
  const cashier = { staffId: staff.id, displayName: staff.displayName };
  await market.openStaffShift(STORE, cashier, 10000);
  await market.recordSale(STORE, cashier, { items: [{ productId: product.id, quantity: 2 }] }, [{ id: product.id, nameAr: product.name_ar, price: product.price }]);
  await market.recordSale(STORE, cashier, { items: [{ productId: product.id, quantity: 1 }], paymentMethod: 'card' }, [{ id: product.id, nameAr: product.name_ar, price: product.price }]);
  tables.kashier_product_damage = [];
  const before = await market.buildReport(STORE);
  const shiftBefore = await market.currentShiftSummary(STORE, cashier);
  assert.equal(before.totals.posTotal, 4500);
  assert.equal(shiftBefore.expectedCash, 13000);

  damageRpc = async (name, args) => {
    assert.equal(name, 'kashier_record_product_damage');
    assert.equal(args.p_store, STORE);
    assert.equal(args.p_product, product.id);
    assert.equal(args.p_actor, 'المدير');
    const existing = tables.kashier_product_damage.find((row) => row.id === args.p_id);
    if (existing) return { data: existing, error: null };
    const saved = {
      merchant_phone: STORE, id: args.p_id, product_id: product.id, product_name: product.name_ar,
      qty: args.p_qty, weighed: false, stock_before: product.stock_quantity,
      stock_after: product.stock_quantity - args.p_qty, cost_total: args.p_qty * 1000,
      reason: args.p_reason, created_by_name: args.p_actor, created_at: new Date().toISOString(),
    };
    product.stock_quantity = saved.stock_after;
    tables.kashier_product_damage.push(saved);
    return { data: saved, error: null };
  };
  try {
    const input = { id: 'damage-test-001', quantity: 3, reason: 'كسر أثناء النقل' };
    const saved = await market.recordDamage(STORE, product.id, input);
    assert.deepEqual([saved.stockBefore, saved.stockAfter, saved.costTotal], [10, 7, 3000]);
    assert.equal((await market.recordDamage(STORE, product.id, input)).id, saved.id);
    assert.equal(product.stock_quantity, 7);
    const damage = await market.listDamage(STORE);
    assert.deepEqual(damage.records, [saved]);
    assert.equal(damage.totalCost, 3000);
    assert.equal(damage.unknownCostCount, 0);
    assert.deepEqual(await market.buildReport(STORE), before);
    assert.deepEqual(await market.currentShiftSummary(STORE, cashier), shiftBefore);
    const closed = await market.closeStaffShift(STORE, cashier, 13000);
    assert.equal(closed.expected_cash, 13000);
    assert.equal(closed.sales_total, 4500);
    assert.equal(closed.refunds_total, 0);
  } finally {
    damageRpc = undefined;
  }
});

test('المدير يعدّل منتجاً من متجره فقط', async () => {
  reset();
  tables.merchant_products = [{ id: 'p1', phone: STORE, price: 100 }];
  await market.updateProduct(STORE, 'p1', { price: 2500, stockQuantity: 0, barcode: ' 123 ' }, [{ id: 'p1' }]);
  assert.deepEqual(
    { price: tables.merchant_products[0].price, stock: tables.merchant_products[0].stock_quantity,
      barcode: tables.merchant_products[0].barcode, available: tables.merchant_products[0].is_available },
    { price: 2500, stock: 0, barcode: '123', available: false },
  );
  await assert.rejects(market.updateProduct(STORE, 'p9', { price: 1 }, [{ id: 'p1' }]), /غير موجود/);
  await assert.rejects(market.updateProduct(STORE, 'p1', { price: -5 }, [{ id: 'p1' }]), /سعر/);
});

test('صلاحية موظف الإدخال وتغييرها يُخرجه', async () => {
  reset();
  const k = await market.createStaff(STORE, { displayName: 'كريم', username: 'karim', password: '123456', role: 'stock' });
  assert.equal(k.role, 'stock');
  await assert.rejects(market.createStaff(STORE, { displayName: 'سعد', username: 'xx1', password: '123456', role: 'boss' }), /نوع الحساب/);
  const iat = Math.floor(Date.now() / 1000);
  await market.updateStaff(STORE, k.id, { role: 'cashier' });
  assert.equal(tables.kashier_staff[0].role, 'cashier');
  await assert.rejects(market.assertStaffTokenValid({ staffId: k.id, iat, merchantPhone: STORE }), /انتهت/);
  // موظف الإدخال لا يظهر في تقرير المبيعات.
  await market.createStaff(STORE, { displayName: 'مدخل', username: 'entry', password: '123456', role: 'stock' });
  const report = await market.buildReport(STORE, {});
  assert.deepEqual(report.byStaff.map((p) => p.name), ['كريم']);
});

test('إدخال منتج بالباركود أو بباركود مولّد، ومنع تكرار الباركود', async () => {
  reset();
  tables.merchant_products = [
    { id: 'p1', phone: STORE, name_ar: 'رز', price: 2500, stock_quantity: 4, barcode: '6281000000011', image_url: 'https://x/y.jpg', is_approved: true, created_at: '2026-01-01' },
    { id: 'p2', phone: STORE, name_ar: 'ملح', price: 500, stock_quantity: null, barcode: null, image: '', is_approved: false, approval_status: 'awaiting_image', created_at: '2026-01-02' },
  ];
  const saved = [];
  const save = async (phone, data) => {
    const row = { id: `n${saved.length + 1}`, phone, image: '', is_approved: false, approval_status: 'awaiting_image', created_at: '2026-02-01', ...data };
    saved.push(row);
    tables.merchant_products.push(row);
    return row;
  };
  const list = await market.listStoreProducts(STORE);
  assert.equal(list.find((p) => p.id === 'p1').appStatus, 'published');
  assert.equal(list.find((p) => p.id === 'p2').appStatus, 'needs_image');
  assert.equal(list.find((p) => p.id === 'p2').stockQuantity, null);

  const scanned = await market.createProduct(STORE, { nameAr: ' شاي  أحمد ', price: '3000', quantity: '24', barcode: '6290000000017', expiresOn: EXP }, save);
  assert.equal(scanned.nameAr, 'شاي أحمد');
  assert.equal(scanned.barcode, '6290000000017');
  assert.equal(scanned.stockQuantity, 24);
  assert.equal(saved[0].category, 'product');
  assert.equal(saved[0].sub_category, 'food_items');

  await assert.rejects(market.createProduct(STORE, { nameAr: 'آخر', price: 1, quantity: 1, barcode: '6281000000011', expiresOn: EXP }, save), /رز/);
  await assert.rejects(market.createProduct(STORE, { nameAr: 'بلا سعر', price: 0, quantity: 1, expiresOn: EXP }, save), /سعر/);

  // المنزلية بلا صلاحية: لا يُطلب تاريخ انتهاء.
  const generated = await market.createProduct(STORE, { nameAr: 'منظف', price: 250, quantity: 0, subCategory: 'home_goods' }, save);
  assert.match(generated.barcode, /^20\d{11}$/);
  assert.equal(generated.barcode.slice(-1), market.ean13CheckDigit(generated.barcode.slice(0, 12)));
  assert.equal(saved[1].is_available, false);
  assert.equal(saved[1].sub_category, 'home_goods');
  assert.equal(saved[0].sub_category, 'food_items');
  await assert.rejects(market.createProduct(STORE, { nameAr: 'عصير', price: 500, quantity: 1, subCategory: 'meat', expiresOn: EXP }, save), /غذائية أو منزلية/);
  await assert.rejects(market.createProduct(STORE, { nameAr: 'عصير', price: 500, quantity: 1, subCategory: 'food_items' }, save), /تاريخ انتهاء/);

  // الباركود المولّد لا يكرر رمزاً موجوداً.
  let n = 0;
  const code = market.generateStoreBarcode(new Set(['2000000000008']), () => (n++ === 0 ? 0 : 1));
  assert.equal(code, '2000000000015');
});

test('استلام البضاعة يضيف للمخزون، والتعديل يمنع تكرار الباركود', async () => {
  reset();
  tables.merchant_products = [
    { id: 'p1', phone: STORE, name_ar: 'رز', price: 2500, stock_quantity: 4, barcode: '111', is_available: false, created_at: '2026-01-01' },
    { id: 'p2', phone: STORE, name_ar: 'ملح', price: 500, stock_quantity: null, barcode: '222', created_at: '2026-01-02' },
    { id: 'x9', phone: '+9647700000099', name_ar: 'لغيري', price: 1, stock_quantity: 1, created_at: '2026-01-03' },
  ];
  const r = await market.receiveStock(STORE, 'p1', '10', { expiresOn: EXP });
  assert.equal(r.product.stockQuantity, 14);
  assert.equal(tables.merchant_products[0].is_available, true);
  assert.equal((await market.receiveStock(STORE, 'p2', 3, { expiresOn: EXP })).product.stockQuantity, 3);
  await assert.rejects(market.receiveStock(STORE, 'p1', 0), /كمية/);
  await assert.rejects(market.receiveStock(STORE, 'x9', 5, { expiresOn: EXP }), /غير موجود/);

  await assert.rejects(market.updateProduct(STORE, 'p2', { barcode: '111' }), /رز/);
  const edited = await market.updateProduct(STORE, 'p2', { nameAr: 'ملح طعام', price: 750, barcode: '333' });
  assert.equal(edited.nameAr, 'ملح طعام');
  assert.equal(edited.price, 750);
  assert.equal(edited.barcode, '333');
});

test('حد تنبيه المخزون: عام للمتجر وخاص لكل منتج', async () => {
  reset();
  tables.merchant_products = [
    { id: 'p1', phone: STORE, name_ar: 'رز', price: 2500, stock_quantity: 8, created_at: '2026-01-01' },
    { id: 'p2', phone: STORE, name_ar: 'ملح', price: 500, stock_quantity: 2, created_at: '2026-01-02' },
  ];
  let list = await market.listStoreProducts(STORE);
  assert.deepEqual(list.map((p) => p.lowStockAt), [5, 5]);

  await market.saveStockAlerts(STORE, { defaultAt: 3 });
  const edited = await market.updateProduct(STORE, 'p1', { lowStockAt: 10 });
  assert.equal(edited.lowStockAt, 10);
  assert.equal(edited.lowStockOwn, true);
  assert.equal(tables.merchant_products[0].price, 2500, 'حد التنبيه وحده لا يغيّر السعر');
  assert.ok(tables.merchant_products[0].updated_at, 'لكنه يحدّث وقت التعديل لتلتقطه مزامنة الأجهزة');
  // الإعدادات الأخرى في pos_config تبقى كما هي.
  assert.equal(tables.merchant_profiles[0].pos_config.selfManagedOrders, true);

  list = await market.listStoreProducts(STORE);
  assert.deepEqual(list.map((p) => [p.id, p.lowStockAt]), [['p1', 10], ['p2', 3]]);

  // null يرجع المنتج للحد العام.
  await market.updateProduct(STORE, 'p1', { lowStockAt: null });
  list = await market.listStoreProducts(STORE);
  assert.equal(list[0].lowStockAt, 3);
  assert.equal(list[0].lowStockOwn, false);

  await assert.rejects(market.saveStockAlerts(STORE, { defaultAt: -1 }), /حد التنبيه/);
});

const posConfig = require('../supabase_repo/kashier_pos_config');
const addDays = (n) => {
  const d = new Date(`${market.baghdadToday()}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
};

test('الصلاحية: المخزون الباقي يُنسب للدفعات الأحدث انتهاءً', () => {
  const batches = [{ on: '2027-01-10', qty: 10 }, { on: '2027-02-10', qty: 10 }];
  assert.deepEqual(posConfig.remainingBatches(batches, 15), [{ on: '2027-01-10', qty: 5 }, { on: '2027-02-10', qty: 10 }]);
  assert.deepEqual(posConfig.remainingBatches(batches, 4), [{ on: '2027-02-10', qty: 4 }]);
  assert.deepEqual(posConfig.remainingBatches(batches, 0), []);
  assert.equal(posConfig.remainingBatches(batches, null).length, 2);
  const info = posConfig.expiryInfo(batches, 15, 10, '2027-01-03');
  assert.equal(info.state, 'soon');
  assert.equal(info.daysLeft, 7);
  assert.equal(info.affectedQty, 5);
  assert.equal(posConfig.expiryInfo(batches, 15, 10, '2027-01-11').state, 'expired');
  assert.equal(posConfig.expiryInfo(batches, 4, 10, '2027-01-11').state, 'ok');
  assert.deepEqual(posConfig.addBatch([{ on: '2027-01-10', qty: 3 }], '2027-01-10', 2), [{ on: '2027-01-10', qty: 5 }]);
});

test('تاريخ الانتهاء عند الاستلام والإدخال، وتعديل التواريخ', async () => {
  reset();
  tables.merchant_products = [
    { id: 'p1', phone: STORE, name_ar: 'حليب', price: 1500, stock_quantity: 0, created_at: '2026-01-01' },
  ];
  const r = await market.receiveStock(STORE, 'p1', 12, { expiresOn: addDays(5) });
  assert.equal(r.product.expiry.state, 'soon');
  assert.equal(r.product.expiry.daysLeft, 5);
  await market.receiveStock(STORE, 'p1', 6, { expiresOn: addDays(40) });
  let [p] = await market.listStoreProducts(STORE);
  assert.deepEqual(p.expiry.batches.map((b) => b.qty), [12, 6]);
  await assert.rejects(market.receiveStock(STORE, 'p1', 1, { expiresOn: addDays(-1) }), /مضى/);
  await assert.rejects(market.receiveStock(STORE, 'p1', 1, { expiresOn: '2027-02-30' }), /تاريخ/);

  // بيع 15 قطعة: الدفعة القريبة تنفد أولاً.
  tables.merchant_products[0].stock_quantity = 3;
  [p] = await market.listStoreProducts(STORE);
  assert.equal(p.expiry.state, 'ok');

  p = await market.setExpiryBatches(STORE, 'p1', [{ on: addDays(-2), qty: 3 }]);
  assert.equal(p.expiry.state, 'expired');
  // آخر تاريخ لا يُحذف والمنتج في المخزون، ويُحذف بعد نفاده.
  await assert.rejects(market.setExpiryBatches(STORE, 'p1', []), /آخر تاريخ/);
  tables.merchant_products[0].stock_quantity = 0;
  p = await market.setExpiryBatches(STORE, 'p1', []);
  assert.equal(p.expiry, undefined);
  tables.merchant_products[0].stock_quantity = 3;
  await assert.rejects(market.receiveStock(STORE, 'p1', 2), /تاريخ انتهاء/);

  // المنزلية: الاستلام بلا تاريخ، وأي تاريخ مرسل يُتجاهل.
  tables.merchant_products.push({ id: 'h1', phone: STORE, name_ar: 'صابون', price: 1000, stock_quantity: 0, sub_category: 'home_goods', created_at: '2026-01-01' });
  const home = await market.receiveStock(STORE, 'h1', 4, { expiresOn: addDays(3) });
  assert.equal(home.product.stockQuantity, 4);
  assert.equal(home.product.expiry, undefined);

  const save = async (phone, data) => {
    const row = { id: 'n1', phone, created_at: '2026-02-01', ...data };
    tables.merchant_products.push(row);
    return row;
  };
  const created = await market.createProduct(STORE, { nameAr: 'لبن', price: 1000, quantity: 8, expiresOn: addDays(3) }, save);
  assert.equal(created.expiry.affectedQty, 8);

  const saved = await market.saveStockAlerts(STORE, { expiryWarnDays: 2 });
  assert.equal(saved.expiryWarnDays, 2);
  const list = await market.listStoreProducts(STORE);
  assert.equal(list.find((x) => x.id === 'n1').expiry.state, 'ok');
  await assert.rejects(market.saveStockAlerts(STORE, { expiryWarnDays: 0 }), /مدة التنبيه/);
});

test('عرض الخصم بنسبة أو مبلغ: يغيّر سعر البيع ويرجع السعر الأصلي عند انتهائه', async () => {
  reset();
  tables.merchant_products = [
    { id: 'p1', phone: STORE, name_ar: 'جبن', price: 2500, stock_quantity: 10, created_at: '2026-01-01' },
  ];
  let p = await market.setOffer(STORE, 'p1', { kind: 'percent', value: 20, endsOn: addDays(3) });
  assert.equal(p.price, 2000);
  assert.equal(p.basePrice, 2500);
  assert.equal(tables.merchant_products[0].price, 2000, 'التطبيق يبيع بسعر العرض');

  const { lines, total } = market.priceSale([{ productId: 'p1', quantity: 2 }], await market.listStoreProducts(STORE));
  assert.equal(total, 4000);
  assert.equal(lines[0].listPrice, 2500);

  // تغيير السعر أثناء العرض = تغيير السعر الأصلي.
  p = await market.updateProduct(STORE, 'p1', { price: 3000 });
  assert.deepEqual([p.price, p.basePrice], [2400, 3000]);

  p = await market.setOffer(STORE, 'p1', { kind: 'amount', value: 500 });
  assert.deepEqual([p.price, p.basePrice, p.offer.endsOn], [2500, 3000, null]);
  await assert.rejects(market.setOffer(STORE, 'p1', { kind: 'amount', value: 3000 }), /أكبر/);
  await assert.rejects(market.setOffer(STORE, 'p1', { kind: 'percent', value: 99 }), /نسبة/);
  await assert.rejects(market.setOffer(STORE, 'p1', { kind: 'percent', value: 10, endsOn: addDays(-1) }), /مضى/);

  p = await market.endOffer(STORE, 'p1');
  assert.deepEqual([p.price, p.basePrice, p.offer], [3000, undefined, undefined]);
  await assert.rejects(market.endOffer(STORE, 'p1'), /لا يوجد عرض/);

  // عرض مضى تاريخه يرجع سعره تلقائياً عند أول قراءة.
  await market.setOffer(STORE, 'p1', { kind: 'percent', value: 50, endsOn: addDays(1) });
  await market.updatePosConfig(STORE, (config) => {
    config.offers.p1.endsOn = addDays(-1);
  });
  const [after] = await market.listStoreProducts(STORE);
  assert.equal(after.price, 3000);
  assert.equal(after.offer, undefined);
  assert.equal(tables.merchant_profiles[0].pos_config.offers.p1, undefined);
});

test('الإشعارات: كل دور يرى ما يخصه، والقراءة لكل مستخدم', async () => {
  reset();
  tables.merchant_products = [
    { id: 'p1', phone: STORE, name_ar: 'سكر', price: 1000, stock_quantity: 5, created_at: '2026-01-01' },
  ];
  const karim = { staffId: 'k1', displayName: 'كريم', role: 'stock' };
  const ali = { staffId: 'a1', displayName: 'علي', role: 'cashier' };
  await market.receiveStock(STORE, 'p1', 4, { expiresOn: EXP, actor: market.actorOf(karim) });
  await market.updateProduct(STORE, 'p1', { price: 1250 }, market.actorOf(karim));
  await market.setOffer(STORE, 'p1', { kind: 'percent', value: 10 });

  const mgr = await market.listNotices(STORE, null);
  assert.deepEqual(mgr.items.map((n) => n.kind), ['offer', 'price', 'stock']);
  assert.equal(mgr.items.filter((n) => n.unread).length, 2, 'عرض المدير نفسه ليس جديداً عليه');
  assert.match(mgr.items[2].text, /كريم استلم 4 × «سكر»/);

  const cashier = await market.listNotices(STORE, ali);
  assert.deepEqual(cashier.items.map((n) => n.kind), ['offer', 'price']);
  const stock = await market.listNotices(STORE, karim);
  assert.deepEqual(stock.items.map((n) => [n.kind, n.unread]), [['offer', true]]);

  await market.markNoticesSeen(STORE, null);
  assert.equal((await market.listNotices(STORE, null)).items.filter((n) => n.unread).length, 0);
  assert.equal((await market.listNotices(STORE, ali)).items.filter((n) => n.unread).length, 2);

  // السجل محدود.
  const config = {};
  for (let i = 0; i < posConfig.NOTICE_LIMIT + 5; i += 1) posConfig.pushNotice(config, { text: `n${i}` });
  assert.equal(config.notices.length, posConfig.NOTICE_LIMIT);
  assert.equal(config.notices[0].text, `n${posConfig.NOTICE_LIMIT + 4}`);
});

test('التسعير: سعر الشراء + نسبة الربح ← سعر مقرّب لأقرب 250، ولا ينزل عن سعر الشراء', () => {
  assert.equal(posConfig.priceFromCost(1000, 20), 1250);
  assert.equal(posConfig.priceFromCost(1000, 10), 1000); // 1100 ← 1000 (أقرب 250)
  assert.equal(posConfig.priceFromCost(1100, 0), 1250); // لا ينزل عن سعر الشراء
  assert.equal(posConfig.priceFromCost(100, 10), 250); // أقل سعر 250
  assert.equal(posConfig.priceFromCost(3400, 25), 4250);
  const built = posConfig.buildProductPricing({ cost: 2000, retailPct: 25, wholesalePct: 10 });
  assert.deepEqual([built.retail, built.wholesale], [2500, 2200]); // الجملة بلا تقريب
  assert.equal(posConfig.buildProductPricing({ cost: 590, retailPct: 50, wholesalePct: 10 }).wholesale, 649);
  assert.equal(posConfig.wholesaleFromCost(1000, 0), 1000);
  assert.equal(posConfig.buildProductPricing({ cost: 2000, retailPct: 25, wholesalePct: '' }).wholesale, null);
  assert.throws(() => posConfig.buildProductPricing({ cost: 2000, retailPct: 10, wholesalePct: 40 }), /نسبة ربح الجملة/);
  assert.throws(() => posConfig.buildProductPricing({ cost: 0, retailPct: 10 }), /سعر شراء/);
  assert.throws(() => posConfig.buildProductPricing({ cost: 1000, retailPct: '' }), /المفرد/);
  assert.equal(posConfig.readPricing({}).wholesaleAt, 10000);
});

test('سعر الجملة: يتحوّل تلقائياً عندما يصل مجموع السلة بسعر المفرد إلى 10000', async () => {
  reset();
  tables.merchant_products = [
    { id: 'w1', phone: STORE, name_ar: 'زيت', price: 1000, stock_quantity: 50, created_at: '2026-01-01' },
    { id: 'w2', phone: STORE, name_ar: 'ملح', price: 500, stock_quantity: 50, created_at: '2026-01-02' },
  ];
  let p = await market.updateProduct(STORE, 'w1', { costPrice: 2000, retailPct: 25, wholesalePct: 10 });
  assert.deepEqual([p.price, p.costPrice, p.retailPct, p.wholesalePct, p.wholesalePrice], [2500, 2000, 25, 10, 2200]);
  assert.equal(tables.merchant_products[0].price, 2500);

  const products = await market.listStoreProducts(STORE);
  const at = (await market.getPricingSettings(STORE)).wholesaleAt;
  assert.equal(at, 10000);

  // 3 × 2500 + 1 × 500 = 8000 < 10000 ← مفرد
  let sale = market.priceSale([{ productId: 'w1', quantity: 3 }, { productId: 'w2', quantity: 1 }], products, at);
  assert.deepEqual([sale.total, sale.wholesale], [8000, false]);

  // 4 × 2500 = 10000 ← جملة: 4 × 2200 = 8800، والصنف بلا سعر جملة يبقى بسعره.
  sale = market.priceSale([{ productId: 'w1', quantity: 4 }, { productId: 'w2', quantity: 2 }], products, at);
  assert.equal(sale.wholesale, true);
  assert.equal(sale.total, 4 * 2200 + 2 * 500);
  assert.deepEqual([sale.lines[0].unitPrice, sale.lines[0].listPrice, sale.lines[0].wholesale], [2200, 2500, true]);
  assert.equal(sale.lines[1].wholesale, undefined);

  // البيع المسجّل يطبّق الحد نفسه.
  const recorded = await market.recordSale(STORE, null, { items: [{ productId: 'w1', quantity: 4 }] }, products);
  assert.equal(recorded.sale.total, 8800);

  // الحد قابل للتعديل، و0 يعطّل الجملة.
  await market.savePricingSettings(STORE, { wholesaleAt: 0 });
  const off = await market.recordSale(STORE, null, { items: [{ productId: 'w1', quantity: 4 }] }, products);
  assert.equal(off.sale.total, 10000);
  await assert.rejects(market.savePricingSettings(STORE, { wholesaleAt: -5 }), /حد سعر الجملة/);

  // سعر مكتوب يدوياً يلغي نسبة المفرد ويُبقي سعر الشراء والجملة.
  p = await market.updateProduct(STORE, 'w1', { price: 3000 });
  assert.deepEqual([p.price, p.retailPct, p.costPrice, p.wholesalePrice], [3000, undefined, 2000, 2200]);

  // تغيير النسب فقط بلا تغيير في سعر المفرد يُحفظ أيضاً.
  p = await market.updateProduct(STORE, 'w1', { costPrice: 2000, retailPct: 50, wholesalePct: 20 });
  assert.deepEqual([p.price, p.wholesalePrice], [3000, 2400]);
  p = await market.updateProduct(STORE, 'w1', { costPrice: 2000, retailPct: 50, wholesalePct: 25 });
  assert.deepEqual([p.price, p.wholesalePct, p.wholesalePrice], [3000, 25, 2500]);
  // إعادة إرسال التسعير نفسه (إعادة محاولة) لا تُرفض.
  p = await market.updateProduct(STORE, 'w1', { costPrice: 2000, retailPct: 50, wholesalePct: 25 });
  assert.equal(p.wholesalePrice, 2500);

  // حذف سعر الشراء يحذف التسعير.
  p = await market.updateProduct(STORE, 'w1', { costPrice: null });
  assert.deepEqual([p.costPrice, p.wholesalePrice, p.price], [undefined, undefined, 3000]);
});

test('منتج جديد بسعر الشراء ونسبة الربح', async () => {
  reset();
  tables.merchant_products = [];
  const save = async (phone, data) => {
    const row = { id: 'n9', phone, created_at: '2026-02-01', ...data };
    tables.merchant_products.push(row);
    return row;
  };
  const created = await market.createProduct(
    STORE,
    { nameAr: 'معكرونة', costPrice: 700, retailPct: 30, wholesalePct: 15, quantity: 5, expiresOn: EXP, lowStockAt: 100 },
    save,
  );
  assert.deepEqual([created.price, created.wholesalePrice, created.costPrice], [1000, 805, 700]);
  // حد نفاد خاص بالمنتج من شاشة الإدخال.
  assert.deepEqual([created.lowStockAt, created.lowStockOwn], [100, true]);
  await assert.rejects(market.createProduct(STORE, { nameAr: 'بلا تاريخ', price: 500, quantity: 1 }, save), /تاريخ انتهاء/);
  assert.equal(tables.merchant_products[0].price, 1000);
  // البرامج القديمة ترسل سعر البيع مباشرة.
  const old = await market.createProduct(STORE, { nameAr: 'خبز', price: 500, quantity: 1, expiresOn: EXP }, async (phone, data) => {
    const row = { id: 'n10', phone, created_at: '2026-02-02', ...data };
    tables.merchant_products.push(row);
    return row;
  });
  assert.deepEqual([old.price, old.costPrice], [500, undefined]);
});

test('مزامنة المنتجات: الكل أولاً ثم ما تغيّر فقط، والبيع يقرأ أصنافه فقط', async () => {
  reset();
  const old = '2026-01-01T00:00:00.000Z';
  tables.merchant_products = [
    { id: 's1', phone: STORE, name_ar: 'أرز', price: 2000, stock_quantity: 10, barcode: '111', created_at: old, updated_at: old },
    { id: 's2', phone: STORE, name_ar: 'سكر', price: 1500, stock_quantity: 10, barcode: '222', created_at: old, updated_at: old },
    { id: 'x9', phone: '+9647700000099', name_ar: 'متجر آخر', price: 1, created_at: old, updated_at: old },
  ];
  const full = await market.syncStoreProducts(STORE, '');
  assert.equal(full.full, true);
  assert.deepEqual(full.items.map((p) => p.id).sort(), ['s1', 's2']);
  assert.equal(full.count, 2);
  assert.ok(full.cursor && full.stamp);

  // لا تغيير: قائمة فارغة.
  let delta = await market.syncStoreProducts(STORE, '2026-06-01T00:00:00.000Z');
  assert.deepEqual([delta.full, delta.items.length, delta.count], [false, 0, 2]);

  // تعديل منتج يظهر في المزامنة التالية وحده.
  const since = new Date(Date.now() - 1000).toISOString();
  await market.updateProduct(STORE, 's2', { price: 1750 });
  delta = await market.syncStoreProducts(STORE, since);
  assert.deepEqual(delta.items.map((p) => [p.id, p.price]), [['s2', 1750]]);

  // تغيير الصلاحية (محفوظة في الإعدادات) يُلتقط أيضاً.
  const since2 = new Date(Date.now() - 1000).toISOString();
  tables.merchant_products.find((r) => r.id === 's2').updated_at = old;
  const future = new Date(Date.now() + 20 * 86_400_000).toISOString().slice(0, 10);
  await market.setExpiryBatches(STORE, 's1', [{ on: future, qty: 3 }]);
  delta = await market.syncStoreProducts(STORE, since2);
  assert.deepEqual(delta.items.map((p) => p.id), ['s1']);
  assert.equal(delta.items[0].expiry.batches[0].qty, 3);

  // البيع: منتجات السلة فقط، ومن هذا المتجر فقط.
  const picked = await market.listStoreProductsByIds(STORE, ['s1', 'x9', 's1']);
  assert.deepEqual(picked.map((p) => p.id), ['s1']);

  // الباركود المكرر يُكشف باستعلام مباشر.
  await assert.rejects(market.updateProduct(STORE, 's2', { barcode: '111' }), /أرز/);
});

test('البيع بالوزن: الكمية بالغرام والسعر للكيلو', () => {
  const products = [
    { id: 'kg1', nameAr: 'طماطم', price: 1500, scaleCode: '00012', stockQuantity: 20000 },
    { id: 'u1', nameAr: 'خبز', price: 500, stockQuantity: 10 },
  ];
  const sale = market.priceSale(
    [{ productId: 'kg1', quantity: 1250 }, { productId: 'u1', quantity: 2 }],
    products,
    0,
  );
  // 1.250 كغم × 1500 = 1875
  assert.deepEqual([sale.lines[0].weighed, sale.lines[0].amount, sale.total], [true, 1875, 1875 + 1000]);
  assert.equal(sale.lines[1].weighed, undefined);
  const mixed = market.priceSale(
    [{ productId: 'kg1', quantity: 1250 }, { productId: 'u1', quantity: 2 }],
    [{ ...products[0], wholesalePrice: 1200 }, { ...products[1], wholesalePrice: 400 }],
    1000,
  );
  assert.equal(mixed.wholesale, true);
  assert.equal(mixed.lines[0].unitPrice, 1500);
  assert.equal(mixed.lines[0].amount, 1875);
  assert.equal(mixed.lines[1].unitPrice, 400);
  assert.equal(mixed.total, 2675);
  assert.throws(() => market.priceSale([{ productId: 'u1', quantity: 1000 }], products, 0), /كمية غير صحيحة/);
  assert.equal(posConfig.cleanScaleCode('12'), '00012');
  assert.throws(() => posConfig.cleanScaleCode('123456'), /رقم الميزان/);
  assert.deepEqual(posConfig.readScale({ scale: { byProduct: { a: '7', b: 'x' } } }), { byProduct: { a: '00007' } });
});

test('رفع صورة المنتج من الكاشير أو الهاتف يعيده للمراجعة', async () => {
  reset();
  tables.merchant_products = [
    { id: 'p9', phone: STORE, name_ar: 'زيت', price: 4000, stock_quantity: 3, barcode: '6281000000099', image: '', is_approved: false, approval_status: 'awaiting_image', created_at: '2026-01-01' },
  ];
  const uploads = [];
  const media = {
    decodeBase64Image: (v) => (v ? Buffer.from(String(v), 'base64') : null),
    uploadMediaWithVariants: async (opts) => { uploads.push(opts); return { url: 'https://cdn/x/256.webp' }; },
  };
  const img = Buffer.alloc(500, 7).toString('base64');
  await assert.rejects(market.setProductImage(STORE, 'p9', '', market.actorOf(null), { media }), /صورة صالحة/);
  await assert.rejects(market.setProductImage(STORE, 'nope', img, market.actorOf(null), { media }), /غير موجود/);
  const p = await market.setProductImage(STORE, 'p9', `data:image/png;base64,${img}`, market.actorOf(null), { media });
  assert.equal(p.image, 'https://cdn/x/256.webp');
  assert.equal(p.appStatus, 'pending');
  assert.equal(uploads[0].ownerType, 'product');
  assert.equal(tables.merchant_products[0].image_url, 'https://cdn/x/256.webp');
  assert.equal(tables.merchant_products[0].approval_status, 'pending');
  await assert.rejects(market.setProductImage('+9647700000099', 'p9', img, market.actorOf(null), { media }));
});

test('وقت البيع من البرنامج يُقبل إن كان معقولاً', () => {
  const { saleCreatedAt } = require('../supabase_repo/kashier_market');
  const now = Date.parse('2026-12-16T18:00:00Z');
  assert.equal(saleCreatedAt('2026-12-16T17:55:00Z', now), '2026-12-16T17:55:00.000Z');
  assert.equal(saleCreatedAt('2026-12-16T19:00:00Z', now), '2026-12-16T18:00:00.000Z');
  assert.equal(saleCreatedAt('2026-12-01T10:00:00Z', now), '2026-12-16T18:00:00.000Z');
  assert.equal(saleCreatedAt('bad', now), '2026-12-16T18:00:00.000Z');
});

test('تقريب المفرد لا ينزله تحت سعر الجملة', () => {
  const { buildProductPricing } = require('../supabase_repo/kashier_pos_config');
  const r = buildProductPricing({ cost: 500, retailPct: 15, wholesalePct: 10 });
  assert.equal(r.wholesale, 550);
  assert.equal(r.retail, 750);
  assert.throws(() => buildProductPricing({ cost: 500, retailPct: 10, wholesalePct: 15 }), /نسبة ربح الجملة/);
});

test('round new POS invoices once, keep old queue totals and partner shares consistent', () => {
  const products=[{id:'own',price:2440,costPrice:1000},{id:'partner',price:1120,partnerId:'partner-1',commissionPct:10}];
  const sale=market.priceSale([{productId:'own',quantity:2}],products,0,250);
  assert.equal(sale.total,5000);
  assert.equal(sale.lines[0].unitPrice,2440);
  assert.equal(market.priceSale([{productId:'own',quantity:2}],products,0).total,4880);
  const partnerSale=market.priceSale([{productId:'partner',quantity:1}],products,0,250);
  assert.equal(partnerSale.total,1000);
  assert.equal(partnerSale.partnersTotal,1120);
  assert.equal(partnerSale.storeTotal,-120);
  const accounting=require('../supabase_repo/kashier_accounting');
  const ledger=accounting.buildLedger({purchases:[],items:[],suppliers:[],payments:[],returns:[],damage:[],staffDebts:[],settlements:[],products:[],orders:[],
    sales:[{id:'rounded',created_at:'2026-12-28T10:00:00Z',total:partnerSale.total,partners_total:partnerSale.partnersTotal,items:partnerSale.lines,payment_method:'cash'}]});
  assert.ok(ledger.journal.every(entry=>accounting.balanced(entry.lines)));
  const report=accounting.summarize(ledger.journal);
  assert.equal(report.byId.cash,1000);
  assert.equal(report.byId.partners,1008);
  assert.equal(report.byId.sales,-120);
  assert.equal(posConfig.roundSaleTotal(0),0);
  assert.equal(posConfig.roundSaleTotal(100),250);
  assert.equal(posConfig.roundSaleTotal(4860),4750);
});

test('quantity wholesale uses a pack extension, preserves ordinary rounding and stock units', () => {
  const water={id:'water',nameAr:'Water',price:125,costPrice:50,stockQuantity:1200,quantityWholesale:{minQuantity:12,packQuantity:12,packPrice:750}};
  const other={id:'other',nameAr:'Other',price:490,costPrice:300,stockQuantity:10};
  for(const [qty,expected] of [[1,125],[11,1375],[12,750],[13,813],[24,1500],[100,6250]]) {
    const result=market.priceSale([{productId:'water',quantity:qty}],[water,other],1,250);
    assert.equal(result.total,expected);
    assert.equal(result.lines[0].unitPrice,qty>=12?62.5:125);
    assert.equal(result.lines[0].qty,qty);
  }
  const mixed=market.priceSale([{productId:'water',quantity:12},{productId:'other',quantity:1}],[water,other],0,250);
  assert.equal(mixed.total,1250);
  assert.equal(mixed.lines[1].unitPrice,490);
});


test('daily sales include more than 500 invoices and remain scoped to staff and store', async () => {
  reset();
  const merchant = 'test-store';
  const staffId = 'staff-a';
  const created_at = '2026-12-29T10:00:00Z';
  tables.kashier_pos_sales = Array.from({ length: 1201 }, (_, index) => ({
    id: `sale-${String(index).padStart(4, '0')}`, merchant_phone: merchant, staff_id: staffId,
    created_at, total: 250, payment_method: 'cash', items: [],
  }));
  tables.kashier_pos_sales.push(
    { id: 'other-staff', merchant_phone: merchant, staff_id: 'staff-b', created_at },
    { id: 'other-store', merchant_phone: 'another-store', staff_id: staffId, created_at },
    { id: 'yesterday', merchant_phone: merchant, staff_id: staffId, created_at: '2026-12-28T10:00:00Z' },
  );
  const sales = await market.listSales(merchant, { staffId, from: '2026-12-29', all: true });
  assert.equal(sales.length, 1201);
  assert.equal(new Set(sales.map(sale => sale.id)).size, 1201);
  assert.equal(sales.reduce((sum, sale) => sum + sale.total, 0), 300250);
  assert.ok(sales.every(sale => sale.staffId === staffId && sale.id.startsWith('sale-')));
});
