/**
 * بحث متوسّع: أول 30 ثانية ضمن 1 كم من نقطة الانطلاق،
 * ثم +1 كم كل 30 ثانية حتى قبول الطلب أو انتهاء مهلة 5 دقائق.
 */

const WAVE_MS = 30 * 1000;
const START_RADIUS_KM = 1;
const STEP_KM = 1;
const SEARCH_TIMEOUT_MS = 300 * 1000;

function usesExpandingTaxiSearch(taxiType) {
  const type = String(taxiType || '')
    .trim()
    .toLowerCase()
    .replace(/[\s_-]+/g, '');
  return type === 'economic' || type === 'super' || type === 'starx11' || type === 'starx';
}

function matchingWaveIndex(createdAt, nowMs = Date.now()) {
  const start = Date.parse(createdAt);
  const origin = Number.isFinite(start) ? start : nowMs;
  const elapsed = Math.max(0, nowMs - origin);
  return Math.floor(elapsed / WAVE_MS);
}

function matchingRadiusKm(createdAt, nowMs = Date.now()) {
  return START_RADIUS_KM + matchingWaveIndex(createdAt, nowMs) * STEP_KM;
}

function isWithinSearchTimeout(createdAt, nowMs = Date.now()) {
  const start = Date.parse(createdAt);
  if (!Number.isFinite(start)) return true;
  return nowMs - start < SEARCH_TIMEOUT_MS;
}

module.exports = {
  WAVE_MS,
  START_RADIUS_KM,
  STEP_KM,
  SEARCH_TIMEOUT_MS,
  usesExpandingTaxiSearch,
  matchingWaveIndex,
  matchingRadiusKm,
  isWithinSearchTimeout,
};
