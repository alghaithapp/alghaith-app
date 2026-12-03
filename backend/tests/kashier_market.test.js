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
  const q = {
    select() { return q; },
    eq(c, v) { filters.push((r) => r[c] === v); return q; },
    neq(c, v) { filters.push((r) => r[c] !== v); return q; },
    is(c, v) { filters.push((r) => (r[c] ?? null) === v); return q; },
    gte(c, v) { filters.push((r) => String(r[c]) >= v); return q; },
    lt(c, v) { filters.push((r) => String(r[c]) < v); return q; },
    in(c, v) { filters.push((r) => v.includes(r[c])); return q; },
    order(c, o = {}) { order = [c, o.ascending !== false]; return q; },
    limit(n) { limit = n; return q; },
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
    if (mode === 'update') {
      matched.forEach((r) => Object.assign(r, payload));
      return { data: single ? matched[0] || null : matched, error: null };
    }
    if (order) {
      const [c, asc] = order;
      matched = [...matched].sort((a, b) => (String(a[c]) < String(b[c]) ? -1 : 1) * (asc ? 1 : -1));
    }
    matched = matched.slice(0, limit);
    return { data: single ? matched[0] || null : matched, error: null };
  }
  return q;
}

const common = require('../supabase_repo/common');
common.resolvePhoneKey = async (p) => String(p);
common.assertSupabaseAdmin = () => ({ from: fakeQuery });
const market = require('../supabase_repo/kashier_market');
const { verifyPin } = require('../supabase_repo/kashier_staff');

const STORE = '+9647700000027';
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

test('الوردية والمبيعات والتقرير منفصلة لكل موظف', async () => {
  reset();
  const products = [
    { id: 'p1', nameAr: 'رز', price: 2000 },
    { id: 'p2', nameAr: 'سكر', price: 1000 },
  ];
  const aliRow = await market.createStaff(STORE, { displayName: 'علي', username: 'ali', password: '123456' });
  const saraRow = await market.createStaff(STORE, { displayName: 'سارة', username: 'sara', password: '123456' });
  const ali = { staffId: aliRow.id, displayName: 'علي' };
  const sara = { staffId: saraRow.id, displayName: 'سارة' };

  await assert.rejects(market.recordSale(STORE, ali, { items: [{ productId: 'p1' }] }, products), /افتح ورديتك/);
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
  await assert.rejects(market.closeStaffShift(STORE, ali, 0), /لا توجد وردية/);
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
