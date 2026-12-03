'use strict';
/**
 * كاشير متجر واحد بعدة موظفين: كل موظف له مبيعاته وورديته وطلبات التطبيق التي قبلها،
 * والمدير (صاحب المتجر) يدير الموظفين ويتابع الجميع.
 */
const { assertSupabaseAdmin, resolvePhoneKey } = require('./common');
const { hashPin } = require('./kashier_staff');

const PASSWORD_MIN = 6;
const STAFF_LIMIT = 20;
const CACHE_MS = 20_000;
const MAX_FAILURES = 5;
const LOCK_MS = 10 * 60_000;
const BAGHDAD_OFFSET = '+03:00';

/** حدّ صلاحية التوكنات: أول ثانية كاملة بعد الآن (iat بالثواني). */
function tokenCutoffIso(now = Date.now()) {
  return new Date(Math.ceil((now + 1) / 1000) * 1000).toISOString();
}

class KashierError extends Error {
  constructor(message, status = 400) {
    super(message);
    this.status = status;
  }
}

// ── أيام بتوقيت بغداد ─────────────────────────────────────────────────────

function baghdadToday(now = new Date()) {
  return new Date(now.getTime() + 3 * 3600_000).toISOString().slice(0, 10);
}

/** من بداية يوم `from` إلى نهاية يوم `to` بتوقيت بغداد (ISO UTC). */
function dayRange(from, to) {
  const valid = (d) => /^\d{4}-\d{2}-\d{2}$/.test(String(d || ''));
  const start = valid(from) ? from : baghdadToday();
  const end = valid(to) ? to : start;
  const startMs = Date.parse(`${start}T00:00:00${BAGHDAD_OFFSET}`);
  const endMs = Date.parse(`${end}T00:00:00${BAGHDAD_OFFSET}`) + 86_400_000;
  if (!(endMs > startMs)) throw new KashierError('نطاق التاريخ غير صحيح.');
  if (endMs - startMs > 93 * 86_400_000) throw new KashierError('أقصى مدة للتقرير 3 أشهر.');
  return { from: start, to: end, startIso: new Date(startMs).toISOString(), endIso: new Date(endMs).toISOString() };
}

// ── قفل الدخول بعد محاولات خاطئة ──────────────────────────────────────────

const failures = new Map();

function loginLockKey(merchantPhone, username) {
  return `${merchantPhone}|${String(username || '').trim().toLowerCase()}`;
}

function assertNotLocked(key, now = Date.now()) {
  const entry = failures.get(key);
  if (entry?.until && entry.until > now) {
    const minutes = Math.ceil((entry.until - now) / 60_000);
    throw new KashierError(`محاولات كثيرة خاطئة. حاول بعد ${minutes} دقيقة.`, 429);
  }
}

function recordLoginFailure(key, now = Date.now()) {
  const entry = failures.get(key);
  const count = (entry?.until && entry.until <= now ? 0 : entry?.count || 0) + 1;
  failures.set(key, { count, until: count >= MAX_FAILURES ? now + LOCK_MS : 0 });
}

function clearLoginFailures(key) {
  failures.delete(key);
}

// ── المتجر ────────────────────────────────────────────────────────────────

const storeCache = new Map();

async function getStore(merchantPhone) {
  const phone = await resolvePhoneKey(merchantPhone);
  const cached = storeCache.get(phone);
  if (cached && cached.at > Date.now() - CACHE_MS) return cached.store;
  const { data, error } = await assertSupabaseAdmin()
    .from('merchant_profiles')
    .select('phone, store_name, pos_enabled, pos_config')
    .eq('phone', phone)
    .maybeSingle();
  if (error) throw error;
  const config = data?.pos_config && typeof data.pos_config === 'object' ? data.pos_config : {};
  const store = data
    ? {
        phone,
        storeName: String(data.store_name || ''),
        posEnabled: data.pos_enabled === true,
        selfManaged: data.pos_enabled === true && config.selfManagedOrders === true,
        appName: String(config.appName || ''),
      }
    : null;
  storeCache.set(phone, { at: Date.now(), store });
  return store;
}

async function requirePosStore(merchantPhone) {
  const store = await getStore(merchantPhone);
  if (!store?.posEnabled) throw new KashierError('هذا المتجر غير مفعّل للكاشير.', 403);
  return store;
}

// ── الموظفون (يديرهم المدير) ──────────────────────────────────────────────

const STAFF_COLUMNS = 'id, username, display_name, role, department, is_active, created_at';

function mapStaff(row) {
  return {
    id: row.id,
    username: row.username,
    displayName: row.display_name || row.username,
    isActive: row.is_active !== false,
    createdAt: row.created_at,
  };
}

function cleanUsername(raw) {
  const username = String(raw || '').trim().toLowerCase();
  if (!/^[a-z0-9._-]{3,24}$/.test(username)) {
    throw new KashierError('اسم المستخدم من 3 إلى 24 حرفاً إنجليزياً أو رقماً بدون مسافات.');
  }
  return username;
}

function cleanDisplayName(raw) {
  const name = String(raw || '').trim().replace(/\s+/g, ' ');
  if (name.length < 2 || name.length > 40) throw new KashierError('اكتب اسم الموظف (2 إلى 40 حرفاً).');
  return name;
}

function cleanPassword(raw) {
  const password = String(raw || '');
  if (password.length < PASSWORD_MIN || password.length > 64) {
    throw new KashierError(`كلمة المرور ${PASSWORD_MIN} أحرف أو أرقام على الأقل.`);
  }
  return password;
}

async function listStaff(merchantPhone) {
  const store = await requirePosStore(merchantPhone);
  const { data, error } = await assertSupabaseAdmin()
    .from('kashier_staff')
    .select(STAFF_COLUMNS)
    .eq('merchant_phone', store.phone)
    .order('created_at', { ascending: true });
  if (error) throw error;
  return (data || []).filter((row) => row.role !== 'catalog').map(mapStaff);
}

async function createStaff(merchantPhone, input = {}) {
  const store = await requirePosStore(merchantPhone);
  const username = cleanUsername(input.username);
  const displayName = cleanDisplayName(input.displayName);
  const password = cleanPassword(input.password);
  const existing = await listStaff(store.phone);
  if (existing.length >= STAFF_LIMIT) throw new KashierError('وصلت للحد الأعلى لعدد الموظفين.');
  if (existing.some((s) => s.username === username)) {
    throw new KashierError('اسم المستخدم مستعمل لموظف آخر في المتجر.', 409);
  }
  const { data, error } = await assertSupabaseAdmin()
    .from('kashier_staff')
    .insert({
      merchant_phone: store.phone,
      username,
      display_name: displayName,
      pin_hash: hashPin(password),
      role: 'cashier',
      department: 'both',
      is_active: true,
      token_valid_after: tokenCutoffIso(),
    })
    .select(STAFF_COLUMNS)
    .maybeSingle();
  if (error) {
    if (/duplicate|unique/i.test(error.message || '')) {
      throw new KashierError('اسم المستخدم مستعمل لموظف آخر في المتجر.', 409);
    }
    throw error;
  }
  return mapStaff(data);
}

/** تعديل الاسم أو كلمة المرور أو الإيقاف. تغيير كلمة المرور أو الإيقاف يُخرج الموظف فوراً. */
async function updateStaff(merchantPhone, staffId, input = {}) {
  const store = await requirePosStore(merchantPhone);
  const patch = {};
  if (input.displayName !== undefined) patch.display_name = cleanDisplayName(input.displayName);
  if (input.password !== undefined && input.password !== '') {
    patch.pin_hash = hashPin(cleanPassword(input.password));
  }
  if (input.isActive !== undefined) patch.is_active = input.isActive === true;
  if (!Object.keys(patch).length) throw new KashierError('لا يوجد تعديل.');
  if (patch.pin_hash || patch.is_active === false) {
    patch.token_valid_after = tokenCutoffIso();
  }
  const { data, error } = await assertSupabaseAdmin()
    .from('kashier_staff')
    .update(patch)
    .eq('id', String(staffId || ''))
    .eq('merchant_phone', store.phone)
    .neq('role', 'catalog')
    .select(STAFF_COLUMNS)
    .maybeSingle();
  if (error) throw error;
  if (!data) throw new KashierError('الموظف غير موجود.', 404);
  staffAuthCache.delete(data.id);
  return mapStaff(data);
}

// ── صلاحية توكن الموظف (إيقاف/تغيير كلمة المرور يُبطله) ───────────────────

const staffAuthCache = new Map();

async function loadStaffAuth(staffId) {
  const cached = staffAuthCache.get(staffId);
  if (cached && cached.at > Date.now() - CACHE_MS) return cached.state;
  const { data, error } = await assertSupabaseAdmin()
    .from('kashier_staff')
    .select('id, merchant_phone, is_active, token_valid_after')
    .eq('id', staffId)
    .maybeSingle();
  if (error) throw error;
  const state = data
    ? {
        merchantPhone: data.merchant_phone,
        active: data.is_active !== false,
        validAfter: data.token_valid_after ? Math.floor(Date.parse(data.token_valid_after) / 1000) : 0,
      }
    : null;
  staffAuthCache.set(staffId, { at: Date.now(), state });
  return state;
}

/** يرمي إن أُوقف الموظف أو تغيّرت كلمة مروره بعد إصدار التوكن. */
async function assertStaffTokenValid({ staffId, iat, merchantPhone }) {
  const state = await loadStaffAuth(String(staffId || ''));
  if (
    !state ||
    !state.active ||
    state.merchantPhone !== merchantPhone ||
    !(Number(iat) >= state.validAfter)
  ) {
    throw new KashierError('انتهت جلسة الموظف. سجّل الدخول مجدداً.', 401);
  }
}

// ── من يحق له التصرف في طلب التطبيق ───────────────────────────────────────

function orderHandler(payload) {
  const h = payload?.handledBy;
  return h && typeof h === 'object' && h.staffId ? h : null;
}

/**
 * @param {'take'|'continue'} kind take = قبول/رفض/تعديل طلب جديد، continue = ما بعد القبول.
 * @param {{staffId:string}|null} staff null = المدير (يتصرف بأي طلب).
 */
function assertCanActOnOrder({ statusKey, payload }, staff, kind) {
  if (!staff) return;
  const handler = orderHandler(payload);
  const mine = handler?.staffId === staff.staffId;
  if (kind === 'take') {
    if (!['pending', 'adjustment_pending'].includes(statusKey)) {
      throw new KashierError(
        handler && !mine ? `هذا الطلب قبله ${handler.name || 'موظف آخر'}.` : 'هذا الطلب لم يعد جديداً.',
        409,
      );
    }
    if (handler && !mine) throw new KashierError(`هذا الطلب مع ${handler.name || 'موظف آخر'}.`, 409);
    return;
  }
  if (!mine) throw new KashierError('هذا الطلب ليس من طلباتك.', 403);
}

/** يظهر للموظف: الجديد غير المحجوز لغيره، وما قبله هو. */
function visibleToStaff(order, staff) {
  if (!staff) return true;
  const handler = orderHandler(order.payload);
  if (handler) return handler.staffId === staff.staffId;
  return ['pending', 'adjustment_pending'].includes(order.statusKey);
}

function actorStamp(staff, now = new Date()) {
  return staff
    ? { staffId: staff.staffId, name: staff.displayName || '', at: now.toISOString() }
    : { staffId: null, name: 'المدير', at: now.toISOString() };
}

const orderLocks = new Map();

/** يسلسل التعديلات على الطلب نفسه حتى لا يقبله موظفان معاً. */
async function withOrderLock(orderId, task) {
  const previous = orderLocks.get(orderId) || Promise.resolve();
  const run = previous.then(task, task);
  const settled = run.catch(() => {});
  orderLocks.set(orderId, settled);
  try {
    return await run;
  } finally {
    if (orderLocks.get(orderId) === settled) orderLocks.delete(orderId);
  }
}

// ── الورديات (لكل موظف وردية مستقلة) ──────────────────────────────────────

async function getOpenStaffShift(merchantPhone, staffId) {
  const { data, error } = await assertSupabaseAdmin()
    .from('kashier_shifts')
    .select('*')
    .eq('merchant_phone', merchantPhone)
    .eq('staff_id', staffId)
    .is('closed_at', null)
    .order('opened_at', { ascending: false })
    .limit(1)
    .maybeSingle();
  if (error) throw error;
  return data || null;
}

async function openStaffShift(merchantPhone, staff, openingCash) {
  const store = await requirePosStore(merchantPhone);
  const cash = Number(openingCash);
  if (!Number.isFinite(cash) || cash < 0) throw new KashierError('اكتب مبلغ النقد الموجود في الصندوق.');
  const existing = await getOpenStaffShift(store.phone, staff.staffId);
  if (existing) return existing;
  const { data, error } = await assertSupabaseAdmin()
    .from('kashier_shifts')
    .insert({
      merchant_phone: store.phone,
      staff_id: staff.staffId,
      department: 'both',
      cashier_name: staff.displayName || '',
      opening_cash: cash,
    })
    .select()
    .maybeSingle();
  if (error) throw error;
  return data;
}

async function sumSales(merchantPhone, staffId, sinceIso, untilIso) {
  let query = assertSupabaseAdmin()
    .from('kashier_pos_sales')
    .select('total, payment_method')
    .eq('merchant_phone', merchantPhone)
    .eq('staff_id', staffId)
    .gte('created_at', sinceIso);
  if (untilIso) query = query.lt('created_at', untilIso);
  const { data, error } = await query;
  if (error) throw error;
  let total = 0;
  let cash = 0;
  for (const row of data || []) {
    total += Number(row.total || 0);
    if (String(row.payment_method || 'cash') === 'cash') cash += Number(row.total || 0);
  }
  return { total, cash, count: (data || []).length };
}

async function closeStaffShift(merchantPhone, staff, closingCash, notes) {
  const store = await requirePosStore(merchantPhone);
  const open = await getOpenStaffShift(store.phone, staff.staffId);
  if (!open) throw new KashierError('لا توجد وردية مفتوحة.');
  const counted = Number(closingCash);
  if (!Number.isFinite(counted) || counted < 0) throw new KashierError('اكتب النقد الموجود في الصندوق الآن.');
  const sales = await sumSales(store.phone, staff.staffId, open.opened_at);
  const { data, error } = await assertSupabaseAdmin()
    .from('kashier_shifts')
    .update({
      closed_at: new Date().toISOString(),
      closing_cash: counted,
      expected_cash: Number(open.opening_cash || 0) + sales.cash,
      sales_total: sales.total,
      orders_count: sales.count,
      notes: String(notes || '').trim().slice(0, 300) || null,
    })
    .eq('id', open.id)
    .is('closed_at', null)
    .select()
    .maybeSingle();
  if (error) throw error;
  if (!data) throw new KashierError('أُغلقت الوردية مسبقاً.', 409);
  return data;
}

async function currentShiftSummary(merchantPhone, staff) {
  const open = await getOpenStaffShift(merchantPhone, staff.staffId);
  if (!open) return null;
  const sales = await sumSales(merchantPhone, staff.staffId, open.opened_at);
  return {
    ...open,
    salesTotal: sales.total,
    salesCount: sales.count,
    expectedCash: Number(open.opening_cash || 0) + sales.cash,
  };
}

// ── البيع في المحل ────────────────────────────────────────────────────────

const PAYMENT_METHODS = new Set(['cash', 'card']);

/**
 * السعر والإجمالي يُحسبان من منتجات المتجر نفسه — لا يُوثق بسعر يرسله البرنامج.
 * @param {Array<{id:string,price:number,stockQuantity:number|null,nameAr:string}>} products منتجات المتجر
 */
function priceSale(items, products) {
  const byId = new Map(products.map((p) => [String(p.id), p]));
  const lines = [];
  for (const raw of Array.isArray(items) ? items : []) {
    const id = String(raw?.productId || raw?.id || '').trim();
    const qty = Number.parseInt(String(raw?.quantity ?? raw?.qty ?? 1), 10);
    const product = byId.get(id);
    if (!product) throw new KashierError('منتج غير موجود في المتجر. حدّث القائمة.');
    if (!(qty >= 1 && qty <= 999)) throw new KashierError('كمية غير صحيحة.');
    lines.push({ productId: id, name: product.nameAr || 'صنف', qty, unitPrice: Number(product.price || 0) });
  }
  if (!lines.length) throw new KashierError('السلة فارغة.');
  if (lines.length > 200) throw new KashierError('أصناف كثيرة في بيع واحد.');
  const total = lines.reduce((sum, l) => sum + l.qty * l.unitPrice, 0);
  return { lines, total };
}

async function recordSale(merchantPhone, staff, body, products) {
  const store = await requirePosStore(merchantPhone);
  if (staff && !(await getOpenStaffShift(store.phone, staff.staffId))) {
    throw new KashierError('افتح ورديتك أولاً.');
  }
  const paymentMethod = String(body.paymentMethod || 'cash');
  if (!PAYMENT_METHODS.has(paymentMethod)) throw new KashierError('طريقة دفع غير معروفة.');
  const { lines, total } = priceSale(body.items, products);
  const clientId = String(body.id || '').trim();
  const id = /^[A-Za-z0-9-]{8,64}$/.test(clientId) ? clientId : `sale-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const row = {
    id,
    merchant_phone: store.phone,
    staff_id: staff ? staff.staffId : null,
    cashier_name: staff ? staff.displayName || '' : 'المدير',
    department: 'both',
    total,
    payment_method: paymentMethod,
    items: lines,
    created_at: new Date().toISOString(),
  };
  // id ثابت من البرنامج: إعادة الإرسال بعد انقطاع لا تُسجّل البيع مرتين.
  const { data, error } = await assertSupabaseAdmin()
    .from('kashier_pos_sales')
    .insert(row)
    .select()
    .maybeSingle();
  if (error) {
    if (/duplicate|unique/i.test(error.message || '')) {
      const { data: existing } = await assertSupabaseAdmin()
        .from('kashier_pos_sales')
        .select('*')
        .eq('id', id)
        .eq('merchant_phone', store.phone)
        .maybeSingle();
      if (existing) return { sale: mapSale(existing), duplicate: true };
    }
    throw error;
  }
  return { sale: mapSale(data), duplicate: false };
}

function mapSale(row) {
  return {
    id: String(row.id),
    total: Number(row.total || 0),
    paymentMethod: String(row.payment_method || 'cash'),
    staffId: row.staff_id || null,
    cashierName: String(row.cashier_name || ''),
    items: Array.isArray(row.items) ? row.items : [],
    createdAt: String(row.created_at || ''),
  };
}

async function listSales(merchantPhone, { staffId, from, to } = {}) {
  const range = dayRange(from, to);
  let query = assertSupabaseAdmin()
    .from('kashier_pos_sales')
    .select('*')
    .eq('merchant_phone', merchantPhone)
    .gte('created_at', range.startIso)
    .lt('created_at', range.endIso)
    .order('created_at', { ascending: false })
    .limit(500);
  if (staffId === 'manager') query = query.is('staff_id', null);
  else if (staffId) query = query.eq('staff_id', staffId);
  const { data, error } = await query;
  if (error) throw error;
  return (data || []).map(mapSale);
}

// ── التقرير ───────────────────────────────────────────────────────────────

const DONE_STATUSES = new Set(['completed', 'delivered', 'cash_received']);
const REJECTED_STATUSES = new Set(['rejected', 'cancelled']);

/**
 * @param {{staffId?:string|null}} options staffId يحصر التقرير بموظف (الموظف يرى نفسه فقط).
 */
async function buildReport(merchantPhone, { staffId, from, to } = {}) {
  const store = await requirePosStore(merchantPhone);
  const range = dayRange(from, to);
  const supabase = assertSupabaseAdmin();
  const [sales, ordersRes, shiftsRes, staffList] = await Promise.all([
    listSales(store.phone, { staffId, from: range.from, to: range.to }),
    supabase
      .from('customer_orders')
      .select('id, status_key, order_payload, created_at')
      .eq('merchant_phone', store.phone)
      .gte('created_at', range.startIso)
      .lt('created_at', range.endIso)
      .limit(2000),
    (() => {
      let q = supabase
        .from('kashier_shifts')
        .select('*')
        .eq('merchant_phone', store.phone)
        .gte('opened_at', range.startIso)
        .lt('opened_at', range.endIso)
        .order('opened_at', { ascending: false })
        .limit(200);
      if (staffId) q = q.eq('staff_id', staffId);
      return q;
    })(),
    listStaff(store.phone),
  ]);
  if (ordersRes.error) throw ordersRes.error;
  if (shiftsRes.error) throw shiftsRes.error;

  const people = new Map();
  const person = (id, name) => {
    const key = id || 'manager';
    if (!people.has(key)) {
      people.set(key, {
        staffId: id || null,
        name: name || (id ? 'موظف' : 'المدير'),
        posTotal: 0,
        posCount: 0,
        ordersAccepted: 0,
        ordersCompleted: 0,
        ordersTotal: 0,
        ordersRejected: 0,
      });
    }
    return people.get(key);
  };
  for (const s of staffList) {
    if (!staffId || s.id === staffId) person(s.id, s.displayName);
  }
  for (const sale of sales) {
    const p = person(sale.staffId, sale.cashierName);
    p.posTotal += sale.total;
    p.posCount += 1;
  }

  let waiting = 0;
  for (const row of ordersRes.data || []) {
    const payload = row.order_payload && typeof row.order_payload === 'object' ? row.order_payload : {};
    const status = String(row.status_key || payload.statusKey || '');
    const handler = payload.handledBy && typeof payload.handledBy === 'object' ? payload.handledBy : null;
    if (!handler) {
      if (['pending', 'adjustment_pending'].includes(status) && !staffId) waiting += 1;
      continue;
    }
    const handlerId = handler.staffId || null;
    if (staffId && handlerId !== staffId) continue;
    const p = person(handlerId, handler.name);
    if (REJECTED_STATUSES.has(status)) {
      p.ordersRejected += 1;
      continue;
    }
    p.ordersAccepted += 1;
    if (DONE_STATUSES.has(status)) {
      p.ordersCompleted += 1;
      p.ordersTotal += Number(payload.itemsSubtotalIqd || payload.price || 0);
    }
  }

  const byStaff = [...people.values()];
  const sum = (key) => byStaff.reduce((total, p) => total + p[key], 0);
  return {
    from: range.from,
    to: range.to,
    totals: {
      posTotal: sum('posTotal'),
      posCount: sum('posCount'),
      ordersAccepted: sum('ordersAccepted'),
      ordersCompleted: sum('ordersCompleted'),
      ordersTotal: sum('ordersTotal'),
      ordersRejected: sum('ordersRejected'),
      ordersWaiting: waiting,
    },
    byStaff,
    shifts: (shiftsRes.data || []).map((s) => ({
      id: s.id,
      staffId: s.staff_id,
      cashierName: s.cashier_name,
      openedAt: s.opened_at,
      closedAt: s.closed_at,
      openingCash: Number(s.opening_cash || 0),
      closingCash: s.closing_cash === null ? null : Number(s.closing_cash),
      expectedCash: s.expected_cash === null ? null : Number(s.expected_cash),
      salesTotal: Number(s.sales_total || 0),
    })),
    sales: sales.slice(0, 200),
  };
}

// ── منتجات المتجر (المدير يعدّل السعر والمخزون) ──────────────────────────

async function updateProduct(merchantPhone, productId, input = {}, ownedProducts) {
  const store = await requirePosStore(merchantPhone);
  const product = ownedProducts.find((p) => String(p.id) === String(productId));
  if (!product) throw new KashierError('المنتج غير موجود في متجرك.', 404);
  const patch = {};
  if (input.price !== undefined) {
    const price = Number.parseInt(String(input.price), 10);
    if (!(price >= 0 && price <= 100_000_000)) throw new KashierError('سعر غير صحيح.');
    patch.price = price;
  }
  if (input.stockQuantity !== undefined) {
    if (input.stockQuantity === null || input.stockQuantity === '') {
      patch.stock_quantity = null;
    } else {
      const stock = Number.parseInt(String(input.stockQuantity), 10);
      if (!(stock >= 0 && stock <= 1_000_000)) throw new KashierError('كمية غير صحيحة.');
      patch.stock_quantity = stock;
      if (stock === 0) patch.is_available = false;
    }
  }
  if (input.barcode !== undefined) {
    const barcode = String(input.barcode || '').trim();
    if (barcode.length > 64) throw new KashierError('الباركود طويل جداً.');
    patch.barcode = barcode || null;
  }
  if (input.isAvailable !== undefined && patch.is_available === undefined) {
    patch.is_available = input.isAvailable === true;
  }
  if (!Object.keys(patch).length) throw new KashierError('لا يوجد تعديل.');
  patch.updated_at = new Date().toISOString();
  const { data, error } = await assertSupabaseAdmin()
    .from('merchant_products')
    .update(patch)
    .eq('id', String(product.id))
    .select('id')
    .maybeSingle();
  if (error) throw error;
  if (!data) throw new KashierError('تعذّر حفظ المنتج.');
  return { id: data.id, store: store.phone };
}

module.exports = {
  KashierError,
  PASSWORD_MIN,
  baghdadToday,
  dayRange,
  loginLockKey,
  assertNotLocked,
  recordLoginFailure,
  clearLoginFailures,
  getStore,
  requirePosStore,
  listStaff,
  createStaff,
  updateStaff,
  assertStaffTokenValid,
  assertCanActOnOrder,
  visibleToStaff,
  actorStamp,
  withOrderLock,
  getOpenStaffShift,
  openStaffShift,
  closeStaffShift,
  currentShiftSummary,
  priceSale,
  recordSale,
  listSales,
  buildReport,
  updateProduct,
};
