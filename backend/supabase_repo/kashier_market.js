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
  // حتى 1,000,000 (منتجات الوزن بالغرام).
  if (!Number.isFinite(n) || n < 0 || n > 1_000_000) throw new KashierError('حد التنبيه رقم من 0 إلى 1000000.');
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
      if (Number.isFinite(n) && n >= 0 && n <= 1_000_000) byProduct[id] = n;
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
        pricing: posConfig.readPricing(config),
        scale: posConfig.readScale(config),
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
/** المقارنة بالأرقام فقط: التوكن يحمل 964… والجدول قد يحفظ ‎+964… */
function samePhone(a, b) {
  const { normalizePhoneToE164Digits } = require('../lib/phone_e164');
  const left = normalizePhoneToE164Digits(a);
  return Boolean(left) && left === normalizePhoneToE164Digits(b);
}

async function assertStaffTokenValid({ staffId, iat, merchantPhone }) {
  const state = await loadStaffAuth(String(staffId || ''));
  if (
    !state ||
    !state.active ||
    !samePhone(state.merchantPhone, merchantPhone) ||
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
    text: `${staff.displayName || 'موظف'} فتح النظام — نقد الصندوق ${fmt(cash)}`,
    roles: ['manager'],
    by: actorOf(staff).key,
  });
  return data;
}

async function sumSales(merchantPhone, staffId, sinceIso, untilIso) {
  let query = assertSupabaseAdmin()
    .from('kashier_pos_sales')
    .select('*')
    .eq('merchant_phone', merchantPhone)
    .eq('staff_id', staffId)
    .gte('created_at', sinceIso);
  if (untilIso) query = query.lt('created_at', untilIso);
  const { data, error } = await query;
  if (error) throw error;
  let total = 0;
  let cash = 0;
  let partners = 0;
  for (const row of data || []) {
    total += Number(row.total || 0);
    partners += Number(row.partners_total || 0);
    if (String(row.payment_method || 'cash') === 'cash') cash += Number(row.total || 0);
  }
  const refunds = await sumReturns(merchantPhone, staffId, sinceIso, untilIso);
  return { total, cash, count: (data || []).length, partners, refunds };
}

/** مبالغ الاسترجاع المُعادة من صندوق الموظف (0 إن لم يُنشأ الجدول بعد). */
async function sumReturns(merchantPhone, staffId, sinceIso, untilIso) {
  let query = assertSupabaseAdmin()
    .from('kashier_returns')
    .select('*')
    .eq('merchant_phone', merchantPhone)
    .eq('staff_id', staffId)
    .gte('created_at', sinceIso);
  if (untilIso) query = query.lt('created_at', untilIso);
  const { data, error } = await query;
  if (error) {
    if (/kashier_returns/.test(String(error.message || ''))) return 0;
    throw error;
  }
  return (data || []).filter(row => !row.cancelled_at).reduce((sum, row) => sum + Number(row.amount || 0), 0);
}

async function closeStaffShift(merchantPhone, staff, closingCash, notes) {
  const store = await requirePosStore(merchantPhone);
  const open = await getOpenStaffShift(store.phone, staff.staffId);
  if (!open) throw new KashierError('النظام مغلق.');
  const counted = Number(closingCash);
  if (!Number.isFinite(counted) || counted < 0) throw new KashierError('اكتب النقد الموجود في الصندوق الآن.');
  const sales = await sumSales(store.phone, staff.staffId, open.opened_at);
  const { data, error } = await assertSupabaseAdmin()
    .from('kashier_shifts')
    .update({
      closed_at: new Date().toISOString(),
      closing_cash: counted,
      expected_cash: Number(open.opening_cash || 0) + sales.cash - sales.refunds,
      sales_total: sales.total,
      orders_count: sales.count,
      // تفاصيل الصندوق لفاتورة الإغلاق واستلام المدير.
      cash_sales: sales.cash,
      card_sales: sales.total - sales.cash,
      refunds_total: sales.refunds,
      partners_total: sales.partners,
      notes: String(notes || '').trim().slice(0, 300) || null,
    })
    .eq('id', open.id)
    .is('closed_at', null)
    .select()
    .maybeSingle();
  if (error) throw error;
  if (!data) throw new KashierError('أُغلق النظام مسبقاً.', 409);
  const diff = counted - Number(data.expected_cash || 0);
  const cashNote = diff === 0 ? 'الصندوق مطابق' : diff > 0 ? `زيادة ${fmt(diff)}` : `نقص ${fmt(-diff)}`;
  await notify(store.phone, {
    kind: diff === 0 ? 'shift' : 'warn',
    text: `${staff.displayName || 'موظف'} أغلق النظام — المبيعات ${fmt(sales.total)} · ${cashNote}`,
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
    // منها لمنتجات المساهمين، والمبالغ المُعادة للزبائن (استرجاع).
    partnersTotal: sales.partners,
    refundsTotal: sales.refunds,
    expectedCash: Number(open.opening_cash || 0) + sales.cash - sales.refunds,
  };
}

// ── البيع في المحل ────────────────────────────────────────────────────────

const PAYMENT_METHODS = new Set(['cash', 'card']);

/**
 * السعر والإجمالي يُحسبان من منتجات المتجر نفسه — لا يُوثق بسعر يرسله البرنامج.
 * عندما يصل المجموع بسعر المفرد إلى `wholesaleAt` تُحسب الأصناف التي لها سعر جملة بسعر الجملة.
 * @param {Array<{id:string,price:number,wholesalePrice?:number,stockQuantity:number|null,nameAr:string}>} products منتجات المتجر
 */
function priceSale(items, products, wholesaleAt = 0, roundingStep = undefined) {
  const byId = new Map(products.map((p) => [String(p.id), p]));
  const lines = [];
  for (const raw of Array.isArray(items) ? items : []) {
    const id = String(raw?.productId || raw?.id || '').trim();
    const qty = Number.parseInt(String(raw?.quantity ?? raw?.qty ?? 1), 10);
    const product = byId.get(id);
    if (!product) throw new KashierError('منتج غير موجود في المتجر. حدّث القائمة.');
    // بالوزن: الكمية بالغرام (حتى 999 كغم).
    const weighed = Boolean(product.scaleCode) && !product.partnerId;
    if (!(qty >= 1 && qty <= (weighed || product.quantityWholesale ? 999_999 : 999))) throw new KashierError('كمية غير صحيحة.');
    const line = { productId: id, name: product.nameAr || 'صنف', qty, unitPrice: Number(product.price || 0) };
    if (weighed) line.weighed = true;
    // لقطة تكلفة وقت البيع، محفوظة مع السطر ولا تتغير بتغير سعر الشراء لاحقاً.
    if (!product.partnerId && product.costPrice != null && Number(product.costPrice) >= 0) {
      const oldQty = product.nextPrice ? Math.min(qty, Math.max(0, Number(product.nextPrice.oldQtyLeft || 0))) : qty;
      const nextCost = Number(product.nextPrice?.cost ?? product.costPrice);
      line.costTotal = Math.ceil((Number(product.costPrice) * oldQty + nextCost * (qty - oldQty)) / (weighed ? 1000 : 1));
    }
    if (product.partnerId) {
      // منتج مساهم: سعره كما هو (بلا جملة ولا عروض)، ونسبة الماركت وقت البيع.
      line.partnerId = String(product.partnerId);
      line.commissionPct = Number(product.commissionPct || 0);
    } else if (Number(product.basePrice) > line.unitPrice) {
      // منتج عليه عرض: نحفظ السعر قبل الخصم ليظهر في الفاتورة.
      line.listPrice = Number(product.basePrice);
    }
    lines.push(line);
  }
  if (!lines.length) throw new KashierError('السلة فارغة.');
  if (lines.length > 200) throw new KashierError('أصناف كثيرة في بيع واحد.');
  // حد الجملة يُحسب من منتجات الماركت فقط.
  const retailTotal = lines.reduce((sum, l) => sum + (l.partnerId ? 0 : posConfig.lineAmount(l)), 0);
  const wholesale = posConfig.wholesaleApplies(retailTotal, wholesaleAt);
  if (wholesale) {
    for (const line of lines) {
      // The scale sticker contains the retail price per kilo; preserve it when wholesale applies to the basket.
      if (line.partnerId || line.weighed || byId.get(line.productId)?.quantityWholesale) continue;
      const wholesalePrice = Number(byId.get(line.productId)?.wholesalePrice);
      if (wholesalePrice > 0 && wholesalePrice < line.unitPrice) {
        line.listPrice = Math.max(Number(line.listPrice || 0), line.unitPrice);
        line.unitPrice = wholesalePrice;
        line.wholesale = true;
      }
    }
  }
  for (const line of lines) {
    const product = byId.get(line.productId);
    const rule = posConfig.readQuantityWholesale(product.quantityWholesale);
    if (rule && !line.partnerId && !line.weighed) {
      line.quantityPricing = { ...rule, applied: line.qty >= rule.minQuantity };
      const price = posConfig.quantityUnitPrice(product, line.qty);
      if (price < line.unitPrice) { line.listPrice = Math.max(Number(line.listPrice || 0), line.unitPrice); line.wholesale = true; }
      line.unitPrice = price;
      line.amount = posConfig.lineAmount(line);
    } else if (line.weighed) line.amount = posConfig.lineAmount(line);
  }
  const total = posConfig.saleLinesTotal(lines, roundingStep);
  const partnersTotal = lines.reduce((sum, l) => sum + (l.partnerId ? posConfig.lineAmount(l) : 0), 0);
  return { lines, total, wholesale, storeTotal: total - partnersTotal, partnersTotal };
}

/** وقت البيع من البرنامج (يُرسل بالخلفية بعد الطباعة) إن كان معقولاً، وإلا الآن. */
function saleCreatedAt(raw, now = Date.now()) {
  const ms = raw ? new Date(String(raw)).getTime() : NaN;
  if (Number.isFinite(ms) && ms <= now + 2 * 60_000 && ms >= now - 3 * 24 * 60 * 60_000) {
    return new Date(ms).toISOString();
  }
  return new Date(now).toISOString();
}

async function recordSale(merchantPhone, staff, body, products) {
  const store = await requirePosStore(merchantPhone);
  if (staff && !(await getOpenStaffShift(store.phone, staff.staffId))) {
    throw new KashierError('افتح النظام أولاً.');
  }
  const paymentMethod = String(body.paymentMethod || 'cash');
  if (!PAYMENT_METHODS.has(paymentMethod)) throw new KashierError('طريقة دفع غير معروفة.');
  const { lines, total, storeTotal, partnersTotal } = priceSale(body.items, products, store.pricing?.wholesaleAt ?? 0, body.roundingStep);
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
    ...(partnersTotal > 0 ? { store_total: storeTotal, partners_total: partnersTotal } : {}),
    created_at: saleCreatedAt(body.createdAt),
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
    // قسم الماركت (بدون منتجات المساهمين) وقسم المساهمين.
    storeTotal: row.store_total === null || row.store_total === undefined ? Number(row.total || 0) : Number(row.store_total),
    partnersTotal: Number(row.partners_total || 0),
    paymentMethod: String(row.payment_method || 'cash'),
    staffId: row.staff_id || null,
    cashierName: String(row.cashier_name || ''),
    items: Array.isArray(row.items) ? row.items : [],
    createdAt: String(row.created_at || ''),
    stockCommitted: row.stock_committed===true,
    revision: Number(row.sale_revision||0),
    manualDiscount: row.manual_discount || null,
  };
}

async function listSales(merchantPhone, { staffId, from, to, all = false } = {}) {
  const range = dayRange(from, to);
  const pageSize = 500;
  const rows = [];
  let lastId = null;
  for (;;) {
    let query = assertSupabaseAdmin()
      .from('kashier_pos_sales')
      .select('*')
      .eq('merchant_phone', merchantPhone)
      .gte('created_at', range.startIso)
      .lt('created_at', range.endIso)
      .order(all ? 'id' : 'created_at', { ascending: all })
      .limit(pageSize);
    if (staffId === 'manager') query = query.is('staff_id', null);
    else if (staffId) query = query.eq('staff_id', staffId);
    if (lastId) query = query.gt('id', lastId);
    const { data, error } = await query;
    if (error) throw error;
    rows.push(...(data || []));
    if (!all || !data || data.length < pageSize) break;
    lastId = data[data.length - 1].id;
  }
  if (all) rows.sort((a, b) => String(b.created_at).localeCompare(String(a.created_at)) || String(b.id).localeCompare(String(a.id)));
  return rows.map(mapSale);
}

async function getSale(merchantPhone, id) {
  const store = await requirePosStore(merchantPhone);
  const { data, error } = await assertSupabaseAdmin().from('kashier_pos_sales')
    .select('*').eq('merchant_phone', store.phone).eq('id', id).maybeSingle();
  if (error) throw error;
  if (!data) throw new KashierError('فاتورة البيع غير موجودة.', 404);
  return mapSale(data);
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
  const [sales, returns, ordersRes, shiftsRes, staffList] = await Promise.all([
    listSales(store.phone, { staffId, from: range.from, to: range.to }),
    listReturns(store.phone, { staffId, from: range.from, to: range.to }),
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
        partnersTotal: 0,
        returnsTotal: 0,
        returnsCount: 0,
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
    // مبيعات الماركت فقط؛ منتجات المساهمين في حسابهم.
    p.posTotal += sale.storeTotal;
    p.partnersTotal += sale.partnersTotal;
    if (sale.items.some(item => !item.partnerId) || (!sale.items.length && sale.storeTotal > 0)) p.posCount += 1;
  }
  for (const r of returns) {
    const p = person(r.staffId, r.cashierName);
    p.returnsTotal += r.amount;
    p.returnsCount += 1;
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
      partnersTotal: sum('partnersTotal'),
      returnsTotal: sum('returnsTotal'),
      returnsCount: sum('returnsCount'),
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
    returns: returns.slice(0, 200),
  };
}

// ── استرجاع منتجات الماركت ────────────────────────────────────────────────

function mapReturn(row) {
  return {
    id: String(row.id),
    productId: String(row.product_id || ''),
    productName: String(row.product_name || ''),
    barcode: String(row.barcode || ''),
    qty: Number(row.qty || 0),
    unitPrice: Number(row.unit_price || 0),
    amount: Number(row.amount || 0),
    staffId: row.staff_id || null,
    cashierName: String(row.cashier_name || ''),
    note: String(row.note || ''),
    createdAt: String(row.created_at || ''),
    cancelledAt: row.cancelled_at || null,
    cancelledBy: row.cancelled_by || null,
    cancellationReason: row.cancellation_reason || null,
    cancellationStockBefore: row.cancellation_stock_before ?? null,
    cancellationStockAfter: row.cancellation_stock_after ?? null,
  };
}

async function listReturns(merchantPhone, { staffId, from, to, includeCancelled = false } = {}) {
  const range = dayRange(from, to);
  let query = assertSupabaseAdmin()
    .from('kashier_returns')
    .select('*')
    .eq('merchant_phone', merchantPhone)
    .gte('created_at', range.startIso)
    .lt('created_at', range.endIso)
    .order('created_at', { ascending: false })
    .limit(500);
  if (staffId === 'manager') query = query.is('staff_id', null);
  else if (staffId) query = query.eq('staff_id', staffId);
  const { data, error } = await query;
  if (error) {
    if (/kashier_returns/.test(String(error.message || ''))) return [];
    throw error;
  }
  return (data || []).filter(row => includeCancelled || !row.cancelled_at).map(mapReturn);
}

/**
 * زبون أرجع منتجاً من الماركت: تعود الكمية للمخزون (المنتج النافد يصبح متوفراً)
 * ويُسجَّل المبلغ المُعاد له من الصندوق.
 * @param {{productId:string, quantity:number, amount?:number, note?:string}} input
 */
async function recordReturn(merchantPhone, staff, input = {}) {
  const store = await requirePosStore(merchantPhone);
  if (staff && !(await getOpenStaffShift(store.phone, staff.staffId))) {
    throw new KashierError('افتح النظام أولاً.');
  }
  const qty = cleanQuantity(input.quantity, { min: 1 });
  const product = await findStoreProduct(store, input.productId);
  // بالوزن: الكمية بالغرام.
  const weighed = Boolean(product.scaleCode);
  if (qty > (weighed ? 999_999 : 999)) throw new KashierError('كمية غير صحيحة.');
  const unitPrice = Number(product.price || 0);
  // المبلغ المُعاد: سعر المنتج × الكمية، ويمكن كتابة مبلغ أقل (بيع بخصم أو بسعر الجملة).
  const fullAmount = posConfig.lineAmount({ qty, unitPrice, weighed });
  const maxAmount = posConfig.lineAmount({ qty, unitPrice: Math.max(unitPrice, Number(product.basePrice || 0)), weighed });
  let amount = fullAmount;
  if (input.amount !== undefined && input.amount !== null && input.amount !== '') {
    amount = Number.parseInt(String(input.amount), 10);
    if (!(Number.isInteger(amount) && amount >= 0 && amount <= maxAmount)) {
      throw new KashierError(`المبلغ المُعاد من 0 إلى ${fmt(maxAmount)}.`);
    }
  }
  const note = String(input.note || '').trim().slice(0, 200) || null;
  const db = assertSupabaseAdmin();
  let saved = null;
  for (let attempt = 0; attempt < 5 && !saved; attempt += 1) {
    const { data: row, error } = await db
      .from('merchant_products')
      .select('id, stock_quantity, is_available')
      .eq('id', product.id)
      .in('phone', phonesOf(store))
      .maybeSingle();
    if (error) throw error;
    if (!row) throw new KashierError('المنتج غير موجود في متجرك.', 404);
    const current = row.stock_quantity === null || row.stock_quantity === undefined ? null : Number(row.stock_quantity);
    // منتج بلا عدّ للكمية: لا شيء يُضاف.
    if (current === null) {
      saved = { stock: null };
      break;
    }
    const next = Math.max(0, current) + qty;
    const patch = { stock_quantity: next, updated_at: new Date().toISOString() };
    if (current <= 0) patch.is_available = true; // كان نافداً فأوقفه البيع
    const { data: updated, error: saveError } = await db
      .from('merchant_products')
      .update(patch)
      .eq('id', row.id)
      .eq('stock_quantity', current)
      .select('id, stock_quantity')
      .maybeSingle();
    if (saveError) throw saveError;
    if (updated) saved = { stock: next };
  }
  if (!saved) throw new KashierError('المنتج يتغيّر الآن. حاول مجدداً.', 409);
  const { data, error } = await db
    .from('kashier_returns')
    .insert({
      merchant_phone: store.phone,
      product_id: product.id,
      product_name: product.nameAr,
      barcode: product.barcode || null,
      qty,
      unit_price: unitPrice,
      amount,
      staff_id: staff ? staff.staffId : null,
      cashier_name: staff ? staff.displayName || '' : 'المدير',
      note,
    })
    .select()
    .maybeSingle();
  if (error) throw error;
  if (product.costPrice != null && Number(product.costPrice) >= 0 && data?.id) {
    // لا يفشل الاسترجاع المالي بعد تسجيله؛ إن تعذر توثيق التكلفة تُعلّم في التقرير للتدقيق.
    await updatePosConfig(store.phone, (config) => {
      const accounting = config.accounting ||= {};
      (accounting.returnCosts ||= {})[data.id] = { value: Math.round(Number(product.costPrice) * qty / (weighed ? 1000 : 1)), recordedAt: new Date().toISOString() };
    }).catch((err) => console.error('return cost snapshot:', err?.message || err));
  }
  await invalidateCatalogCaches();
  if (staff) {
    await notify(store.phone, {
      kind: 'stock',
      text: `${staff.displayName || 'موظف'} استرجع ${qty} × «${product.nameAr}» — أُعيد للزبون ${fmt(amount)}`,
      roles: ['manager'],
      by: actorOf(staff).key,
      productId: product.id,
    });
  }
  return { return: mapReturn(data), stockQuantity: saved.stock };
}

// ── منتجات المتجر: إدخال بالباركود واستلام البضاعة وتعديل السعر ──────────────

const PRODUCT_COLUMNS =
  'id, phone, name_ar, price, stock_quantity, barcode, category, sub_category, section_id, image, image_url, is_available, is_approved, approval_status, created_at, updated_at';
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
async function listStoreProducts(merchantPhone, { maintenance = true } = {}) {
  let store = await requirePosStore(merchantPhone);
  if (maintenance && await endExpiredOffers(store)) store = await requirePosStore(store.phone);
  if (maintenance && await switchDuePrices(store)) store = await requirePosStore(store.phone);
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
  return rows.filter(row=>!store.config?.mergedProducts?.[String(row.id)]).map((row) => decorate(mapStoreProduct(row), store));
}

const phonesOf = (store) => {
  const variants = getPhoneVariants(store.phone);
  return variants.length ? variants : [store.phone];
};

/** صفوف منتجات محددة من المتجر — بدل تحميل القائمة كلها. */
async function fetchStoreRows(store, ids) {
  const unique = [...new Set((ids || []).map((id) => String(id || '').trim()).filter(Boolean))].slice(0, 500);
  if (!unique.length) return [];
  const { data, error } = await assertSupabaseAdmin()
    .from('merchant_products')
    .select(PRODUCT_COLUMNS)
    .in('id', unique)
    .in('phone', phonesOf(store));
  if (error) throw error;
  return data || [];
}

/** منتجات محددة (أصناف بيع مثلاً) بنفس شكل listStoreProducts. */
async function listStoreProductsByIds(merchantPhone, ids, { maintenance = true } = {}) {
  let store = await requirePosStore(merchantPhone);
  if (maintenance && await endExpiredOffers(store)) store = await requirePosStore(store.phone);
  return (await fetchStoreRows(store, ids)).filter(row=>!store.config?.mergedProducts?.[String(row.id)]).map((row) => decorate(mapStoreProduct(row), store));
}

async function findStoreProduct(store, productId) {
  if (store.config?.mergedProducts?.[String(productId)]) throw new KashierError('هذا الصنف المؤقت مدمج مع منتج آخر.',409);
  const [row] = await fetchStoreRows(store, [productId]);
  if (!row) throw new KashierError('المنتج غير موجود في متجرك.', 404);
  return decorate(mapStoreProduct(row), store);
}

/** منتج آخر في المتجر بنفس الباركود (استعلام مباشر). */
async function productWithBarcode(store, barcode, exceptId) {
  const { data, error } = await assertSupabaseAdmin()
    .from('merchant_products')
    .select('id, name_ar')
    .eq('barcode', barcode)
    .in('phone', phonesOf(store))
    .limit(5);
  if (error) throw error;
  const own = (data || []).find((row) => String(row.id) !== String(exceptId || ''));
  if (own) return own;
  // الباركود لا يتكرر بين منتجات الماركت ومنتجات المساهمين.
  const partner = await assertSupabaseAdmin()
    .from('kashier_partner_products')
    .select('id, name_ar')
    .eq('merchant_phone', store.phone)
    .eq('barcode', barcode)
    .limit(5);
  if (partner.error) {
    if (/kashier_partner_products/.test(String(partner.error.message || ''))) return null; // الجدول لم يُنشأ بعد
    throw partner.error;
  }
  return (partner.data || []).find((row) => String(row.id) !== String(exceptId || '')) || null;
}

async function assertBarcodeFreeInStore(store, barcode, exceptId) {
  const other = await productWithBarcode(store, barcode, exceptId);
  if (other) throw new KashierError(`هذا الباركود مسجّل لمنتج آخر: ${other.name_ar || ''}`, 409);
}

async function generateFreeBarcode(store) {
  for (let i = 0; i < 20; i += 1) {
    const code = generateStoreBarcode(new Set());
    if (!(await productWithBarcode(store, code))) return code;
  }
  throw new KashierError('تعذّر توليد باركود. حاول مجدداً.', 500);
}

/** يحدّث وقت تعديل المنتج حتى تلتقطه مزامنة الأجهزة (تغيير صلاحية/عرض/تسعير محفوظ في الإعدادات). */
async function touchProduct(store, productId) {
  try {
    await assertSupabaseAdmin()
      .from('merchant_products')
      .update({ updated_at: new Date().toISOString() })
      .eq('id', String(productId))
      .in('phone', phonesOf(store));
  } catch (error) {
    console.error('kashier touch product error:', error?.message || error);
  }
}

const SYNC_OVERLAP_MS = 10_000;
// أقل من حد صفوف Supabase (1000) حتى يُكشف التجاوز ويُحمّل كل شيء.
const SYNC_MAX_CHANGES = 500;

/** يتغيّر عندما يجب على الأجهزة إعادة تحميل كل المنتجات (يوم جديد أو تغيّر الحدود العامة). */
function syncStamp(store, today = baghdadToday()) {
  return `${today}|${store.stockAlerts?.defaultAt ?? ''}|${store.expiry?.warnDays ?? ''}|${store.config?.productDeletionRevision ?? ''}|${Object.keys(store.config?.mergedProducts || {}).length}`;
}

/**
 * مزامنة منتجات الكاشير: بدون `since` كل المنتجات، ومعه ما تغيّر بعده فقط.
 * `count` لكشف المحذوف: إن اختلف عن عدد منتجات الجهاز يعيد التحميل كاملاً.
 */
async function syncStoreProducts(merchantPhone, since) {
  let store = await requirePosStore(merchantPhone);
  if (await endExpiredOffers(store)) store = await requirePosStore(store.phone);
  if (await switchDuePrices(store)) store = await requirePosStore(store.phone);
  const cursor = new Date(Date.now() - SYNC_OVERLAP_MS).toISOString();
  const stamp = syncStamp(store);
  const sinceIso = typeof since === 'string' && !Number.isNaN(Date.parse(since)) ? new Date(since).toISOString() : '';
  // منتجات المساهمين تُباع من الكاشير مع منتجات الماركت (ولا تظهر في التطبيق).
  const partners = require('./kashier_partners');
  const fullList = async () => {
    const [own, partnerItems] = await Promise.all([listStoreProducts(store.phone), partners.posProducts(store)]);
    return [...own, ...partnerItems];
  };
  if (!sinceIso) {
    const items = await fullList();
    return { full: true, items, count: items.length, cursor, stamp };
  }
  const db = assertSupabaseAdmin();
  const [changed, counted, partnerChanged, partnerCount] = await Promise.all([
    db
      .from('merchant_products')
      .select(PRODUCT_COLUMNS)
      .in('phone', phonesOf(store))
      .gt('updated_at', sinceIso)
      .order('updated_at', { ascending: true })
      .limit(SYNC_MAX_CHANGES),
    db.from('merchant_products').select('id', { count: 'exact', head: true }).in('phone', phonesOf(store)),
    partners.posProducts(store, sinceIso),
    partners.posProductCount(store),
  ]);
  if (changed.error) throw changed.error;
  if (counted.error) throw counted.error;
  const rows = changed.data || [];
  if (rows.length + partnerChanged.length >= SYNC_MAX_CHANGES) {
    const items = await fullList();
    return { full: true, items, count: items.length, cursor, stamp };
  }
  return {
    full: false,
    items: [...rows.filter(row=>!store.config?.mergedProducts?.[String(row.id)]).map((row) => decorate(mapStoreProduct(row), store)), ...partnerChanged],
    count: Math.max(0,Number(counted.count || 0)-Object.keys(store.config?.mergedProducts||{}).length) + partnerCount,
    cursor,
    stamp,
  };
}

/**
 * يضيف للمنتج: حد «قارب على النفاد»، وحالة الصلاحية، والعرض الحالي (السعر قبل الخصم).
 * @param {{stockAlerts?:object, expiry?:object, offers?:object}} store
 */
function decorate(product, store, today = baghdadToday()) {
  const {
    expiry: _expiry,
    offer: _offer,
    basePrice: _base,
    costPrice: _cost,
    retailPct: _retailPct,
    wholesalePct: _wholesalePct,
    wholesalePrice: _wholesale,
    scaleCode: _scaleCode,
    quantityWholesale: _quantityWholesale,
    ...plain
  } = product;
  const a = store?.stockAlerts || { defaultAt: DEFAULT_LOW_STOCK_AT, byProduct: {} };
  const own = a.byProduct[plain.id];
  const out = { ...plain, lowStockAt: own ?? a.defaultAt, lowStockOwn: own !== undefined };
  // بالوزن: المخزون بالغرام والسعر للكيلو.
  const scaleCode = store?.scale?.byProduct?.[plain.id];
  if (scaleCode) out.scaleCode = scaleCode;
  const quantityWholesale = posConfig.readQuantityWholesale(store?.config?.quantityWholesale?.[plain.id]);
  if (quantityWholesale && !scaleCode) out.quantityWholesale = quantityWholesale;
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
  const pricing = store?.pricing?.byProduct?.[product.id];
  if (pricing) {
    out.costPrice = pricing.cost;
    if (pricing.retailPct !== null) out.retailPct = pricing.retailPct;
    if (pricing.wholesalePct !== null) out.wholesalePct = pricing.wholesalePct;
    if (pricing.wholesale) out.wholesalePrice = pricing.wholesale;
    if (pricing.next) {
      out.nextPrice = {
        retail: pricing.next.retail,
        wholesale: pricing.next.wholesale,
        cost: pricing.next.cost,
        // القطع القديمة الباقية بالسعر الحالي قبل التحوّل للسعر الجديد.
        oldQtyLeft: Math.max(0, Number(product.stockQuantity || 0) - pricing.next.switchAtQty),
        supplierName: pricing.next.supplierName,
      };
    }
  }
  return out;
}

// ── سعر الدفعة الجديدة بعد نفاد القديمة (قوائم الشراء) ─────────────────────

/** يؤجّل سعر الدفعة الجديدة حتى تنفد القطع القديمة. يرجع false إن لم يكن للمنتج تسعير. */
async function setPendingPrice(merchantPhone, productId, next) {
  const store = await requirePosStore(merchantPhone);
  const saved = await updatePosConfig(store.phone, (config) => {
    const pricing = posConfig.readPricing(config);
    const entry = pricing.byProduct[String(productId)];
    if (!entry) return false;
    const clean = posConfig.readNextPrice(next);
    if (!clean) return false;
    entry.next = clean;
    config.pricing = pricing;
    return true;
  });
  if (saved) await touchProduct(store, productId);
  return saved;
}

/** حذف صنف بسعر مؤجَّل: تنقص قطع الدفعة الجديدة، ويُلغى السعر المؤجَّل إن لم يبقَ منها شيء. */
async function reducePendingPrice(merchantPhone, productId, rawQty) {
  const store = await requirePosStore(merchantPhone);
  const qty = Math.max(0, Number(rawQty) || 0);
  const changed = await updatePosConfig(store.phone, (config) => {
    const pricing = posConfig.readPricing(config);
    const entry = pricing.byProduct[String(productId)];
    if (!entry?.next) return false;
    const left = entry.next.switchAtQty - qty;
    if (left > 0) entry.next = { ...entry.next, switchAtQty: left };
    else delete entry.next;
    config.pricing = pricing;
    return true;
  });
  if (changed) await touchProduct(store, productId);
  return changed;
}

const switchingPrices = new Set();

/** المنتجات التي نفدت كميتها القديمة: يُطبَّق سعر الدفعة الجديدة عليها الآن. */
async function switchDuePrices(store) {
  const pending = Object.entries(store.pricing?.byProduct || {}).filter(([, p]) => p.next);
  if (!pending.length || switchingPrices.has(store.phone)) return false;
  switchingPrices.add(store.phone);
  let switched = false;
  try {
    const rows = await fetchStoreRows(store, pending.map(([id]) => id));
    const stockById = new Map(rows.map((r) => [String(r.id), r.stock_quantity]));
    for (const [id, entry] of pending) {
      const stock = stockById.get(id);
      if (stock === undefined || stock === null || Number(stock) > entry.next.switchAtQty) continue;
      const next = entry.next;
      const product = await updateProduct(
        store.phone,
        id,
        { costPrice: next.cost, retailPct: next.retailPct, wholesalePct: next.wholesalePct },
        { key: 'system', name: 'النظام', role: 'manager' },
      );
      switched = true;
      await notify(store.phone, {
        kind: 'price',
        text: `نفدت الكمية القديمة من «${product.nameAr}» — السعر الجديد ${fmt(product.basePrice ?? product.price)}`,
        roles: ['manager', 'cashier', 'stock'],
        productId: id,
      });
    }
  } catch (error) {
    console.error('kashier switch prices error:', error?.message || error);
  } finally {
    switchingPrices.delete(store.phone);
  }
  return switched;
}

/** يرجع كمية أُدخلت بالخطأ (حذف صنف من قائمة شراء): من المخزون ومن دفعة صلاحيتها. */
async function removeReceivedStock(merchantPhone, productId, rawQty, expiresOn) {
  const store = await requirePosStore(merchantPhone);
  const qty = cleanQuantity(rawQty, { min: 1 });
  const db = assertSupabaseAdmin();
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const [row] = await fetchStoreRows(store, [productId]);
    if (!row) throw new KashierError('المنتج غير موجود في متجرك.', 404);
    const current = row.stock_quantity === null || row.stock_quantity === undefined ? null : Number(row.stock_quantity);
    if (current === null) break;
    const next = Math.max(0, current - qty);
    const patch = { stock_quantity: next, updated_at: new Date().toISOString() };
    if (next === 0) patch.is_available = false;
    const { data: saved, error } = await db
      .from('merchant_products')
      .update(patch)
      .eq('id', row.id)
      .eq('stock_quantity', current)
      .select('id')
      .maybeSingle();
    if (error) throw error;
    if (saved) break;
    if (attempt === 4) throw new KashierError('المنتج يتغيّر الآن. حاول مجدداً.', 409);
  }
  if (expiresOn) {
    await updatePosConfig(store.phone, (config) => {
      const expiry = posConfig.readExpiry(config);
      const left = posConfig.removeBatchQty(expiry.byProduct[String(productId)], String(expiresOn).slice(0, 10), qty);
      if (left.length) expiry.byProduct[String(productId)] = left;
      else delete expiry.byProduct[String(productId)];
      config.expiry = expiry;
    });
  }
  await invalidateCatalogCaches();
  await touchProduct(store, productId);
}

function mapDamage(row) {
  return {
    id: row.id,
    productId: row.product_id,
    productName: row.product_name,
    barcode: row.barcode || '',
    qty: Number(row.qty),
    weighed: row.weighed === true,
    stockBefore: Number(row.stock_before),
    stockAfter: Number(row.stock_after),
    costTotal: row.cost_total == null ? null : Number(row.cost_total),
    reason: row.reason,
    createdByName: row.created_by_name,
    createdAt: row.created_at,
  };
}

async function recordDamage(merchantPhone, productId, input = {}, actor = actorOf(null)) {
  if (actor.role !== 'manager') throw new KashierError('الإتلاف للمدير فقط.', 403);
  const id = String(input.id || '').trim();
  const qty = input.quantity;
  const reason = typeof input.reason === 'string' ? input.reason.trim() : '';
  if (!/^[A-Za-z0-9-]{8,64}$/.test(id)) throw new KashierError('معرّف عملية الإتلاف غير صحيح.');
  if (!Number.isInteger(qty) || qty < 1 || qty > 1_000_000) throw new KashierError('كمية الإتلاف غير صحيحة.');
  if (!reason || reason.length > 300) throw new KashierError('اذكر سبب الإتلاف (حتى 300 حرف).');
  const store = await requirePosStore(merchantPhone);
  const record = await withStoreProductLock(store.phone, async () => {
    const { data, error } = await assertSupabaseAdmin().rpc('kashier_record_product_damage', {
      p_store: store.phone,
      p_phones: phonesOf(store),
      p_id: id,
      p_product: String(productId),
      p_qty: qty,
      p_reason: reason,
      p_actor: actor.name,
    });
    if (error) {
      if (error.message === 'damage_product_missing') throw new KashierError('المنتج غير موجود في متجرك.', 404);
      if (error.message === 'damage_stock_untracked') throw new KashierError('حدّد مخزون المنتج أولاً.');
      if (error.message === 'damage_insufficient_stock') throw new KashierError('كمية الإتلاف أكبر من المخزون الحالي. حدّث المنتج وحاول مجدداً.', 409);
      if (error.message === 'damage_id_conflict') throw new KashierError('معرّف الإتلاف مستخدم لعملية أخرى.', 409);
      throw error;
    }
    return mapDamage(data);
  });
  await invalidateCatalogCaches();
  await switchDuePrices(await requirePosStore(store.phone));
  return record;
}

async function listDamage(merchantPhone, { from, to } = {}) {
  const store = await requirePosStore(merchantPhone);
  const range = dayRange(from, to);
  const records = [];
  const pageSize = 500;
  for (let offset = 0; ; offset += pageSize) {
    const { data, error } = await assertSupabaseAdmin()
      .from('kashier_product_damage')
      .select('*')
      .eq('merchant_phone', store.phone)
      .gte('created_at', range.startIso)
      .lt('created_at', range.endIso)
      .order('created_at', { ascending: false })
      .order('id', { ascending: false })
      .range(offset, offset + pageSize - 1);
    if (error) throw error;
    records.push(...(data || []).map(mapDamage));
    if (!data || data.length < pageSize) break;
  }
  return {
    records,
    totalCost: records.reduce((sum, record) => sum + (record.costTotal ?? 0), 0),
    unknownCostCount: records.filter((record) => record.costTotal === null).length,
  };
}

/** يحذف صف المنتج وما حُفظ له في إعدادات المتجر (الفحوص في kashier_purchases.deleteProduct). */
async function removeProduct(store, product, actor = actorOf(null)) {
  const { data, error } = await assertSupabaseAdmin()
    .from('merchant_products')
    .delete()
    .eq('id', product.id)
    .in('phone', phonesOf(store))
    .select('id');
  if (error) throw error;
  if (!data?.length) throw new KashierError('المنتج حُذف من قبل.', 409);
  await updatePosConfig(store.phone, (config) => {
    config.productDeletionRevision = Number(config.productDeletionRevision || 0) + 1;
    for (const key of ['stockAlerts', 'expiry', 'pricing', 'scale']) {
      if (config[key]?.byProduct) delete config[key].byProduct[product.id];
    }
    if (config.offers) delete config.offers[product.id];
  });
  await invalidateCatalogCaches();
  await notify(store.phone, {
    kind: 'stock',
    text: `حذف ${actor.name} المنتج «${product.nameAr}»`,
    roles: ['manager', 'stock'],
    by: actor.key,
  });
}

/** منتج واحد من المتجر (للاستعمال من وحدات أخرى). */
async function getStoreProduct(merchantPhone, productId) {
  const store = await requirePosStore(merchantPhone);
  return findStoreProduct(store, productId);
}

async function saveQuantityWholesale(phone, productId, input) {
  const store = await requirePosStore(phone);
  return withStoreProductLock(store.phone, async () => {
    const product = await findStoreProduct(store, productId);
    if (product.scaleCode || product.partnerId) throw new KashierError('تسعير السيت للأصناف التي تباع بالقطعة فقط.');
    const rule = input.rule === null ? null : posConfig.readQuantityWholesale(input.rule);
    if (input.rule !== null && !rule) throw new KashierError('أدخل حد الجملة وعدد القطع في السيت وسعر السيت.');
    if (rule && rule.packPrice / rule.packQuantity >= Number(product.price)) throw new KashierError('سعر جملة القطعة يجب أن يكون أقل من المفرد.');
    if (rule && product.costPrice != null && rule.packPrice / rule.packQuantity < Number(product.costPrice)) throw new KashierError('سعر السيت أقل من كلفة الشراء.');
    await updatePosConfig(store.phone, config => {
      config.quantityWholesale = { ...(config.quantityWholesale || {}) };
      if (rule) config.quantityWholesale[product.id] = rule;
      else delete config.quantityWholesale[product.id];
    });
    await touchProduct(store, product.id);
    await invalidateMergedCatalog(store.phone);
    return decorate(product, await requirePosStore(store.phone));
  });
}

/** يحفظ تسعير منتج (سعر الشراء والنسب وسعر الجملة)؛ null = يحذفه. */
async function savePricingEntry(phone, productId, entry) {
  return updatePosConfig(phone, (config) => {
    const pricing = posConfig.readPricing(config);
    if (entry) pricing.byProduct[String(productId)] = entry;
    else delete pricing.byProduct[String(productId)];
    config.pricing = pricing;
    return pricing;
  });
}

/** سعر شراء ونسب ربح مرسلة؟ (costPrice فارغ = بلا تسعير). */
function hasCostInput(input) {
  return input.costPrice !== undefined && input.costPrice !== null && String(input.costPrice).trim() !== '';
}

const samePricing = (a, b) =>
  (a || null) === (b || null) ||
  Boolean(
    a &&
      b &&
      a.cost === b.cost &&
      a.retailPct === b.retailPct &&
      a.wholesalePct === b.wholesalePct &&
      a.wholesale === b.wholesale &&
      !a.next === !b.next,
  );

/** حد التحوّل لسعر الجملة (مجموع السلة بسعر المفرد). */
async function getPricingSettings(merchantPhone) {
  const store = await requirePosStore(merchantPhone);
  return { wholesaleAt: store.pricing.wholesaleAt, saleRoundingStep: posConfig.PRICE_STEP };
}

async function savePricingSettings(merchantPhone, { wholesaleAt } = {}) {
  const store = await requirePosStore(merchantPhone);
  const value = posConfig.cleanWholesaleAt(wholesaleAt);
  return updatePosConfig(store.phone, (config) => {
    const pricing = posConfig.readPricing(config);
    pricing.wholesaleAt = value;
    config.pricing = pricing;
    return { wholesaleAt: value };
  });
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

async function invalidateMergedCatalog(phone) {
  storeCache.delete(phone);
  await invalidateCatalogCaches();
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

/** تاريخ انتهاء لدفعة جديدة: إجباري، ولا يكون قد مضى. */
function cleanNewExpiry(raw) {
  if (raw === undefined || raw === null || raw === '') throw new KashierError('اختر تاريخ انتهاء الصلاحية.');
  const on = posConfig.cleanExpiryDate(raw);
  if (on < baghdadToday()) throw new KashierError('تاريخ الانتهاء مضى.');
  return on;
}

/** قسما الماركت في التطبيق: الغذائية (لها صلاحية) والمنزلية (بلا صلاحية). */
const DEPARTMENTS = new Set(['food_items', 'home_goods']);

function cleanDepartment(raw, fallback = 'food_items') {
  const value = String(raw ?? '').trim();
  if (!value) return fallback;
  if (!DEPARTMENTS.has(value)) throw new KashierError('اختر القسم: غذائية أو منزلية.');
  return value;
}

/** الصلاحية للغذائية فقط (إجبارية)؛ المنزلية بلا صلاحية. */
function expiryFor(subCategory, raw, deferExpiry = false) {
  if (String(subCategory || '') === 'home_goods') return null;
  if (deferExpiry === true && (raw == null || raw === '')) return null;
  return cleanNewExpiry(raw);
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
// ── البيع بالوزن ───────────────────────────────────────────────────────────

function assertScaleCodeFree(store, code, exceptId) {
  const taken = Object.entries(store.scale?.byProduct || {}).find(([id, c]) => c === code && id !== String(exceptId || ''));
  if (taken) throw new KashierError(`رقم الميزان ${code} مستعمل لمنتج آخر.`);
}

/** يحفظ رقم ميزان منتج (null = يحذفه) ويرجع إعداد الميزان. */
async function writeScaleCode(phone, productId, code) {
  return updatePosConfig(phone, (config) => {
    const scale = posConfig.readScale(config);
    if (code) {
      const taken = Object.entries(scale.byProduct).find(([id, c]) => c === code && id !== String(productId));
      if (taken) throw new KashierError(`رقم الميزان ${code} مستعمل لمنتج آخر.`);
      scale.byProduct[String(productId)] = code;
    } else {
      delete scale.byProduct[String(productId)];
    }
    config.scale = scale;
    return scale;
  });
}

/**
 * يجعل المنتج بالوزن (رقم ميزان) أو بالقطعة (فارغ). تغيير النوع يغيّر وحدة المخزون
 * (غرام ↔ قطعة)، لذلك يُسمح به فقط والمخزون صفر.
 */
async function setScaleCode(merchantPhone, productId, raw, actor = actorOf(null)) {
  const store = await requirePosStore(merchantPhone);
  const product = await findStoreProduct(store, productId);
  const code = raw === null || raw === undefined || String(raw).trim() === '' ? null : posConfig.cleanScaleCode(raw);
  const wasWeighed = Boolean(product.scaleCode);
  if (wasWeighed !== Boolean(code) && Number(product.stockQuantity || 0) > 0) {
    throw new KashierError('صفّر مخزون المنتج أولاً ثم غيّر البيع بالوزن.');
  }
  if (code) assertScaleCodeFree(store, code, product.id);
  const scale = await writeScaleCode(store.phone, product.id, code);
  await touchProduct(store, product.id);
  if (actor.role !== 'manager' && (product.scaleCode || null) !== code) {
    await notify(store.phone, {
      kind: 'product',
      text: code
        ? `${actor.name} جعل «${product.nameAr}» بالوزن (رقم الميزان ${code})`
        : `${actor.name} جعل «${product.nameAr}» بالقطعة`,
      roles: ['manager'],
      by: actor.key,
      productId: product.id,
    });
  }
  return decorate(product, { ...(await requirePosStore(store.phone)), scale });
}

async function createProduct(merchantPhone, input = {}, saveProduct, actor = actorOf(null), { purchasePricing } = {}) {
  const store = await requirePosStore(merchantPhone);
  const nameAr = cleanProductName(input.nameAr);
  // سعر الشراء ونسبة الربح ← سعر البيع (مقرّباً لأقرب 250). بدونهما: سعر بيع مكتوب مباشرة.
  const built = purchasePricing ? { entry: purchasePricing, retail: cleanPrice(input.price) } : hasCostInput(input)
    ? posConfig.buildProductPricing({ cost: input.costPrice, retailPct: input.retailPct, wholesalePct: input.wholesalePct })
    : null;
  const price = built ? built.retail : cleanPrice(input.price);
  const quantity = cleanQuantity(input.quantity);
  const subCategory = cleanDepartment(input.subCategory);
  const wanted = cleanBarcode(input.barcode);
  const expiresOn = expiryFor(subCategory, input.expiresOn, input.deferExpiry);
  // حد نفاد الكمية الخاص بهذا المنتج (فارغ = الحد العام).
  const lowStockAt =
    input.lowStockAt === undefined || input.lowStockAt === null || input.lowStockAt === '' ? null : cleanAlertAt(input.lowStockAt);
  const sectionId = resolveNewProductSection(await readStoreSections(store.phone), input.sectionId, subCategory);
  // بالوزن: الكمية بالغرام، ورقم الميزان غير مكرر في المتجر.
  const scaleCode = input.scaleCode ? posConfig.cleanScaleCode(input.scaleCode) : null;
  if (scaleCode) assertScaleCodeFree(store, scaleCode);
  const created = await withStoreProductLock(store.phone, async () => {
    let barcode = wanted;
    if (barcode) await assertBarcodeFreeInStore(store, barcode);
    else if (input.deferBarcode === true) barcode = null;
    else barcode = await generateFreeBarcode(store);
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
  if (built && created.id) {
    current = { ...current, pricing: await savePricingEntry(store.phone, created.id, built.entry) };
  }
  if (scaleCode && created.id) {
    current = { ...current, scale: await writeScaleCode(store.phone, created.id, scaleCode) };
  }
  if (lowStockAt !== null && created.id) {
    const alerts = await saveStockAlerts(store.phone, { productId: created.id, productAt: lowStockAt });
    current = { ...current, stockAlerts: { defaultAt: alerts.defaultAt, byProduct: alerts.byProduct } };
  }
  if (created.id && (built || scaleCode || lowStockAt !== null || (expiresOn && quantity > 0))) await touchProduct(store, created.id);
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
async function receiveStock(merchantPhone, productId, rawQuantity, { expiresOn: rawExpiry, deferExpiry = false, actor = actorOf(null) } = {}) {
  const store = await requirePosStore(merchantPhone);
  const quantity = cleanQuantity(rawQuantity, { min: 1 });
  let expiresOn;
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
    if (expiresOn === undefined) expiresOn = expiryFor(row.sub_category, rawExpiry, deferExpiry);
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
      if (expiresOn) {
        latest = { ...store, expiry: await addExpiryBatch(store.phone, product.id, expiresOn, quantity) };
        await touchProduct(store, product.id);
      }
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

/** سجل فرق المخزون الذي لا يتبع فاتورة شراء أو بيع أو إتلاف. */
async function recordInventoryAdjustment(phone, product, delta, actor, reason) {
  if (!delta) return;
  const unitCost = Number(product.costPrice);
  const record = {
    id: crypto.randomUUID(), productId: product.id, name: product.nameAr, delta,
    value: product.costPrice != null && unitCost >= 0 ? Math.round(delta * unitCost / (product.scaleCode ? 1000 : 1)) : null,
    date: baghdadToday(), createdAt: new Date().toISOString(), actor: actor?.name || 'المدير', reason
  };
  await updatePosConfig(phone, (config) => {
    const accounting = config.accounting ||= {};
    (accounting.inventoryAdjustments ||= []).push(record);
  });
}

/** تعديل الاسم والسعر والكمية والباركود والتوفر لمنتج موجود. */
/** صورة المنتج من الكاشير أو الهاتف: تُرفع للتخزين ويعود المنتج للمراجعة قبل نشره في التطبيق. */
const PRODUCT_IMAGE_MAX_BYTES = 8 * 1024 * 1024;

async function setProductImage(merchantPhone, productId, imageBase64, actor = actorOf(null), deps = {}) {
  const store = await requirePosStore(merchantPhone);
  const media = deps.media || require('../services/media_service');
  const buffer = media.decodeBase64Image(imageBase64);
  if (!buffer || buffer.length < 100) throw new KashierError('اختر صورة صالحة.');
  if (buffer.length > PRODUCT_IMAGE_MAX_BYTES) throw new KashierError('الصورة كبيرة جداً (الحد 8 ميغابايت).');
  const product = await findStoreProduct(store, productId);
  let uploaded;
  try {
    uploaded = await media.uploadMediaWithVariants({
      phone: store.phone,
      buffer,
      ownerType: 'product',
      ownerId: store.phone,
      role: 'product',
    });
  } catch (error) {
    console.error('kashier product image upload error:', error?.message || error);
    throw new KashierError('تعذّر رفع الصورة. تأكد أنها صورة (JPG أو PNG) وحاول مجدداً.', 400);
  }
  const url = String(uploaded?.url || uploaded?.original || '').trim();
  if (!url) throw new KashierError('تعذّر رفع الصورة. حاول مجدداً.', 500);
  const { data, error } = await assertSupabaseAdmin()
    .from('merchant_products')
    .update({
      image_url: url,
      image: url,
      is_approved: false,
      approval_status: 'pending',
      updated_at: new Date().toISOString(),
    })
    .eq('id', product.id)
    .in('phone', phonesOf(store))
    .select(PRODUCT_COLUMNS)
    .maybeSingle();
  if (error) throw error;
  if (!data) throw new KashierError('المنتج غير موجود في متجرك.', 404);
  await invalidateCatalogCaches();
  if (actor.role !== 'manager') {
    await notify(store.phone, {
      kind: 'product',
      text: `${actor.name} أضاف صورة لـ «${product.nameAr}»`,
      roles: ['manager'],
      by: actor.key,
      productId: product.id,
    });
  }
  return decorate(mapStoreProduct(data), await requirePosStore(store.phone));
}

async function updateProduct(merchantPhone, productId, input = {}, actor = actorOf(null), { lockHeld = false, purchasePricing, expectedStockQuantity } = {}) {
  const store = await requirePosStore(merchantPhone);
  const edit = async () => {
    const product = await findStoreProduct(store, productId);
    const fresh = await requirePosStore(store.phone);
    const offer = fresh.offers[product.id] && product.offer ? fresh.offers[product.id] : null;
    const oldBase = product.basePrice ?? product.price;
    const currentPricing = fresh.pricing?.byProduct?.[product.id] || null;
    // undefined = بلا تغيير، null = حذف التسعير، كائن = تسعير جديد.
    let pricingEntry = purchasePricing;
    let price = input.price;
    if (input.costPrice !== undefined) {
      if (hasCostInput(input)) {
        const built = posConfig.buildProductPricing({
          cost: input.costPrice,
          retailPct: input.retailPct,
          wholesalePct: input.wholesalePct,
        });
        pricingEntry = built.entry;
        price = built.retail;
      } else {
        pricingEntry = null;
      }
    }
    let newBase = null;
    const patch = {};
    if (input.nameAr !== undefined) patch.name_ar = cleanProductName(input.nameAr);
    if (price !== undefined) {
      const base = cleanPrice(price);
      if (base !== oldBase) {
        newBase = base;
        // أثناء العرض: السعر المكتوب هو السعر الأصلي، ويُعاد حساب سعر العرض منه.
        patch.price = offer ? posConfig.offerPrice(base, offer.kind, offer.value) : base;
      }
    }
    if (input.subCategory !== undefined) {
      patch.sub_category = cleanDepartment(input.subCategory);
    }
    if (input.sectionId !== undefined || patch.sub_category) {
      const department = (patch.sub_category || product.subCategory) === 'home_goods' ? 'home_goods' : 'food_items';
      const wantedSection = input.sectionId !== undefined ? input.sectionId : product.sectionId;
      // فئة من القسم الآخر تُترك (يبقى المنتج بلا فئة) عند تغيير القسم وحده.
      const sectionId =
        input.sectionId === undefined
          ? await cleanSectionId(store.phone, wantedSection, department).catch(() => '')
          : await cleanSectionId(store.phone, wantedSection, department);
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
      if (barcode) await assertBarcodeFreeInStore(store, barcode, product.id);
      patch.barcode = barcode || null;
    }
    if (input.isAvailable !== undefined && patch.is_available === undefined) {
      patch.is_available = input.isAvailable === true;
    }
    // سعر بيع مكتوب يدوياً: نسبة ربح المفرد المحفوظة لم تعد تنطبق.
    if (pricingEntry === undefined && newBase !== null && currentPricing && currentPricing.retailPct !== null) {
      pricingEntry = { ...currentPricing, retailPct: null };
    }
    const pricingChanged = pricingEntry !== undefined && !samePricing(currentPricing, pricingEntry);
    let latest = fresh;
    if (input.lowStockAt !== undefined) {
      const alerts = await saveStockAlerts(store.phone, { productId: product.id, productAt: input.lowStockAt });
      latest = { ...latest, stockAlerts: { defaultAt: alerts.defaultAt, byProduct: alerts.byProduct } };
    }
    if (!Object.keys(patch).length) {
      // تسعير مُرسل مطابق للمحفوظ (إعادة محاولة مثلاً) ليس خطأ.
      if (input.lowStockAt === undefined && !pricingChanged && input.costPrice === undefined && purchasePricing === undefined) {
        throw new KashierError('لا يوجد تعديل.');
      }
      if (pricingChanged) latest = { ...latest, pricing: await savePricingEntry(store.phone, product.id, pricingEntry) };
      if (pricingChanged || input.lowStockAt !== undefined) await touchProduct(store, product.id);
      return decorate(product, latest);
    }
    patch.updated_at = new Date().toISOString();
    let query = assertSupabaseAdmin().from('merchant_products').update(patch).eq('id', product.id);
    if (expectedStockQuantity !== undefined && input.stockQuantity !== undefined) {
      query = expectedStockQuantity === null ? query.is('stock_quantity', null) : query.eq('stock_quantity', expectedStockQuantity);
    }
    const { data, error } = await query.select(PRODUCT_COLUMNS).maybeSingle();
    if (error) throw error;
    if (!data) throw new KashierError('تغير المنتج أثناء الحفظ. أعد المحاولة.', 409);
    await invalidateCatalogCaches();
    if (pricingChanged) latest = { ...latest, pricing: await savePricingEntry(store.phone, product.id, pricingEntry) };
    if (pricingChanged || input.lowStockAt !== undefined) await touchProduct(store, product.id);
    if (input.stockQuantity !== undefined && product.stockQuantity !== null && data.stock_quantity !== null) {
      const delta = Number(data.stock_quantity) - Number(product.stockQuantity);
      if (delta) await recordInventoryAdjustment(store.phone, decorate(mapStoreProduct(data), latest), delta, actor, 'تعديل كمية المنتج').catch((err) => console.error('accounting inventory adjustment:', err?.message || err));
    }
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
  };
  return lockHeld ? edit() : withStoreProductLock(store.phone, edit);
}

/** تصحيح فرق كمية قائمة شراء، مع التحقق من المخزون المتاح. */
async function correctPurchaseStock(store, productId, delta) {
  if (!delta) return;
  const db = assertSupabaseAdmin();
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const [row] = await fetchStoreRows(store, [productId]);
    if (!row) throw new KashierError('المنتج غير موجود.', 404);
    const current = row.stock_quantity == null ? null : Number(row.stock_quantity);
    if (current === null || current + delta < 0 || current + delta > 1000000) {
      throw new KashierError('كمية المخزون لا تسمح بهذا التصحيح.', 409);
    }
    const next = current + delta;
    const patch = { stock_quantity: next, updated_at: new Date().toISOString() };
    if (!next) patch.is_available = false;
    else if (!current && delta > 0) patch.is_available = true;
    const { data, error } = await db.from('merchant_products').update(patch)
      .eq('id', productId).eq('stock_quantity', current).select('id').maybeSingle();
    if (error) throw error;
    if (data) {
      await invalidateCatalogCaches();
      return;
    }
  }
  throw new KashierError('تغير المخزون أثناء التصحيح. حاول مجدداً.', 409);
}

/** يستبدل تواريخ انتهاء منتج: [{on, qty}] (قائمة فارغة = بلا تاريخ). */
async function setExpiryBatches(merchantPhone, productId, rawBatches) {
  const store = await requirePosStore(merchantPhone);
  const product = await findStoreProduct(store, productId);
  if (!Array.isArray(rawBatches)) throw new KashierError('قائمة التواريخ غير صحيحة.');
  // الصلاحية إجبارية: منتج في المخزون لا يبقى بلا تاريخ.
  if (!rawBatches.length && Number(product.stockQuantity || 0) > 0) {
    throw new KashierError('لا يمكن حذف آخر تاريخ صلاحية والمنتج في المخزون. أضف التاريخ الصحيح أولاً.');
  }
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
  await touchProduct(store, product.id);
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

/** A new product must have an actual storefront section when the store has sections. */
function resolveNewProductSection(sections, raw, department) {
  const id = String(raw ?? '').trim();
  const availableSections = sections.filter(section => section.department === department)
    .map(({ id, nameAr }) => ({ id, nameAr }));
  if (!id && !sections.length) return '';
  const selected = sections.find(section => section.id === id);
  if (selected?.department === department) return id;
  const code = !id ? 'SECTION_REQUIRED' : !selected ? 'SECTION_NOT_FOUND' : 'SECTION_DEPARTMENT_MISMATCH';
  const message = !id ? 'اختر فئة للمنتج الجديد قبل الحفظ.' : !selected ? 'الفئة غير موجودة.' : 'الفئة من القسم الآخر.';
  throw Object.assign(new KashierError(message, 400), { code, details: { department, availableSections } });
}

/** فئة المنتج: معرّف فئة موجودة في المتجر (ومن نفس القسم إن حُدّد)، أو '' (بلا فئة). */
async function cleanSectionId(phone, raw, department) {
  const id = String(raw ?? '').trim();
  if (!id) return '';
  const sections = await readStoreSections(phone);
  const section = sections.find((s) => s.id === id);
  if (!section) throw new KashierError('الفئة غير موجودة.');
  if (department && section.department !== department) throw new KashierError('الفئة من القسم الآخر.');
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

/** قسم كل منتج فقط (لعدّ منتجات الأقسام) بدل تحميل المنتجات كاملة. */
async function listSectionIds(store) {
  const out = [];
  for (let from = 0; from < PRODUCT_MAX; from += PRODUCT_PAGE) {
    const { data, error } = await assertSupabaseAdmin()
      .from('merchant_products')
      .select('id, section_id')
      .in('phone', phonesOf(store))
      .order('id', { ascending: true })
      .range(from, from + PRODUCT_PAGE - 1);
    if (error) throw error;
    for (const row of data || []) out.push(String(row.section_id || ''));
    if (!data || data.length < PRODUCT_PAGE) break;
  }
  return out;
}

/** الأقسام مع عدد منتجات كل قسم، ووقت التوصيل. */
async function getStorefront(merchantPhone) {
  const { readDelivery } = require('./grocery_market');
  const store = await requirePosStore(merchantPhone);
  const [sections, rows] = await Promise.all([readStoreSections(store.phone), listSectionIds(store)]);
  const counts = {};
  for (const sectionId of rows) if (sectionId) counts[sectionId] = (counts[sectionId] || 0) + 1;
  return {
    sections: sections.map((s) => ({ id: s.id, nameAr: s.nameAr, department: s.department, count: counts[s.id] || 0 })),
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
    const known = new Map(current.map((s) => [s.id, s]));
    const names = new Set();
    const next = rawList.map((raw, i) => {
      const nameAr = cleanSectionName(raw?.nameAr);
      let id = String(raw?.id || '').trim();
      const old = known.get(id);
      if (!old) id = `sec_${crypto.randomBytes(5).toString('hex')}`;
      const department = cleanDepartment(raw?.department, old?.department || 'food_items');
      if (names.has(`${department}|${nameAr}`)) throw new KashierError(`الفئة «${nameAr}» مكررة.`);
      names.add(`${department}|${nameAr}`);
      return { id, name_ar: nameAr, nameAr, department, sort_order: i, sortOrder: i };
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
async function addSection(merchantPhone, rawName, actor = actorOf(null), rawDepartment) {
  const store = await requirePosStore(merchantPhone);
  const nameAr = cleanSectionName(rawName);
  const department = cleanDepartment(rawDepartment);
  const result = await withStoreProductLock(`sections:${store.phone}`, async () => {
    const current = await readStoreSections(store.phone);
    const same = current.find((s) => s.nameAr === nameAr && s.department === department);
    if (same) return { id: same.id, created: false };
    if (current.length >= SECTION_MAX) throw new KashierError(`أقصى عدد ${SECTION_MAX} فئة.`);
    const id = `sec_${crypto.randomBytes(5).toString('hex')}`;
    const next = [...current, { id, nameAr, department, sortOrder: current.length }].map((s, i) => ({
      id: s.id,
      name_ar: s.nameAr,
      nameAr: s.nameAr,
      department: s.department,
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
    const product = await findStoreProduct(await requirePosStore(store.phone), productId);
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
    await touchProduct(store, productId);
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
      await touchProduct(store, id);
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
  setScaleCode,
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
  getPricingSettings,
  savePricingSettings,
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
  samePhone,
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
  mapSale,
  saleCreatedAt,
  listSales,
  getSale,
  buildReport,
  updateProduct,
  correctPurchaseStock,
  recordInventoryAdjustment,
  setProductImage,
  listStoreProducts,
  listStoreProductsByIds,
  listReturns,
  mapReturn,
  recordReturn,
  recordDamage,
  listDamage,
  productWithBarcode,
  assertBarcodeFreeInStore,
  generateFreeBarcode,
  withStoreProductLock,
  cleanProductName,
  cleanPrice,
  cleanQuantity,
  cleanBarcode,
  phonesOf,
  syncStoreProducts,
  getStoreProduct,
  saveQuantityWholesale,
  invalidateMergedCatalog,
  setPendingPrice,
  reducePendingPrice,
  cleanNewExpiry,
  cleanDepartment,
  readStoreSections,
  resolveNewProductSection,
  expiryFor,
  switchDuePrices,
  removeReceivedStock,
  removeProduct,
  notify,
  mapStoreProduct,
  createProduct,
  receiveStock,
  generateStoreBarcode,
  ean13CheckDigit,
  SUB_CATEGORIES,
};
