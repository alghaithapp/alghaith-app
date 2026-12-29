'use strict';
/**
 * إعدادات «ماركت الغيث» المحفوظة في merchant_profiles.pos_config (بدون جداول إضافية):
 * - expiry: تواريخ انتهاء الصلاحية لكل منتج (دفعات) ومدة التنبيه قبل الانتهاء.
 * - offers: عروض الخصم (نسبة أو مبلغ) مع السعر الأصلي لإرجاعه عند انتهاء العرض.
 * - notices / noticeSeen: سجل الإشعارات لكل الأدوار وآخر وقت قرأه كل مستخدم.
 * - pricing: سعر الشراء ونسب الربح وسعر الجملة لكل منتج، وحد التحوّل لسعر الجملة.
 * دوال هذا الملف لا تلمس قاعدة البيانات.
 */

const DEFAULT_EXPIRY_WARN_DAYS = 10;
const MAX_BATCHES = 12;
const NOTICE_LIMIT = 200;
const NOTICE_ROLES = ['manager', 'cashier', 'stock'];
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

class ConfigError extends Error {
  constructor(message, status = 400) {
    super(message);
    this.status = status;
  }
}

function isValidDate(value) {
  if (!DATE_RE.test(String(value || ''))) return false;
  const d = new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === value;
}

/** عدد الأيام من `today` إلى `on` (سالب = انتهى). */
function daysBetween(today, on) {
  return Math.round((Date.parse(`${on}T00:00:00Z`) - Date.parse(`${today}T00:00:00Z`)) / 86_400_000);
}

function obj(value) {
  return value && typeof value === 'object' && !Array.isArray(value) ? value : {};
}

// ── الصلاحية ──────────────────────────────────────────────────────────────

function cleanWarnDays(raw) {
  const n = Number.parseInt(String(raw), 10);
  if (!Number.isFinite(n) || n < 1 || n > 365) throw new ConfigError('مدة التنبيه من 1 إلى 365 يوماً.');
  return n;
}

function cleanExpiryDate(raw) {
  const on = String(raw || '').trim();
  if (!isValidDate(on)) throw new ConfigError('تاريخ الانتهاء غير صحيح.');
  return on;
}

function cleanBatchQty(raw) {
  const qty = Number.parseInt(String(raw ?? ''), 10);
  if (!(qty >= 1 && qty <= 1_000_000)) throw new ConfigError('كمية غير صحيحة.');
  return qty;
}

function readBatches(list) {
  const out = [];
  for (const b of Array.isArray(list) ? list : []) {
    const on = String(b?.on || '');
    const qty = Number.parseInt(String(b?.qty ?? ''), 10);
    if (isValidDate(on) && qty >= 1) out.push({ on, qty });
  }
  return out;
}

function readExpiry(config) {
  const raw = obj(obj(config).expiry);
  let warnDays = DEFAULT_EXPIRY_WARN_DAYS;
  try {
    if (raw.warnDays !== undefined) warnDays = cleanWarnDays(raw.warnDays);
  } catch {
    warnDays = DEFAULT_EXPIRY_WARN_DAYS;
  }
  const byProduct = {};
  for (const [id, list] of Object.entries(obj(raw.byProduct))) {
    const batches = readBatches(list);
    if (batches.length) byProduct[id] = batches;
  }
  return { warnDays, byProduct };
}

/** يدمج دفعة في القائمة (نفس التاريخ يجمع الكمية) ويرتّبها من الأقرب انتهاءً. */
function addBatch(batches, on, qty) {
  const list = readBatches(batches);
  const same = list.find((b) => b.on === on);
  if (same) same.qty = Math.min(1_000_000, same.qty + qty);
  else list.push({ on, qty });
  list.sort((a, b) => a.on.localeCompare(b.on));
  return list.slice(-MAX_BATCHES);
}

/** ينقص كمية من دفعة تاريخ معيّن (حذف صنف أُدخل بالخطأ). */
function removeBatchQty(batches, on, qty) {
  const list = readBatches(batches);
  const same = list.find((b) => b.on === on);
  if (same) same.qty -= qty;
  return list.filter((b) => b.qty >= 1);
}

/**
 * الكمية الباقية من كل دفعة: البيع يأخذ من الأقدم أولاً، فالمخزون الحالي
 * يُنسب للدفعات الأحدث انتهاءً. المخزون غير المحدود (null) يبقي الدفعات كما هي.
 */
function remainingBatches(batches, stockQuantity) {
  const list = readBatches(batches).sort((a, b) => b.on.localeCompare(a.on));
  if (stockQuantity === null || stockQuantity === undefined) return list.sort((a, b) => a.on.localeCompare(b.on));
  let left = Math.max(0, Number(stockQuantity) || 0);
  const out = [];
  for (const b of list) {
    if (left <= 0) break;
    const qty = Math.min(b.qty, left);
    left -= qty;
    out.push({ on: b.on, qty });
  }
  return out.sort((a, b) => a.on.localeCompare(b.on));
}

/** حالة صلاحية المنتج: expired / soon / ok، أو null إن لم يُسجَّل له تاريخ. */
function expiryInfo(batches, stockQuantity, warnDays, today) {
  const remaining = remainingBatches(batches, stockQuantity);
  if (!remaining.length) return null;
  const nearest = remaining[0];
  const daysLeft = daysBetween(today, nearest.on);
  const state = daysLeft < 0 ? 'expired' : daysLeft <= warnDays ? 'soon' : 'ok';
  const affected = remaining
    .filter((b) => daysBetween(today, b.on) <= warnDays)
    .reduce((sum, b) => sum + b.qty, 0);
  return {
    batches: remaining.map((b) => ({ ...b, daysLeft: daysBetween(today, b.on) })),
    nearest: nearest.on,
    daysLeft,
    state,
    affectedQty: affected,
    warnDays,
  };
}

// ── العروض ────────────────────────────────────────────────────────────────

function readOffer(raw) {
  const o = obj(raw);
  const kind = o.kind === 'amount' ? 'amount' : o.kind === 'percent' ? 'percent' : null;
  const value = Number(o.value);
  const basePrice = Number(o.basePrice);
  if (!kind || !(value > 0) || !(basePrice > 0)) return null;
  return {
    kind,
    value,
    basePrice,
    endsOn: isValidDate(o.endsOn) ? o.endsOn : null,
    at: String(o.at || ''),
    by: String(o.by || ''),
  };
}

function readOffers(config) {
  const out = {};
  for (const [id, raw] of Object.entries(obj(obj(config).offers))) {
    const offer = readOffer(raw);
    if (offer) out[id] = offer;
  }
  return out;
}

/** السعر بعد الخصم. يرمي إن كان الخصم غير منطقي. */
function offerPrice(basePrice, kind, rawValue) {
  const base = Number(basePrice);
  const value = Number(rawValue);
  if (!(base > 0)) throw new ConfigError('سعر المنتج غير صحيح.');
  if (kind === 'percent') {
    if (!(Number.isInteger(value) && value >= 1 && value <= 95)) throw new ConfigError('نسبة الخصم من 1 إلى 95.');
    return Math.max(1, Math.round((base * (100 - value)) / 100));
  }
  if (kind === 'amount') {
    if (!(Number.isInteger(value) && value >= 1)) throw new ConfigError('اكتب مبلغ الخصم.');
    if (value >= base) throw new ConfigError('مبلغ الخصم أكبر من سعر المنتج.');
    return base - value;
  }
  throw new ConfigError('نوع الخصم غير صحيح.');
}

function offerEnded(offer, today) {
  return Boolean(offer?.endsOn && offer.endsOn < today);
}

// ── التسعير: سعر الشراء ونسب الربح وسعر الجملة ─────────────────────────────

const DEFAULT_WHOLESALE_AT = 10_000;
const PRICE_STEP = 250;

/** يقرّب لأقرب 250 دينار، ولا ينزل عن `floor` (سعر الشراء) ولا عن 250. */
function roundPrice(raw, floor = 0) {
  let price = Math.round(Number(raw) / PRICE_STEP) * PRICE_STEP;
  if (price < floor) price = Math.ceil(floor / PRICE_STEP) * PRICE_STEP;
  return Math.max(PRICE_STEP, price);
}

/** تقريب إجمالي فاتورة البيع مرة واحدة. */
function roundSaleTotal(raw) {
  return Number(raw) > 0 ? roundPrice(raw) : 0;
}

/** سعر البيع من سعر الشراء ونسبة الربح، مقرّباً لأقرب 250. */
function priceFromCost(cost, pct) {
  return roundPrice((Number(cost) * (100 + Number(pct))) / 100, Number(cost));
}

/** سعر الجملة من سعر الشراء ونسبة الربح كما هو بلا تقريب لـ 250 (لأقرب دينار)، ولا ينزل عن سعر الشراء. */
function wholesaleFromCost(cost, pct) {
  const c = Number(cost);
  return Math.max(c, Math.round((c * (100 + Number(pct))) / 100));
}

function cleanCost(raw) {
  const value = Number(String(raw ?? '').trim());
  const cost = Math.round(value);
  if (!(Number.isFinite(value) && value > 0 && value <= 100_000_000 && cost >= 1)) throw new ConfigError('اكتب سعر شراء صحيح.');
  return cost;
}

function cleanMarkup(raw, label) {
  const pct = Number(String(raw ?? '').trim());
  if (String(raw ?? '').trim() === '' || !(Number.isFinite(pct) && pct >= 0 && pct <= 1000)) {
    throw new ConfigError(`نسبة ربح ${label} رقم من 0 إلى 1000.`);
  }
  return pct;
}

function cleanWholesaleAt(raw) {
  const n = Number(String(raw ?? '').trim());
  if (String(raw ?? '').trim() === '' || !(Number.isInteger(n) && n >= 0 && n <= 100_000_000)) {
    throw new ConfigError('حد سعر الجملة غير صحيح.');
  }
  return n;
}

const isPct = (v) => Number.isFinite(v) && v >= 0 && v <= 1000;

/**
 * سعر الدفعة الجديدة المؤجَّل: يُطبَّق عندما تنفد الكمية القديمة،
 * أي عندما يصل المخزون إلى `switchAtQty` (كمية الدفعة الجديدة) أو أقل.
 */
function readNextPrice(raw) {
  const n = obj(raw);
  const cost = Number(n.cost);
  const retail = Number(n.retail);
  const switchAtQty = Number(n.switchAtQty);
  if (!(Number.isInteger(cost) && cost > 0 && Number.isInteger(retail) && retail > 0)) return null;
  if (!(Number.isInteger(switchAtQty) && switchAtQty >= 0) || !isPct(n.retailPct)) return null;
  const wholesale = Number(n.wholesale);
  return {
    cost,
    retailPct: n.retailPct,
    wholesalePct: isPct(n.wholesalePct) ? n.wholesalePct : null,
    retail,
    wholesale: Number.isInteger(wholesale) && wholesale > 0 ? wholesale : null,
    switchAtQty,
    purchaseId: n.purchaseId ? String(n.purchaseId) : null,
    supplierName: String(n.supplierName || ''),
    at: String(n.at || ''),
  };
}

function readProductPricing(raw) {
  const p = obj(raw);
  const cost = Number(p.cost);
  if (p.cost == null || p.cost === '' || !(Number.isInteger(cost) && cost >= 0)) return null;
  const wholesale = Number(p.wholesale);
  const out = {
    cost,
    retailPct: isPct(p.retailPct) ? p.retailPct : null,
    wholesalePct: isPct(p.wholesalePct) ? p.wholesalePct : null,
    wholesale: Number.isInteger(wholesale) && wholesale > 0 ? wholesale : null,
  };
  const next = readNextPrice(p.next);
  if (next) out.next = next;
  return out;
}

function readPricing(config) {
  const raw = obj(obj(config).pricing);
  let wholesaleAt = DEFAULT_WHOLESALE_AT;
  if (raw.wholesaleAt !== undefined) {
    try {
      wholesaleAt = cleanWholesaleAt(raw.wholesaleAt);
    } catch {
      wholesaleAt = DEFAULT_WHOLESALE_AT;
    }
  }
  const byProduct = {};
  for (const [id, entry] of Object.entries(obj(raw.byProduct))) {
    const p = readProductPricing(entry);
    if (p) byProduct[id] = p;
  }
  return { wholesaleAt, byProduct };
}

/**
 * سعر الشراء ونسبتا الربح ← سعر المفرد وسعر الجملة (نسبة الجملة اختيارية).
 * @returns {{entry:object, retail:number, wholesale:number|null}}
 */
function buildProductPricing({ cost: rawCost, retailPct: rawRetail, wholesalePct: rawWholesale }) {
  const cost = cleanCost(rawCost);
  const retailPct = cleanMarkup(rawRetail, 'المفرد');
  const noWholesale = rawWholesale === undefined || rawWholesale === null || String(rawWholesale).trim() === '';
  const wholesalePct = noWholesale ? null : cleanMarkup(rawWholesale, 'الجملة');
  const wholesale = wholesalePct === null ? null : wholesaleFromCost(cost, wholesalePct);
  if (wholesale !== null && wholesalePct > retailPct) throw new ConfigError('نسبة ربح الجملة أكبر من نسبة ربح المفرد.');
  // تقريب المفرد لأقرب 250 قد ينزله تحت الجملة (500 + 15% = 575 ← 500): يُقرّب للأعلى عندها.
  let retail = priceFromCost(cost, retailPct);
  if (wholesale !== null && wholesale > retail) retail = Math.ceil(wholesale / PRICE_STEP) * PRICE_STEP;
  return { entry: { cost, retailPct, wholesalePct, wholesale }, retail, wholesale };
}

/** أسعار الجملة تُطبّق عندما يصل مجموع السلة بسعر المفرد إلى الحد (0 = معطّل). */
function wholesaleApplies(retailTotal, wholesaleAt) {
  return Number(wholesaleAt) > 0 && Number(retailTotal) >= Number(wholesaleAt);
}

// ── الإشعارات ─────────────────────────────────────────────────────────────

function readNotices(config) {
  const list = Array.isArray(obj(config).notices) ? config.notices : [];
  return list
    .filter((n) => n && typeof n === 'object' && n.id && n.text && n.at)
    .map((n) => ({
      id: String(n.id),
      at: String(n.at),
      kind: String(n.kind || 'info'),
      text: String(n.text),
      roles: (Array.isArray(n.roles) ? n.roles : NOTICE_ROLES).filter((r) => NOTICE_ROLES.includes(r)),
      by: String(n.by || ''),
      productId: n.productId ? String(n.productId) : null,
    }));
}

/** يضيف إشعاراً في أول السجل ويقص السجل لآخر NOTICE_LIMIT. */
function pushNotice(config, notice, now = new Date()) {
  const roles = (notice.roles || NOTICE_ROLES).filter((r) => NOTICE_ROLES.includes(r));
  const entry = {
    id: `${now.getTime().toString(36)}-${Math.random().toString(36).slice(2, 8)}`,
    at: now.toISOString(),
    kind: String(notice.kind || 'info'),
    text: String(notice.text || '').slice(0, 240),
    roles: roles.length ? roles : NOTICE_ROLES,
    by: String(notice.by || ''),
    productId: notice.productId ? String(notice.productId) : null,
  };
  config.notices = [entry, ...readNotices(config)].slice(0, NOTICE_LIMIT);
  return entry;
}

/** إشعارات دور معيّن مع حالة القراءة لهذا المستخدم. */
function noticesFor(config, role, userKey) {
  const seenAt = String(obj(obj(config).noticeSeen)[userKey] || '');
  const items = readNotices(config)
    .filter((n) => n.roles.includes(role))
    .map(({ roles, ...n }) => ({ ...n, mine: n.by === userKey, unread: n.by !== userKey && n.at > seenAt }));
  return { items, seenAt: seenAt || null };
}

function markNoticesSeen(config, userKey, now = new Date()) {
  config.noticeSeen = { ...obj(config.noticeSeen), [userKey]: now.toISOString() };
  return config.noticeSeen[userKey];
}

// ── البيع بالوزن (ميزان الباركود) ─────────────────────────────────────────
// المنتج الذي له «رقم ميزان» يُباع بالوزن: مخزونه وكميات بيعه بالغرام، وسعره للكيلو.

const GRAMS_PER_KG = 1000;

/** رقم الصنف في الميزان: 5 أرقام (صيغة باركود الميزان 27-IIIII-WWWWW-C). */
function cleanScaleCode(raw) {
  const code = String(raw ?? '').trim();
  if (!/^\d{1,5}$/.test(code) || Number(code) < 1) throw new ConfigError('رقم الميزان من 1 إلى 99999.');
  return code.padStart(5, '0');
}

/** أرقام الميزان لكل منتج: { productId: '00012' }. */
function readScale(config) {
  const raw = obj(obj(config).scale);
  const byProduct = {};
  for (const [id, code] of Object.entries(obj(raw.byProduct))) {
    try {
      byProduct[id] = cleanScaleCode(code);
    } catch {
      /* رقم تالف يُتجاهل */
    }
  }
  return { byProduct };
}

/** Optional per-product wholesale rule, whose pack price is stored as whole dinars. */
function readQuantityWholesale(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const { minQuantity, packQuantity, packPrice } = raw;
  if (![minQuantity, packQuantity, packPrice].every(Number.isSafeInteger) ||
      minQuantity < 2 || minQuantity > 999 || packQuantity < 2 || packQuantity > 999 ||
      packPrice < 1 || packPrice > 100000000) return null;
  return { minQuantity, packQuantity, packPrice };
}

function quantityUnitPrice(product, quantity) {
  const rule = readQuantityWholesale(product.quantityWholesale);
  if (!rule) return null;
  return quantity >= rule.minQuantity ? rule.packPrice / rule.packQuantity : Number(product.price || 0);
}

/** Quantity-priced lines retain their exact extended price, rounded only to a whole IQD.
 * Commercial rounding applies to the remaining normal lines, exactly as before.
 */
function saleLinesTotal(lines, roundingStep) {
  const exact = lines.reduce((sum, line) => sum + (line.quantityPricing ? lineAmount(line) : 0), 0);
  const ordinary = lines.reduce((sum, line) => sum + (line.quantityPricing ? 0 : lineAmount(line)), 0);
  return exact + (roundingStep === PRICE_STEP ? roundSaleTotal(ordinary) : ordinary);
}

/** مبلغ سطر: للمنتج بالوزن الكمية بالغرام والسعر للكيلو. */
function lineAmount(line) {
  const qty = Number(line?.qty || 0);
  const price = Number(line?.unitPrice || 0);
  if (line?.weighed) return Math.round((qty * price) / GRAMS_PER_KG);
  const rule = readQuantityWholesale(line?.quantityPricing);
  if (rule && line.quantityPricing.applied === true) return Math.round(qty * rule.packPrice / rule.packQuantity);
  return rule ? Math.round(qty * price) : qty * price;
}

module.exports = {
  GRAMS_PER_KG,
  cleanScaleCode,
  readScale,
  lineAmount,
  readQuantityWholesale,
  quantityUnitPrice,
  saleLinesTotal,
  ConfigError,
  DEFAULT_EXPIRY_WARN_DAYS,
  NOTICE_LIMIT,
  NOTICE_ROLES,
  isValidDate,
  daysBetween,
  cleanWarnDays,
  cleanExpiryDate,
  cleanBatchQty,
  readBatches,
  readExpiry,
  addBatch,
  remainingBatches,
  expiryInfo,
  readOffer,
  readOffers,
  offerPrice,
  offerEnded,
  DEFAULT_WHOLESALE_AT,
  PRICE_STEP,
  roundPrice,
  roundSaleTotal,
  priceFromCost,
  wholesaleFromCost,
  cleanCost,
  cleanMarkup,
  cleanWholesaleAt,
  readProductPricing,
  readNextPrice,
  removeBatchQty,
  readPricing,
  buildProductPricing,
  wholesaleApplies,
  readNotices,
  pushNotice,
  noticesFor,
  markNoticesSeen,
};
