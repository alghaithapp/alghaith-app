const { getUserState, saveUserState } = require('../supabase_repo/users');
const { resolvePhoneKey } = require('../supabase_repo/common');

const cache = new Map();
const CACHE_TTL_MS = 30 * 1000;

async function getSessionGate(phone) {
  const key = String(phone || '').trim();
  const now = Date.now();
  const hit = cache.get(key);
  if (hit && now - hit.at < CACHE_TTL_MS) return hit;
  const phoneKey = await resolvePhoneKey(key);
  const state = (await getUserState(phoneKey)) || {};
  const gate = {
    at: now,
    phone: phoneKey,
    suspended: state.accountSuspended === true,
    epoch: Number(state.sessionEpoch || state.session_epoch || 0),
  };
  cache.set(key, gate);
  return gate;
}

function invalidateSessionGate(phone) {
  cache.delete(String(phone || '').trim());
}

async function bumpSessionEpoch(phone) {
  const phoneKey = await resolvePhoneKey(phone);
  const state = (await getUserState(phoneKey)) || {};
  const next = { ...state, sessionEpoch: Number(state.sessionEpoch || 0) + 1 };
  await saveUserState(phoneKey, next);
  invalidateSessionGate(phoneKey);
  return next.sessionEpoch;
}

async function isAccountSuspended(phone) {
  return (await getSessionGate(phone)).suspended;
}

module.exports = { getSessionGate, invalidateSessionGate, bumpSessionEpoch, isAccountSuspended };
