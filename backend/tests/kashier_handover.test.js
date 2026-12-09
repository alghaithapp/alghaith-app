'use strict';
const test = require('node:test');
const assert = require('node:assert');

// قاعدة بيانات وهمية في الذاكرة تدعم ما تستعمله قوائم الشراء والكاشير.
const tables = {};
let nextId = 1;
const DEFAULTS = {
  kashier_purchases: { status: 'open', payment_type: 'cash', total: 0, paid: 0, due_date: null, closed_at: null },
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
  const q = {
    select(_cols, opts = {}) { countHead = opts.count === 'exact' && opts.head === true; return q; },
    eq(c, v) { filters.push((r) => r[c] === v); return q; },
    neq(c, v) { filters.push((r) => r[c] !== v); return q; },
    is(c, v) { filters.push((r) => (r[c] ?? null) === v); return q; },
    not(c, op, v) { filters.push((r) => (r[c] ?? null) !== v); return q; },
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
    update(p) { mode = 'update'; payload = p; return q; },
    delete() { mode = 'delete'; return q; },
    maybeSingle() { single = true; return q; },
    then(resolve, reject) { return Promise.resolve().then(run).then(resolve, reject); },
  };
  function run() {
    if (mode === 'insert') {
      const stamp = new Date(Date.now() + nextId).toISOString();
      const row = { ...(DEFAULTS[name] || {}), id: payload.id || `id${nextId++}`, created_at: stamp, ...payload };
      rows().push(row);
      return { data: single ? row : [row], error: null };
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
const handover = require('../supabase_repo/kashier_handover');

const STORE = '+9647700000555';
const CASHIER = { staffId: 's1', displayName: 'علي', role: 'cashier' };

function reset() {
  for (const k of Object.keys(tables)) delete tables[k];
  tables.merchant_profiles = [{ phone: STORE, store_name: 'الغيث', pos_enabled: true, pos_config: { selfManagedOrders: true } }];
  tables.kashier_staff = [{ id: 's1', merchant_phone: STORE, username: 'ali', display_name: 'علي', role: 'cashier', is_active: true }];
}

test('إغلاق النظام ثم استلام المدير: النقص يصير ذمة والتسديد ينقصها', async () => {
  reset();
  const opened = new Date(Date.now() - 3600_000).toISOString();
  tables.kashier_shifts = [{ id: 'sh-aaa111', merchant_phone: STORE, staff_id: 's1', cashier_name: 'علي', opening_cash: 25000, opened_at: opened, closed_at: null }];
  tables.kashier_pos_sales = [
    { id: 'x1', merchant_phone: STORE, staff_id: 's1', total: 10000, payment_method: 'cash', created_at: new Date().toISOString() },
    { id: 'x2', merchant_phone: STORE, staff_id: 's1', total: 4000, payment_method: 'card', created_at: new Date().toISOString() },
  ];
  tables.kashier_returns = [];
  const row = await market.closeStaffShift(STORE, CASHIER, 34000, '');
  const closed = handover.mapShift(row);
  // المتوقع = نقد البداية + نقد المبيعات = 35000؛ الموظف عدّ 34000.
  assert.deepEqual(
    [closed.openingCash, closed.cashSales, closed.cardSales, closed.expectedCash, closed.countedDiff, closed.number],
    [25000, 10000, 4000, 35000, -1000, 'AAA111'],
  );
  const pending = await handover.listHandovers(STORE, { status: 'pending' });
  assert.deepEqual(pending.map((s) => s.id), ['sh-aaa111']);

  const r = await handover.receiveHandover(STORE, 'sh-aaa111', { receivedCash: 33000 }, market.actorOf(null));
  assert.deepEqual([r.shortage, r.shift.receivedDiff], [2000, -2000]);
  await assert.rejects(handover.receiveHandover(STORE, 'sh-aaa111', { receivedCash: 33000 }, market.actorOf(null)), /من قبل/);
  assert.equal((await handover.listHandovers(STORE, { status: 'pending' })).length, 0);

  let debts = await handover.listStaffDebts(STORE);
  assert.deepEqual([debts.balances[0].name, debts.balances[0].balance], ['علي', 2000]);
  await assert.rejects(handover.addDebtPayment(STORE, { staffId: 's1', amount: 5000 }, market.actorOf(null)), /أكبر من الذمة/);
  debts = await handover.addDebtPayment(STORE, { staffId: 's1', amount: 1500 }, market.actorOf(null));
  assert.equal(debts.balances[0].balance, 500);

  // الموظف يعيد طباعة آخر إغلاق له فقط.
  assert.equal((await handover.lastClosedShift(STORE, CASHIER)).id, 'sh-aaa111');
  await assert.rejects(handover.getShift(STORE, { staffId: 's2' }, 'sh-aaa111'), /لموظف آخر/);
});

test('استلام بلا نقص لا يسجّل ذمة', async () => {
  reset();
  tables.kashier_shifts = [{
    id: 'sh-bbb', merchant_phone: STORE, staff_id: 's1', cashier_name: 'علي', opening_cash: 0,
    opened_at: new Date().toISOString(), closed_at: new Date().toISOString(), expected_cash: 5000, cash_sales: 5000,
  }];
  const r = await handover.receiveHandover(STORE, 'sh-bbb', { receivedCash: 5500 }, market.actorOf(null));
  assert.deepEqual([r.shortage, r.shift.receivedDiff], [0, 500]);
  assert.equal((await handover.listStaffDebts(STORE)).balances.length, 0);
});
