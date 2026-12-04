'use strict';
/**
 * إعدادات «ماركت الغيث» المحفوظة في merchant_profiles.pos_config (بدون جداول إضافية):
 * - expiry: تواريخ انتهاء الصلاحية لكل منتج (دفعات) ومدة التنبيه قبل الانتهاء.
 * - offers: عروض الخصم (نسبة أو مبلغ) مع السعر الأصلي لإرجاعه عند انتهاء العرض.
 * - notices / noticeSeen: سجل الإشعارات لكل الأدوار وآخر وقت قرأه كل مستخدم.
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

module.exports = {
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
  readNotices,
  pushNotice,
  noticesFor,
  markNoticesSeen,
};
