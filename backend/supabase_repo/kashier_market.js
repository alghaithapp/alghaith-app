'use strict';
/**
 * كاشير متجر واحد بعدة موظفين: كل موظف له مبيعاته ودوامه وطلبات التطبيق التي قبلها،
 * والمدير (صاحب المتجر) يدير الموظفين ويتابع الجميع.
 */
const crypto = require('crypto');
const { assertSupabaseAdmin, resolvePhoneKey, getPhoneVariants } = require('./common');
const { hashPin } = require('./kashier_staff');
const posConfig = require('./kashier_pos_config');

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

// ── تنبيه المخزون: حد عام للمتجر، وحد خاص لأي منتج (في pos_config.stockAlerts) ──

const DEFAULT_LOW_STOCK_AT = 5;

function cleanAlertAt(raw) {
  const n = Number.parseInt(String(raw), 10);
  if (!Number.isFinite(n) || n < 0 || n > 9999) throw new KashierError('حد التنبيه رقم من 0 إلى 9999.');
  return n;
}

function readStockAlerts(config) {
  const raw = config && typeof config.stockAlerts === 'object' && config.stockAlerts ? config.stockAlerts : {};
  let defaultAt = DEFAULT_LOW_STOCK_AT;
  try {
    if (raw.defaultAt !== undefined) defaultAt = cleanAlertAt(raw.defaultAt);
  } catch {
    defaultAt = DEFAULT_LOW_STOCK_AT;
  }
  const byProduct = {};
  if (raw.byProduct && typeof raw.byProduct === 'object') {
    for (const [id, value] of Object.entries(raw.byProduct)) {
      const n = Number.parseInt(String(value), 10);
      if (Number.isFinite(n) && n >= 0 && n <= 9999) byProduct[id] = n;
    }
  }
  return { defaultAt, byProduct };
}

/**
 * تعديل pos_config بأمان: قراءة حديثة ثم كتابة، بالتتابع لكل متجر.
 * @param {(config:object) => any} mutate يعدّل config ويرجع النتيجة
 */
async function updatePosConfig(phone, mutate) {
  return withStoreProductLock(`config:${phone}`, async () => {
    const { data, error } = await assertSupabaseAdmin()
      .from('merchant_profiles')
      .select('pos_config')
      .eq('phone', phone)
      .maybeSingle();
    if (error) throw error;
    const config = data?.pos_config && typeof data.pos_config === 'object' ? { ...data.pos_config } : {};
    const result = await mutate(config);
    const { error: saveError } = await assertSupabaseAdmin()
      .from('merchant_profiles')
      .update({ pos_config: config })
      .eq('phone', phone);
    if (saveError) throw saveError;
    storeCache.delete(phone);
    return result;
  });
}

/** إشعار يُحفظ في سجل المتجر. لا يُفشل العملية الأصلية إن تعذّر حفظه. */
async function notify(phone, notice) {
  try {
    await updatePosConfig(phone, (config) => posConfig.pushNotice(config, notice));
  } catch (error) {
    console.error('kashier notice error:', error?.message || error);
  }
}

/** المستخدم الذي نفّذ العملية: المدير أو موظف. */
function actorOf(staff) {
  return staff
    ? { key: `staff:${staff.staffId}`, name: staff.displayName || 'موظف', role: staff.role === 'stock' ? 'stock' : 'cashier' }
    : { key: 'manager', name: 'المدير', role: 'manager' };
}

const fmt = (n) => Number(n || 0).toLocaleString('en-US');

/**
 * يحفظ حد التنبيه العام أو حد منتج واحد (null = يرجع للحد العام)،
 * ومدة التنبيه قبل انتهاء الصلاحية.
 */
async function saveStockAlerts(merchantPhone, { defaultAt, productId, productAt, expiryWarnDays } = {}) {
  const store = await requirePosStore(merchantPhone);
  return updatePosConfig(store.phone, (config) => {
    const alerts = readStockAlerts(config);
    if (defaultAt !== undefined) alerts.defaultAt = cleanAlertAt(defaultAt);
    if (productId) {
      if (productAt === null || productAt === '') delete alerts.byProduct[String(productId)];
      else alerts.byProduct[String(productId)] = cleanAlertAt(productAt);
    }
    config.stockAlerts = alerts;
    if (expiryWarnDays !== undefined) {
      const expiry = posConfig.readExpiry(config);
      expiry.warnDays = posConfig.cleanWarnDays(expiryWarnDays);
      config.expiry = expiry;
    }
    return { ...alerts, expiryWarnDays: posConfig.readExpiry(config).warnDays };
  });
}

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
        stockAlerts: readStockAlerts(config),
        expiry: posConfig.readExpiry(config),
        offers: posConfig.readOffers(config),
        config,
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

/** cashier = بيع في المحل وطلبات التطبيق، stock = إدخال المنتجات واستلام البضاعة فقط. */
const STAFF_ROLES = new Set(['cashier', 'stock']);

function cleanRole(raw) {
  const role = String(raw || 'cashier').trim();
  if (!STAFF_ROLES.has(role)) throw new KashierError('نوع الحساب غير صحيح.');
  return role;
}

function mapStaff(row) {
  return {
    id: row.id,
    username: row.username,
    role: row.role === 'stock' ? 'stock' : 'cashier',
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
  const role = cleanRole(input.role);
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
      role,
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
  if (input.role !== undefined) patch.role = cleanRole(input.role);
  if (!Object.keys(patch).length) throw new KashierError('لا يوجد تعديل.');
  // الصلاحية محفوظة داخل التوكن، فتغييرها يُخرج الموظف ليدخل بالصلاحية الجديدة.
  if (patch.pin_hash || patch.is_active === false || patch.role) {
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

// ── الدوام (لكل موظف دوام مستقل) ──────────────────────────────────────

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
  await notify(store.phone, {
    kind: 'shift',
    text: `${staff.displayName || 'موظف'} بدأ دوامه — نقد الصندوق ${fmt(cash)}`,
    roles: ['manager'],
    by: actorOf(staff).key,
  });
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
  if (!open) throw new KashierError('لا يوجد دوام مفتوح.');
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
  if (!data) throw new KashierError('أُغلق الدوام مسبقاً.', 409);
  const diff = counted - Number(data.expected_cash || 0);
  const cashNote = diff === 0 ? 'الصندوق مطابق' : diff > 0 ? `زيادة ${fmt(diff)}` : `نقص ${fmt(-diff)}`;
  await notify(store.phone, {
    kind: diff === 0 ? 'shift' : 'warn',
    text: `${staff.displayName || 'موظف'} أغلق دوامه — المبيعات ${fmt(sales.total)} · ${cashNote}`,
    roles: ['manager'],
    by: actorOf(staff).key,
  });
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
    const line = { productId: id, name: product.nameAr || 'صنف', qty, unitPrice: Number(product.price || 0) };
    // منتج عليه عرض: نحفظ السعر قبل الخصم ليظهر في الفاتورة.
    if (Number(product.basePrice) > line.unitPrice) line.listPrice = Number(product.basePrice);
    lines.push(line);
  }
  if (!lines.length) throw new KashierError('السلة فارغة.');
  if (lines.length > 200) throw new KashierError('أصناف كثيرة في بيع واحد.');
  const total = lines.reduce((sum, l) => sum + l.qty * l.unitPrice, 0);
  return { lines, total };
}

async function recordSale(merchantPhone, staff, body, products) {
  const store = await requirePosStore(merchantPhone);
  if (staff && !(await getOpenStaffShift(store.phone, staff.staffId))) {
    throw new KashierError('افتح دوامك أولاً.');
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
    if (s.role === 'stock') continue;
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

// ── منتجات المتجر: إدخال بالباركود واستلام البضاعة وتعديل السعر ──────────────

const PRODUCT_COLUMNS =
  'id, phone, name_ar, price, stock_quantity, barcode, category, sub_category, section_id, image, image_url, is_available, is_approved, approval_status, created_at';
const PRODUCT_PAGE = 1000;
const PRODUCT_MAX = 5000;
const SUB_CATEGORIES = new Set([
  'food_items',
  'home_goods',
  'grocery',
  'meat',
  'electrical_appliances',
  'clothing',
  'shoes_bags',
  'cosmetics',
  'gifts',
  'construction',
]);

/** حالة المنتج في تطبيق الغيث كما يراها الموظف. */
function appStatusOf(row, hasImage) {
  if (row.is_approved === true) return 'published';
  if (String(row.approval_status || '') === 'rejected') return 'rejected';
  return hasImage ? 'pending' : 'needs_image';
}

function mapStoreProduct(row) {
  const image = String(row.image_url || row.image || '').trim();
  const hasImage = Boolean(image);
  return {
    id: String(row.id),
    nameAr: String(row.name_ar || ''),
    barcode: String(row.barcode || ''),
    price: Number(row.price || 0),
    stockQuantity: row.stock_quantity === null || row.stock_quantity === undefined ? null : Number(row.stock_quantity),
    category: String(row.category || ''),
    subCategory: String(row.sub_category || ''),
    sectionId: String(row.section_id || ''),
    // الصور المحفوظة نصاً (base64) ثقيلة؛ نرسل الرابط فقط.
    image: /^https?:\/\//i.test(image) ? image : '',
    hasImage,
    appStatus: appStatusOf(row, hasImage),
    isAvailable: row.is_available !== false,
  };
}

/** كل منتجات المتجر مع الباركود (حتى 5000). */
async function listStoreProducts(merchantPhone) {
  let store = await requirePosStore(merchantPhone);
  if (await endExpiredOffers(store)) store = await requirePosStore(store.phone);
  const variants = getPhoneVariants(store.phone);
  const rows = [];
  for (let from = 0; from < PRODUCT_MAX; from += PRODUCT_PAGE) {
    const { data, error } = await assertSupabaseAdmin()
      .from('merchant_products')
      .select(PRODUCT_COLUMNS)
      .in('phone', variants.length ? variants : [store.phone])
      .order('created_at', { ascending: false })
      .order('id', { ascending: true })
      .range(from, from + PRODUCT_PAGE - 1);
    if (error) throw error;
    rows.push(...(data || []));
    if (!data || data.length < PRODUCT_PAGE) break;
  }
  return rows.map((row) => decorate(mapStoreProduct(row), store));
}

/**
 * يضيف للمنتج: حد «قارب على النفاد»، وحالة الصلاحية، والعرض الحالي (السعر قبل الخصم).
 * @param {{stockAlerts?:object, expiry?:object, offers?:object}} store
 */
function decorate(product, store, today = baghdadToday()) {
  const { expiry: _expiry, offer: _offer, basePrice: _base, ...plain } = product;
  const a = store?.stockAlerts || { defaultAt: DEFAULT_LOW_STOCK_AT, byProduct: {} };
  const own = a.byProduct[plain.id];
  const out = { ...plain, lowStockAt: own ?? a.defaultAt, lowStockOwn: own !== undefined };
  const expiry = store?.expiry;
  const batches = expiry?.byProduct?.[product.id];
  if (batches?.length) {
    const info = posConfig.expiryInfo(batches, product.stockQuantity, expiry.warnDays, today);
    if (info) out.expiry = info;
  }
  const offer = store?.offers?.[product.id];
  if (offer && !posConfig.offerEnded(offer, today)) {
    out.offer = { kind: offer.kind, value: offer.value, endsOn: offer.endsOn };
    out.basePrice = offer.basePrice;
  }
  return out;
}

function cleanProductName(raw) {
  const name = String(raw || '').replace(/\s+/g, ' ').trim();
  if (name.length < 2 || name.length > 80) throw new KashierError('اسم المنتج من 2 إلى 80 حرفاً.');
  return name;
}

function cleanPrice(raw) {
  const price = Number.parseInt(String(raw ?? ''), 10);
  if (!(price > 0 && price <= 100_000_000)) throw new KashierError('اكتب سعر بيع صحيح.');
  return price;
}

function cleanQuantity(raw, { min = 0 } = {}) {
  const qty = Number.parseInt(String(raw ?? ''), 10);
  if (!(qty >= min && qty <= 1_000_000)) throw new KashierError('كمية غير صحيحة.');
  return qty;
}

function cleanBarcode(raw) {
  const barcode = String(raw || '').replace(/\s+/g, '').trim();
  if (!barcode) return '';
  if (!/^[0-9A-Za-z.\-]{3,32}$/.test(barcode)) throw new KashierError('الباركود غير صحيح.');
  return barcode;
}

function ean13CheckDigit(first12) {
  let sum = 0;
  for (let i = 0; i < 12; i += 1) sum += Number(first12[i]) * (i % 2 ? 3 : 1);
  return String((10 - (sum % 10)) % 10);
}

/** باركود داخلي EAN-13 يبدأ بـ 20 (مخصص للاستخدام داخل المحل) غير مكرر في المتجر. */
function generateStoreBarcode(taken, rand = () => crypto.randomInt(0, 10_000_000_000)) {
  for (let i = 0; i < 50; i += 1) {
    const body = `20${String(rand()).padStart(10, '0')}`;
    const code = body + ean13CheckDigit(body);
    if (!taken.has(code)) return code;
  }
  throw new KashierError('تعذّر توليد باركود. حاول مجدداً.', 500);
}

function assertBarcodeFree(products, barcode, exceptId) {
  const other = products.find((p) => p.barcode === barcode && p.id !== String(exceptId || ''));
  if (other) throw new KashierError(`هذا الباركود مسجّل لمنتج آخر: ${other.nameAr}`, 409);
}

async function invalidateCatalogCaches() {
  try {
    const { invalidateCache, invalidateCachePrefix } = require('../lib/response_cache');
    await Promise.all([
      invalidateCachePrefix('marketplace:catalog-products:'),
      invalidateCachePrefix('marketplace:store-products:'),
    ]);
    invalidateCache('marketplace:offer-catalog-products');
  } catch (_) {
    // الكاش اختياري
  }
}

const productLocks = new Map();

/** ينفّذ عمليات المنتجات لمتجر واحد بالتتابع (منع تكرار الباركود عند الإدخال المتزامن). */
function withStoreProductLock(phone, fn) {
  const previous = productLocks.get(phone) || Promise.resolve();
  const run = previous.catch(() => {}).then(fn);
  const tail = run.catch(() => {});
  productLocks.set(phone, tail);
  tail.then(() => {
    if (productLocks.get(phone) === tail) productLocks.delete(phone);
  });
  return run;
}

/** تاريخ انتهاء لدفعة جديدة: اختياري، ولا يكون قد مضى. */
function cleanNewExpiry(raw) {
  if (raw === undefined || raw === null || raw === '') return null;
  const on = posConfig.cleanExpiryDate(raw);
  if (on < baghdadToday()) throw new KashierError('تاريخ الانتهاء مضى.');
  return on;
}

async function addExpiryBatch(phone, productId, on, qty) {
  return updatePosConfig(phone, (config) => {
    const expiry = posConfig.readExpiry(config);
    expiry.byProduct[productId] = posConfig.addBatch(expiry.byProduct[productId], on, qty);
    config.expiry = expiry;
    return expiry;
  });
}

/**
 * منتج جديد من البرنامج. بدون صورة يبقى «معلّقاً» في تطبيق التاجر حتى تُضاف صورته.
 * @param {(phone:string, data:object) => Promise<object>} saveProduct saveMerchantProduct
 */
async function createProduct(merchantPhone, input = {}, saveProduct, actor = actorOf(null)) {
  const store = await requirePosStore(merchantPhone);
  const nameAr = cleanProductName(input.nameAr);
  const price = cleanPrice(input.price);
  const quantity = cleanQuantity(input.quantity);
  const subCategory = SUB_CATEGORIES.has(String(input.subCategory || '')) ? String(input.subCategory) : 'food_items';
  const wanted = cleanBarcode(input.barcode);
  const expiresOn = cleanNewExpiry(input.expiresOn);
  const sectionId = await cleanSectionId(store.phone, input.sectionId);
  const created = await withStoreProductLock(store.phone, async () => {
    const products = await listStoreProducts(store.phone);
    let barcode = wanted;
    if (barcode) assertBarcodeFree(products, barcode);
    else barcode = generateStoreBarcode(new Set(products.map((p) => p.barcode).filter(Boolean)));
    const saved = await saveProduct(store.phone, {
      name_ar: nameAr,
      price,
      stock_quantity: quantity,
      barcode,
      category: 'product',
      service_id: 'product',
      sub_category: subCategory,
      ...(sectionId ? { section_id: sectionId } : {}),
      is_available: quantity > 0,
    });
    return mapStoreProduct(saved || {});
  });
  let current = store;
  if (expiresOn && quantity > 0 && created.id) {
    current = { ...store, expiry: await addExpiryBatch(store.phone, created.id, expiresOn, quantity) };
  }
  if (actor.role !== 'manager') {
    await notify(store.phone, {
      kind: 'product',
      text: `${actor.name} أضاف منتجاً جديداً: «${created.nameAr}» × ${quantity}`,
      roles: ['manager'],
      by: actor.key,
      productId: created.id,
    });
  }
  return decorate(created, current);
}

/** استلام بضاعة لمنتج موجود: تُضاف الكمية إلى المخزون، مع تاريخ انتهائها إن وُجد. */
async function receiveStock(merchantPhone, productId, rawQuantity, { expiresOn: rawExpiry, actor = actorOf(null) } = {}) {
  const store = await requirePosStore(merchantPhone);
  const quantity = cleanQuantity(rawQuantity, { min: 1 });
  const expiresOn = cleanNewExpiry(rawExpiry);
  const variants = getPhoneVariants(store.phone);
  const db = assertSupabaseAdmin();
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const { data: row, error } = await db
      .from('merchant_products')
      .select(PRODUCT_COLUMNS)
      .eq('id', String(productId || ''))
      .in('phone', variants.length ? variants : [store.phone])
      .maybeSingle();
    if (error) throw error;
    if (!row) throw new KashierError('المنتج غير موجود في متجرك.', 404);
    const current = row.stock_quantity === null || row.stock_quantity === undefined ? null : Number(row.stock_quantity);
    const next = (current || 0) + quantity;
    if (next > 1_000_000) throw new KashierError('الكمية كبيرة جداً.');
    let update = db
      .from('merchant_products')
      .update({ stock_quantity: next, is_available: true, updated_at: new Date().toISOString() })
      .eq('id', row.id);
    // لا نكتب فوق بيع حدث بين القراءة والكتابة: نعيد المحاولة إن تغيّرت الكمية.
    update = current === null ? update.is('stock_quantity', null) : update.eq('stock_quantity', current);
    const { data: saved, error: saveError } = await update.select(PRODUCT_COLUMNS).maybeSingle();
    if (saveError) throw saveError;
    if (saved) {
      await invalidateCatalogCaches();
      const product = mapStoreProduct(saved);
      let latest = store;
      if (expiresOn) latest = { ...store, expiry: await addExpiryBatch(store.phone, product.id, expiresOn, quantity) };
      if (actor.role !== 'manager') {
        await notify(store.phone, {
          kind: 'stock',
          text: `${actor.name} استلم ${quantity} × «${product.nameAr}» — المخزون ${next}`,
          roles: ['manager'],
          by: actor.key,
          productId: product.id,
        });
      }
      return { product: decorate(product, latest), added: quantity };
    }
  }
  throw new KashierError('المنتج يتغيّر الآن. حاول مجدداً.', 409);
}

/** تعديل الاسم والسعر والكمية والباركود والتوفر لمنتج موجود. */
async function updateProduct(merchantPhone, productId, input = {}, actor = actorOf(null)) {
  const store = await requirePosStore(merchantPhone);
  return withStoreProductLock(store.phone, async () => {
    const products = await listStoreProducts(store.phone);
    const product = products.find((p) => p.id === String(productId));
    if (!product) throw new KashierError('المنتج غير موجود في متجرك.', 404);
    const fresh = await requirePosStore(store.phone);
    const offer = fresh.offers[product.id] && product.offer ? fresh.offers[product.id] : null;
    const oldBase = product.basePrice ?? product.price;
    let newBase = null;
    const patch = {};
    if (input.nameAr !== undefined) patch.name_ar = cleanProductName(input.nameAr);
    if (input.price !== undefined) {
      const base = cleanPrice(input.price);
      if (base !== oldBase) {
        newBase = base;
        // أثناء العرض: السعر المكتوب هو السعر الأصلي، ويُعاد حساب سعر العرض منه.
        patch.price = offer ? posConfig.offerPrice(base, offer.kind, offer.value) : base;
      }
    }
    if (input.subCategory !== undefined) {
      if (!SUB_CATEGORIES.has(String(input.subCategory))) throw new KashierError('القسم غير صحيح.');
      patch.sub_category = String(input.subCategory);
    }
    if (input.sectionId !== undefined) {
      const sectionId = await cleanSectionId(store.phone, input.sectionId);
      if (sectionId !== product.sectionId) patch.section_id = sectionId || null;
    }
    if (input.stockQuantity !== undefined) {
      if (input.stockQuantity === null || input.stockQuantity === '') {
        patch.stock_quantity = null;
      } else {
        patch.stock_quantity = cleanQuantity(input.stockQuantity);
        if (patch.stock_quantity === 0) patch.is_available = false;
      }
    }
    if (input.barcode !== undefined) {
      const barcode = cleanBarcode(input.barcode);
      if (barcode) assertBarcodeFree(products, barcode, product.id);
      patch.barcode = barcode || null;
    }
    if (input.isAvailable !== undefined && patch.is_available === undefined) {
      patch.is_available = input.isAvailable === true;
    }
    let latest = fresh;
    if (input.lowStockAt !== undefined) {
      const alerts = await saveStockAlerts(store.phone, { productId: product.id, productAt: input.lowStockAt });
      latest = { ...latest, stockAlerts: { defaultAt: alerts.defaultAt, byProduct: alerts.byProduct } };
      if (!Object.keys(patch).length) return decorate(product, latest);
    }
    if (!Object.keys(patch).length) throw new KashierError('لا يوجد تعديل.');
    patch.updated_at = new Date().toISOString();
    const { data, error } = await assertSupabaseAdmin()
      .from('merchant_products')
      .update(patch)
      .eq('id', product.id)
      .select(PRODUCT_COLUMNS)
      .maybeSingle();
    if (error) throw error;
    if (!data) throw new KashierError('تعذّر حفظ المنتج.');
    await invalidateCatalogCaches();
    if (newBase !== null) {
      if (offer) {
        latest = await updatePosConfig(store.phone, (config) => {
          const offers = { ...(config.offers || {}) };
          if (offers[product.id]) offers[product.id] = { ...offers[product.id], basePrice: newBase };
          config.offers = offers;
          return { ...latest, offers: posConfig.readOffers(config) };
        });
      }
      await notify(store.phone, {
        kind: 'price',
        text: `تغيّر سعر «${data.name_ar || product.nameAr}»: ${fmt(oldBase)} ← ${fmt(newBase)}`,
        roles: ['manager', 'cashier'],
        by: actor.key,
        productId: product.id,
      });
    }
    return decorate(mapStoreProduct(data), latest);
  });
}

/** يستبدل تواريخ انتهاء منتج: [{on, qty}] (قائمة فارغة = بلا تاريخ). */
async function setExpiryBatches(merchantPhone, productId, rawBatches) {
  const store = await requirePosStore(merchantPhone);
  const products = await listStoreProducts(store.phone);
  const product = products.find((p) => p.id === String(productId));
  if (!product) throw new KashierError('المنتج غير موجود في متجرك.', 404);
  if (!Array.isArray(rawBatches)) throw new KashierError('قائمة التواريخ غير صحيحة.');
  if (rawBatches.length > 12) throw new KashierError('أقصى عدد 12 تاريخاً للمنتج.');
  let batches = [];
  for (const raw of rawBatches) {
    batches = posConfig.addBatch(batches, posConfig.cleanExpiryDate(raw?.on), posConfig.cleanBatchQty(raw?.qty));
  }
  const expiry = await updatePosConfig(store.phone, (config) => {
    const next = posConfig.readExpiry(config);
    if (batches.length) next.byProduct[product.id] = batches;
    else delete next.byProduct[product.id];
    config.expiry = next;
    return next;
  });
  return decorate(product, { ...(await requirePosStore(store.phone)), expiry });
}

// ── أقسام المتجر في التطبيق ووقت التوصيل (واجهة «مواد غذائية») ─────────────

const SECTION_MAX = 40;

async function readStoreSections(phone) {
  const { readSections } = require('./grocery_market');
  const { data, error } = await assertSupabaseAdmin()
    .from('merchant_profiles')
    .select('product_sections')
    .eq('phone', phone)
    .maybeSingle();
  if (error) throw error;
  return readSections(data?.product_sections);
}

/** قسم المنتج: معرّف قسم موجود في المتجر، أو '' (بلا قسم). */
async function cleanSectionId(phone, raw) {
  const id = String(raw ?? '').trim();
  if (!id) return '';
  const sections = await readStoreSections(phone);
  if (!sections.some((s) => s.id === id)) throw new KashierError('القسم غير موجود.');
  return id;
}

function cleanSectionName(raw) {
  const name = String(raw || '').replace(/\s+/g, ' ').trim();
  if (name.length < 2 || name.length > 30) throw new KashierError('اسم القسم من 2 إلى 30 حرفاً.');
  return name;
}

function cleanDeliveryMinutes(raw) {
  const n = Number.parseInt(String(raw ?? ''), 10);
  if (!(n >= 1 && n <= 600)) throw new KashierError('وقت التوصيل بالدقائق من 1 إلى 600.');
  return n;
}

/** الأقسام مع عدد منتجات كل قسم، ووقت التوصيل. */
async function getStorefront(merchantPhone) {
  const { readDelivery } = require('./grocery_market');
  const store = await requirePosStore(merchantPhone);
  const [sections, products] = await Promise.all([readStoreSections(store.phone), listStoreProducts(store.phone)]);
  const counts = {};
  for (const p of products) if (p.sectionId) counts[p.sectionId] = (counts[p.sectionId] || 0) + 1;
  return {
    sections: sections.map((s) => ({ id: s.id, nameAr: s.nameAr, count: counts[s.id] || 0 })),
    delivery: readDelivery(store.config),
  };
}

async function invalidateStorefrontCaches() {
  await invalidateCatalogCaches();
  try {
    const { invalidateCachePrefix } = require('../lib/response_cache');
    await invalidateCachePrefix('marketplace:shopping-stores:');
  } catch (_) {
    // الكاش اختياري
  }
}

/**
 * يحفظ أقسام المتجر بالترتيب المرسل: [{id?, nameAr}]. القسم المحذوف تخرج منتجاته
 * إلى «بلا قسم».
 */
async function saveSections(merchantPhone, rawList, actor = actorOf(null)) {
  const store = await requirePosStore(merchantPhone);
  if (!Array.isArray(rawList)) throw new KashierError('قائمة الأقسام غير صحيحة.');
  if (rawList.length > SECTION_MAX) throw new KashierError(`أقصى عدد ${SECTION_MAX} قسماً.`);
  const change = await withStoreProductLock(`sections:${store.phone}`, async () => {
    const current = await readStoreSections(store.phone);
    const known = new Set(current.map((s) => s.id));
    const names = new Set();
    const next = rawList.map((raw, i) => {
      const nameAr = cleanSectionName(raw?.nameAr);
      if (names.has(nameAr)) throw new KashierError(`القسم «${nameAr}» مكرر.`);
      names.add(nameAr);
      let id = String(raw?.id || '').trim();
      if (!known.has(id)) id = `sec_${crypto.randomBytes(5).toString('hex')}`;
      return { id, name_ar: nameAr, nameAr, sort_order: i, sortOrder: i };
    });
    const db = assertSupabaseAdmin();
    const { error } = await db
      .from('merchant_profiles')
      .update({ product_sections: next })
      .eq('phone', store.phone);
    if (error) throw error;
    const kept = new Set(next.map((s) => s.id));
    const removed = current.map((s) => s.id).filter((id) => !kept.has(id));
    if (removed.length) {
      const variants = getPhoneVariants(store.phone);
      const { error: clearError } = await db
        .from('merchant_products')
        .update({ section_id: null, updated_at: new Date().toISOString() })
        .in('phone', variants.length ? variants : [store.phone])
        .in('section_id', removed);
      if (clearError) throw clearError;
    }
    const before = new Map(current.map((s) => [s.id, s.nameAr]));
    return {
      added: next.filter((s) => !before.has(s.id)).map((s) => s.nameAr),
      removed: current.filter((s) => !kept.has(s.id)).map((s) => s.nameAr),
      renamed: next.filter((s) => before.has(s.id) && before.get(s.id) !== s.nameAr).map((s) => s.nameAr),
    };
  });
  await invalidateStorefrontCaches();
  if (actor.role !== 'manager') {
    const parts = [];
    if (change.added.length) parts.push(`أضاف: ${change.added.join('، ')}`);
    if (change.renamed.length) parts.push(`عدّل: ${change.renamed.join('، ')}`);
    if (change.removed.length) parts.push(`حذف: ${change.removed.join('، ')}`);
    if (parts.length) {
      await notify(store.phone, {
        kind: 'product',
        text: `${actor.name} غيّر فئات المنتجات — ${parts.join(' · ')}`,
        roles: ['manager'],
        by: actor.key,
      });
    }
  }
  return getStorefront(store.phone);
}

/** يضيف فئة واحدة في آخر القائمة (أو يعيد الموجودة بنفس الاسم). */
async function addSection(merchantPhone, rawName, actor = actorOf(null)) {
  const store = await requirePosStore(merchantPhone);
  const nameAr = cleanSectionName(rawName);
  const result = await withStoreProductLock(`sections:${store.phone}`, async () => {
    const current = await readStoreSections(store.phone);
    const same = current.find((s) => s.nameAr === nameAr);
    if (same) return { id: same.id, created: false };
    if (current.length >= SECTION_MAX) throw new KashierError(`أقصى عدد ${SECTION_MAX} فئة.`);
    const id = `sec_${crypto.randomBytes(5).toString('hex')}`;
    const next = [...current, { id, nameAr, sortOrder: current.length }].map((s, i) => ({
      id: s.id,
      name_ar: s.nameAr,
      nameAr: s.nameAr,
      sort_order: i,
      sortOrder: i,
    }));
    const { error } = await assertSupabaseAdmin()
      .from('merchant_profiles')
      .update({ product_sections: next })
      .eq('phone', store.phone);
    if (error) throw error;
    return { id, created: true };
  });
  if (result.created) {
    await invalidateStorefrontCaches();
    if (actor.role !== 'manager') {
      await notify(store.phone, {
        kind: 'product',
        text: `${actor.name} أضاف فئة جديدة: «${nameAr}»`,
        roles: ['manager'],
        by: actor.key,
      });
    }
  }
  return { ...(await getStorefront(store.phone)), sectionId: result.id };
}

/** وقت التوصيل الظاهر للزبون (بالدقائق). min فارغ = إخفاؤه. */
async function saveDelivery(merchantPhone, { min, max } = {}) {
  const { readDelivery } = require('./grocery_market');
  const store = await requirePosStore(merchantPhone);
  const clear = min === null || min === undefined || min === '';
  let lo = null;
  let hi = null;
  if (!clear) {
    lo = cleanDeliveryMinutes(min);
    hi = max === null || max === undefined || max === '' ? lo : cleanDeliveryMinutes(max);
    if (hi < lo) throw new KashierError('أقصى وقت أقل من أدنى وقت.');
  }
  const delivery = await updatePosConfig(store.phone, (config) => {
    const storefront = { ...(config.storefront && typeof config.storefront === 'object' ? config.storefront : {}) };
    if (clear) {
      delete storefront.deliveryMin;
      delete storefront.deliveryMax;
    } else {
      storefront.deliveryMin = lo;
      storefront.deliveryMax = hi;
    }
    config.storefront = storefront;
    return readDelivery(config);
  });
  await invalidateStorefrontCaches();
  return { delivery };
}

// ── عروض الخصم: المدير يضعها على أي منتج، والسعر الأصلي يرجع عند انتهائها ──

async function writePrice(store, productId, price) {
  const variants = getPhoneVariants(store.phone);
  const { data, error } = await assertSupabaseAdmin()
    .from('merchant_products')
    .update({ price, updated_at: new Date().toISOString() })
    .eq('id', String(productId))
    .in('phone', variants.length ? variants : [store.phone])
    .select(PRODUCT_COLUMNS)
    .maybeSingle();
  if (error) throw error;
  return data;
}

function offerText(name, price, base, kind, value, endsOn) {
  const pct = kind === 'percent' ? ` (خصم ${value}٪)` : ` (خصم ${fmt(value)})`;
  return `عرض على «${name}»: ${fmt(price)} بدل ${fmt(base)}${pct}${endsOn ? ` حتى ${endsOn}` : ''}`;
}

/** عرض خصم بنسبة مئوية أو بمبلغ، مع تاريخ نهاية اختياري. */
async function setOffer(merchantPhone, productId, input = {}, actor = actorOf(null)) {
  const store = await requirePosStore(merchantPhone);
  return withStoreProductLock(store.phone, async () => {
    const products = await listStoreProducts(store.phone);
    const product = products.find((p) => p.id === String(productId));
    if (!product) throw new KashierError('المنتج غير موجود في متجرك.', 404);
    const base = product.basePrice ?? product.price;
    const kind = input.kind === 'amount' ? 'amount' : input.kind === 'percent' ? 'percent' : '';
    const value = Number(input.value);
    const price = posConfig.offerPrice(base, kind, value);
    let endsOn = null;
    if (input.endsOn) {
      if (!posConfig.isValidDate(String(input.endsOn))) throw new KashierError('تاريخ نهاية العرض غير صحيح.');
      endsOn = String(input.endsOn);
      if (endsOn < baghdadToday()) throw new KashierError('تاريخ نهاية العرض مضى.');
    }
    const now = new Date().toISOString();
    await updatePosConfig(store.phone, (config) => {
      config.offers = { ...(config.offers || {}), [product.id]: { kind, value, basePrice: base, endsOn, at: now, by: actor.name } };
    });
    let saved;
    try {
      saved = await writePrice(store, product.id, price);
      if (!saved) throw new KashierError('تعذّر حفظ سعر العرض.');
    } catch (error) {
      // السعر لم يتغيّر: نلغي العرض من الإعدادات حتى لا يبقى عرض بلا خصم.
      await updatePosConfig(store.phone, (config) => {
        const offers = { ...(config.offers || {}) };
        if (product.offer) offers[product.id] = { kind: product.offer.kind, value: product.offer.value, basePrice: base, endsOn: product.offer.endsOn };
        else delete offers[product.id];
        config.offers = offers;
      });
      throw error;
    }
    await invalidateCatalogCaches();
    await notify(store.phone, {
      kind: 'offer',
      text: offerText(product.nameAr, price, base, kind, value, endsOn),
      by: actor.key,
      productId: product.id,
    });
    return decorate(mapStoreProduct(saved), await requirePosStore(store.phone));
  });
}

/** إنهاء العرض يدوياً: يرجع السعر الأصلي. */
async function endOffer(merchantPhone, productId, actor = actorOf(null)) {
  const store = await requirePosStore(merchantPhone);
  return withStoreProductLock(store.phone, async () => {
    const fresh = await requirePosStore(store.phone);
    const offer = fresh.offers[String(productId)];
    if (!offer) throw new KashierError('لا يوجد عرض على هذا المنتج.', 404);
    const saved = await writePrice(fresh, productId, offer.basePrice);
    if (!saved) throw new KashierError('المنتج غير موجود في متجرك.', 404);
    await updatePosConfig(store.phone, (config) => {
      const offers = { ...(config.offers || {}) };
      delete offers[String(productId)];
      config.offers = offers;
    });
    await invalidateCatalogCaches();
    await notify(store.phone, {
      kind: 'offer',
      text: `انتهى عرض «${saved.name_ar || ''}» — السعر ${fmt(offer.basePrice)}`,
      by: actor.key,
      productId: String(productId),
    });
    return decorate(mapStoreProduct(saved), await requirePosStore(store.phone));
  });
}

const endingOffers = new Set();

/** العروض التي مضى تاريخ نهايتها: يرجع سعرها الأصلي. true = تغيّر شيء. */
async function endExpiredOffers(store) {
  const today = baghdadToday();
  const ended = Object.entries(store.offers || {}).filter(([, offer]) => posConfig.offerEnded(offer, today));
  if (!ended.length || endingOffers.has(store.phone)) return false;
  endingOffers.add(store.phone);
  try {
    for (const [id, offer] of ended) {
      const saved = await writePrice(store, id, offer.basePrice);
      await updatePosConfig(store.phone, (config) => {
        const offers = { ...(config.offers || {}) };
        if (offers[id] && offers[id].endsOn === offer.endsOn) delete offers[id];
        config.offers = offers;
        if (saved) {
          posConfig.pushNotice(config, {
            kind: 'offer',
            text: `انتهى عرض «${saved.name_ar || ''}» — السعر ${fmt(offer.basePrice)}`,
            productId: id,
          });
        }
      });
    }
    await invalidateCatalogCaches();
    return true;
  } catch (error) {
    console.error('kashier end offers error:', error?.message || error);
    return false;
  } finally {
    endingOffers.delete(store.phone);
  }
}

// ── الإشعارات ─────────────────────────────────────────────────────────────

async function listNotices(merchantPhone, staff) {
  const store = await requirePosStore(merchantPhone);
  const actor = actorOf(staff);
  return { ...posConfig.noticesFor(store.config, actor.role, actor.key), expiryWarnDays: store.expiry.warnDays };
}

async function markNoticesSeen(merchantPhone, staff) {
  const store = await requirePosStore(merchantPhone);
  const actor = actorOf(staff);
  const seenAt = await updatePosConfig(store.phone, (config) => posConfig.markNoticesSeen(config, actor.key));
  return { seenAt };
}

module.exports = {
  getStorefront,
  saveSections,
  addSection,
  saveDelivery,
  actorOf,
  updatePosConfig,
  decorate,
  setExpiryBatches,
  setOffer,
  endOffer,
  endExpiredOffers,
  listNotices,
  markNoticesSeen,
  saveStockAlerts,
  readStockAlerts,
  DEFAULT_LOW_STOCK_AT,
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
  listStoreProducts,
  mapStoreProduct,
  createProduct,
  receiveStock,
  generateStoreBarcode,
  ean13CheckDigit,
  SUB_CATEGORIES,
};
