'use strict';

/**
 * أرقام محظورة من التسجيل كسائق تكسي أو مندوب توصيل (يحددها الأدمن).
 * تُخزَّن في app_configs بالمفتاح blocked_operator_phones: { items: [{ phone, reason, blockedAt, blockedBy }] }.
 * المقارنة بآخر 10 أرقام حتى تتطابق صيغ ‎+964 / 964 / 07.
 */

const { assertSupabaseAdmin, nowIso } = require('../supabase_repo/common');

const CONFIG_KEY = 'blocked_operator_phones';
const CACHE_TTL_MS = 30_000;
const BLOCKED_MESSAGE = 'هذا الرقم محظور من التسجيل كسائق أو مندوب. تواصل مع الدعم.';

let _cache = null;
let _cacheAt = 0;

function phoneKey(phone) {
  const digits = String(phone || '').replace(/\D/g, '');
  return digits.length >= 10 ? digits.slice(-10) : '';
}

async function readItems() {
  const supabase = assertSupabaseAdmin();
  const { data, error } = await supabase
    .from('app_configs')
    .select('value')
    .eq('key', CONFIG_KEY)
    .maybeSingle();
  if (error) throw new Error(error.message);
  return Array.isArray(data?.value?.items) ? data.value.items : [];
}

async function writeItems(items) {
  const supabase = assertSupabaseAdmin();
  const { error } = await supabase.from('app_configs').upsert(
    {
      key: CONFIG_KEY,
      value: { items },
      label: 'أرقام محظورة من تسجيل السائقين والمندوبين',
      updated_at: nowIso(),
    },
    { onConflict: 'key' },
  );
  if (error) throw new Error(error.message);
  _cache = items;
  _cacheAt = Date.now();
}

async function listBlockedOperatorPhones() {
  if (_cache && Date.now() - _cacheAt < CACHE_TTL_MS) return _cache;
  _cache = await readItems();
  _cacheAt = Date.now();
  return _cache;
}

async function getBlockedOperatorPhone(phone) {
  const key = phoneKey(phone);
  if (!key) return null;
  const items = await listBlockedOperatorPhones();
  return items.find((item) => phoneKey(item.phone) === key) || null;
}

async function blockOperatorPhone(phone, { reason = '', blockedBy = '' } = {}) {
  const key = phoneKey(phone);
  if (!key) throw new Error('رقم الهاتف غير صالح.');
  const items = (await readItems()).filter((item) => phoneKey(item.phone) !== key);
  const entry = {
    phone: String(phone).trim(),
    reason: String(reason || '').trim(),
    blockedAt: nowIso(),
    blockedBy: String(blockedBy || '').trim(),
  };
  await writeItems([entry, ...items]);
  return entry;
}

async function unblockOperatorPhone(phone) {
  const key = phoneKey(phone);
  if (!key) throw new Error('رقم الهاتف غير صالح.');
  const items = await readItems();
  const next = items.filter((item) => phoneKey(item.phone) !== key);
  await writeItems(next);
  return next.length !== items.length;
}

/** يرمي خطأ 403 إن كان الرقم محظوراً من التسجيل. */
async function assertOperatorPhoneNotBlocked(phone) {
  const blocked = await getBlockedOperatorPhone(phone);
  if (!blocked) return;
  const error = new Error(BLOCKED_MESSAGE);
  error.statusCode = 403;
  error.code = 'operator_phone_blocked';
  throw error;
}

module.exports = {
  listBlockedOperatorPhones,
  getBlockedOperatorPhone,
  blockOperatorPhone,
  unblockOperatorPhone,
  assertOperatorPhoneNotBlocked,
};
