'use strict';
/**
 * تسليم الصندوق نهاية اليوم:
 * - الموظف يغلق النظام ← تُحفظ تفاصيل صندوقه وتُطبع فاتورة الإغلاق.
 * - المدير يستلم النقد ← «استلام وتصفير»: يُسجَّل المبلغ المستلم، والنقص ذمة على الموظف.
 * - ذمة الموظف: مجموع النقص ناقص التسديد.
 * الجداول: kashier_shifts (أعمدة الاستلام) و kashier_staff_debts.
 */

const { assertSupabaseAdmin } = require('./common');
const market = require('./kashier_market');

const { KashierError } = market;
const db = () => assertSupabaseAdmin();
const money = (n) => Math.round(Number(n || 0));
const fmt = (n) => money(n).toLocaleString('en-US');
const num = (v) => (v === null || v === undefined ? null : Number(v));

/** رقم إغلاق قصير يُطبع في الفاتورة ويُطابقه المدير. */
function shiftNumber(id) {
  return String(id || '')
    .replace(/[^A-Za-z0-9]/g, '')
    .slice(-6)
    .toUpperCase();
}

function mapShift(row) {
  const expected = num(row.expected_cash);
  const counted = num(row.closing_cash);
  const received = num(row.received_cash);
  return {
    id: String(row.id),
    number: shiftNumber(row.id),
    staffId: row.staff_id ? String(row.staff_id) : null,
    cashierName: String(row.cashier_name || ''),
    openedAt: String(row.opened_at || ''),
    closedAt: row.closed_at ? String(row.closed_at) : null,
    openingCash: money(row.opening_cash),
    salesTotal: money(row.sales_total),
    salesCount: Number(row.orders_count || 0),
    cashSales: num(row.cash_sales),
    cardSales: num(row.card_sales),
    refunds: num(row.refunds_total),
    partners: num(row.partners_total),
    expectedCash: expected,
    closingCash: counted,
    // ما عدّه الموظف مقارنة بالمتوقع.
    countedDiff: expected !== null && counted !== null ? counted - expected : null,
    notes: String(row.notes || ''),
    receivedAt: row.received_at ? String(row.received_at) : null,
    receivedCash: received,
    receivedByName: String(row.received_by_name || ''),
    receivedNote: String(row.received_note || ''),
    // ما استلمه المدير مقارنة بالمتوقع (سالب = نقص صار ذمة).
    receivedDiff: expected !== null && received !== null ? received - expected : null,
  };
}

async function loadShift(phone, shiftId) {
  const { data, error } = await db()
    .from('kashier_shifts')
    .select('*')
    .eq('id', String(shiftId || ''))
    .eq('merchant_phone', phone)
    .maybeSingle();
  if (error) throw error;
  if (!data) throw new KashierError('الإغلاق غير موجود.', 404);
  return data;
}

/** تفاصيل إغلاق (لإعادة طباعة الفاتورة): الموظف يرى إغلاقاته فقط. */
async function getShift(merchantPhone, staff, shiftId) {
  const store = await market.requirePosStore(merchantPhone);
  const row = await loadShift(store.phone, shiftId);
  if (staff && String(row.staff_id) !== String(staff.staffId)) throw new KashierError('هذا الإغلاق لموظف آخر.', 403);
  return mapShift(row);
}

/** آخر إغلاق للموظف (لإعادة طباعة فاتورته). */
async function lastClosedShift(merchantPhone, staff) {
  const store = await market.requirePosStore(merchantPhone);
  const { data, error } = await db()
    .from('kashier_shifts')
    .select('*')
    .eq('merchant_phone', store.phone)
    .eq('staff_id', staff.staffId)
    .not('closed_at', 'is', null)
    .order('closed_at', { ascending: false })
    .limit(1)
    .maybeSingle();
  if (error) throw error;
  return data ? mapShift(data) : null;
}

/**
 * إغلاقات الموظفين: pending = لم يستلمها المدير بعد، received = المستلمة في الفترة.
 * الإغلاقات القديمة (قبل حفظ تفاصيل الصندوق) لا تظهر في الانتظار.
 */
async function listHandovers(merchantPhone, { status = 'pending', from, to } = {}) {
  const store = await market.requirePosStore(merchantPhone);
  let query = db().from('kashier_shifts').select('*').eq('merchant_phone', store.phone).not('closed_at', 'is', null);
  if (status === 'received') {
    const range = market.dayRange(from, to);
    query = query
      .not('received_at', 'is', null)
      .gte('received_at', range.startIso)
      .lt('received_at', range.endIso)
      .order('received_at', { ascending: false });
  } else {
    query = query.is('received_at', null).not('cash_sales', 'is', null).order('closed_at', { ascending: true });
  }
  const { data, error } = await query.limit(300);
  if (error) throw error;
  return (data || []).map(mapShift);
}

function cleanCash(raw, label) {
  const n = Number(String(raw ?? '').trim());
  if (String(raw ?? '').trim() === '' || !Number.isInteger(n) || n < 0 || n > 1_000_000_000) {
    throw new KashierError(`اكتب ${label}.`);
  }
  return n;
}

/**
 * المدير استلم نقد الصندوق: يُسجَّل المبلغ ويُصفَّر حساب الموظف لهذا الإغلاق،
 * والنقص عن المتوقع يصبح ذمة على الموظف.
 */
async function receiveHandover(merchantPhone, shiftId, input = {}, actor) {
  const store = await market.requirePosStore(merchantPhone);
  const row = await loadShift(store.phone, shiftId);
  if (!row.closed_at) throw new KashierError('الموظف لم يغلق النظام بعد.');
  if (row.received_at) throw new KashierError('استُلم هذا الصندوق من قبل.', 409);
  const receivedCash = cleanCash(input.receivedCash, 'المبلغ المستلم');
  const note = String(input.note || '').trim().slice(0, 200) || null;
  const { data, error } = await db()
    .from('kashier_shifts')
    .update({
      received_at: new Date().toISOString(),
      received_cash: receivedCash,
      received_by_name: actor?.name || 'المدير',
      received_note: note,
    })
    .eq('id', row.id)
    .is('received_at', null)
    .select()
    .maybeSingle();
  if (error) throw error;
  if (!data) throw new KashierError('استُلم هذا الصندوق من قبل.', 409);
  const shift = mapShift(data);
  const shortage = shift.expectedCash === null ? 0 : Math.max(0, shift.expectedCash - receivedCash);
  if (shortage > 0 && row.staff_id) {
    const { error: debtError } = await db().from('kashier_staff_debts').insert({
      merchant_phone: store.phone,
      staff_id: row.staff_id,
      cashier_name: row.cashier_name || '',
      kind: 'shortage',
      amount: shortage,
      shift_id: row.id,
      note: `نقص صندوق ${shift.number}`,
      created_by_name: actor?.name || 'المدير',
    });
    if (debtError && !/duplicate|unique/i.test(debtError.message || '')) {
      // لا يبقى الصندوق «مستلماً» بلا ذمته.
      await db()
        .from('kashier_shifts')
        .update({ received_at: null, received_cash: null, received_by_name: null, received_note: null })
        .eq('id', row.id);
      throw debtError;
    }
  }
  return { shift, shortage };
}

/** ذمة كل موظف (النقص ناقص التسديد) وآخر الحركات. */
async function listStaffDebts(merchantPhone) {
  const store = await market.requirePosStore(merchantPhone);
  const [{ data, error }, staff] = await Promise.all([
    db()
      .from('kashier_staff_debts')
      .select('*')
      .eq('merchant_phone', store.phone)
      .order('created_at', { ascending: false })
      .limit(2000),
    market.listStaff(store.phone),
  ]);
  if (error) throw error;
  const names = new Map(staff.map((s) => [String(s.id), s.displayName || s.username || 'موظف']));
  const byStaff = new Map();
  for (const r of data || []) {
    const id = String(r.staff_id);
    if (!byStaff.has(id)) byStaff.set(id, { staffId: id, name: names.get(id) || r.cashier_name || 'موظف', shortages: 0, payments: 0 });
    const s = byStaff.get(id);
    if (r.kind === 'shortage') s.shortages += money(r.amount);
    else s.payments += money(r.amount);
  }
  const balances = [...byStaff.values()]
    .map((s) => ({ ...s, balance: s.shortages - s.payments }))
    .sort((a, b) => b.balance - a.balance);
  const moves = (data || []).slice(0, 200).map((r) => ({
    id: String(r.id),
    staffId: String(r.staff_id),
    name: names.get(String(r.staff_id)) || r.cashier_name || 'موظف',
    kind: r.kind === 'payment' ? 'payment' : 'shortage',
    amount: money(r.amount),
    note: String(r.note || ''),
    createdByName: String(r.created_by_name || ''),
    createdAt: String(r.created_at || ''),
  }));
  return { balances, moves };
}

/** الموظف سدّد من ذمته. */
async function addDebtPayment(merchantPhone, input = {}, actor) {
  const store = await market.requirePosStore(merchantPhone);
  const staffId = String(input.staffId || '').trim();
  if (!staffId) throw new KashierError('اختر الموظف.');
  const amount = cleanCash(input.amount, 'مبلغ التسديد');
  if (amount < 1) throw new KashierError('اكتب مبلغ التسديد.');
  const { balances } = await listStaffDebts(store.phone);
  const current = balances.find((b) => b.staffId === staffId);
  const balance = current ? current.balance : 0;
  if (amount > balance) throw new KashierError(`المبلغ أكبر من الذمة (${fmt(balance)}).`);
  const { error } = await db().from('kashier_staff_debts').insert({
    merchant_phone: store.phone,
    staff_id: staffId,
    cashier_name: current?.name || '',
    kind: 'payment',
    amount,
    note: String(input.note || '').trim().slice(0, 200) || null,
    created_by_name: actor?.name || 'المدير',
  });
  if (error) throw error;
  return listStaffDebts(store.phone);
}

module.exports = {
  shiftNumber,
  mapShift,
  getShift,
  lastClosedShift,
  listHandovers,
  receiveHandover,
  listStaffDebts,
  addDebtPayment,
};
