const { SESSION_MAX_AGE_SECONDS } = require('./session_policy');
const { getUserGateState } = require('../supabase_repo/users');
const { resolvePhoneKey, canonicalPhone } = require('../supabase_repo/common');

const cache = new Map();
const CACHE_TTL_MS = 30 * 1000;

const DEFAULT_SUSPENSION_MESSAGE = 'حسابك موقوف. تواصل مع الدعم.';

function emptyGate(phone = '') {
  return {
    at: Date.now(),
    phone: String(phone || '').trim(),
    suspended: false,
    reason: '',
    scope: 'all',
    epoch: 0,
    revokedSessions: {},
    // لم تُقرأ الحالة من قاعدة البيانات — لا يُعتمد عليها لإصدار/تجديد جلسة.
    degraded: true,
  };
}

async function getSessionGate(phone) {
  const key = String(phone || '').trim();
  const now = Date.now();
  const hit = cache.get(key);
  if (hit && now - hit.at < CACHE_TTL_MS) return hit;

  const localKey = canonicalPhone(key) || key;
  try {
    const loaded = await Promise.race([
      (async () => {
        let phoneKey = key;
        try {
          phoneKey = await resolvePhoneKey(key);
        } catch (_) {
          phoneKey = localKey;
        }
        const state = await getUserGateState(phoneKey);
        const suspended = state.accountSuspended === true;
        return {
          at: now,
          phone: phoneKey,
          suspended,
          reason: suspended ? state.accountSuspendedReason : '',
          scope: suspended ? state.accountSuspendedScope : 'all',
          epoch: Number(state.sessionEpoch || 0),
          revokedSessions: state.revokedSessions || {},
          revokedBefore: Number(state.sessionsRevokedBefore || 0),
          degraded: false,
        };
      })(),
      new Promise((resolve) => setTimeout(() => resolve(null), 2500)),
    ]);

    if (!loaded) {
      const fallback = emptyGate(localKey);
      cache.set(key, { ...fallback, at: now });
      return fallback;
    }

    cache.set(key, loaded);
    return loaded;
  } catch (error) {
    // لا تُسقط طلبات /db بسبب فشل قراءة app_state — استخدم بوابة آمنة مؤقتاً.
    console.warn(
      'getSessionGate fallback:',
      error?.message || error,
    );
    const fallback = emptyGate(localKey);
    cache.set(key, { ...fallback, at: now });
    return fallback;
  }
}

function invalidateSessionGate(phone) {
  cache.delete(String(phone || '').trim());
}

async function bumpSessionEpoch(phone) {
  // نستخدم writer خاصاً لأن sessionEpoch محجوب عن قائمة app_state المسموحة.
  const { bumpSessionEpochState } = require('../supabase_repo/users');
  const next = await bumpSessionEpochState(phone);
  invalidateSessionGate(phone);
  return next;
}

/** خروج من جهاز واحد: يُلغي جلسته فقط ولا يمسّ بقية الأجهزة. */
async function revokeSession(phone, sid) {
  const { revokeSessionState } = require('../supabase_repo/users');
  await revokeSessionState(phone, sid, Math.floor(Date.now() / 1000) + SESSION_MAX_AGE_SECONDS);
  invalidateSessionGate(phone);
}

/** هل أُلغيت الجلسة (خروج من هذا الجهاز، أو إلغاء شامل عبر epoch)؟ */
function isSessionRevoked(session, gate) {
  if (!gate) return false;
  if (session.sid && gate.revokedSessions && gate.revokedSessions[session.sid]) return true;
  // نقل رقم لحساب آخر: كل دخول سابق لهذا الوقت ملغى، ولو كان التوكن قديماً بلا se.
  if (gate.revokedBefore > 0 && Number(session.authAt || session.iat || 0) < gate.revokedBefore) return true;
  // فقط التوكنات التي تحمل se صراحةً تخضع لإلغاء الجلسة عبر epoch.
  return session.hasSe === true && gate.epoch > 0 && Number(session.se || 0) < gate.epoch;
}

async function isAccountSuspended(phone) {
  return (await getSessionGate(phone)).suspended;
}

/**
 * Blocks a whole account (scope = all) or only one service (scope = taxi).
 * Falls back to a full block when the stored scope is missing or invalid.
 */
function isBlockedForScope(gate, scope) {
  if (!gate || gate.suspended !== true) return false;
  const stored = String(gate.scope || 'all').trim().toLowerCase();
  const requested = String(scope || 'all').trim().toLowerCase();
  // 'taxi' هو النطاق الجزئي الوحيد المسموح. أي قيمة أخرى = حظر كامل.
  if (stored !== 'taxi') return true;
  return requested === 'taxi';
}

/** Builds the client-facing block payload from the gate. */
function buildBlockPayload(gate) {
  const message =
    String(gate?.reason || '').trim() || DEFAULT_SUSPENSION_MESSAGE;
  return {
    code: 'ACCOUNT_BLOCKED',
    scope: String(gate?.scope || 'all').trim() || 'all',
    message,
  };
}

module.exports = {
  DEFAULT_SUSPENSION_MESSAGE,
  getSessionGate,
  invalidateSessionGate,
  bumpSessionEpoch,
  revokeSession,
  isSessionRevoked,
  isAccountSuspended,
  isBlockedForScope,
  buildBlockPayload,
};
