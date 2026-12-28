/**
 * بحث متوسّع (رادار): 2 كم أول 15 ثانية ثم +2 كم كل 15 ثانية.
 * حتى 10 كم خلال 5 دقائق.
 * يُستخدم لإشعارات التكسي الاقتصادي وستاركس 11 فقط.
 *
 * التشغيل/الإيقاف من لوحة الأدمن: feature flag expanding_taxi_search_enabled.
 */

const WAVE_MS = 15 * 1000;
const START_RADIUS_KM = 2;
const STEP_KM = 2;
const MAX_WAVES = 10;
const MAX_RADIUS_KM = 10;
const SEARCH_TIMEOUT_MS = 300 * 1000;
// مهلة انتظار ردود الكباتن على طلب الموقع الحي قبل بدء الرادار —
// كافية لاستيقاظ التطبيق والتقاط GPS وإرساله، دون تأخير ملموس للزبون.
const LOCATION_PING_WAIT_MS = 6 * 1000;

function normalizeTaxiType(value) {
  return String(value || 'economic')
    .trim()
    .toLowerCase()
    .replace(/[\s_-]+/g, '');
}

/** هل نوع التكسي يدعم موجات البحث المتوسّع (عند تفعيل العلم من الأدمن)؟ */
function usesExpandingTaxiSearch(taxiType) {
  const type = normalizeTaxiType(taxiType);
  return type === 'economic' || type === 'starx11';
}

function matchingWaveIndex(createdAt, nowMs = Date.now()) {
  const start = Date.parse(createdAt);
  const origin = Number.isFinite(start) ? start : nowMs;
  const elapsed = Math.max(0, nowMs - origin);
  const raw = Math.floor(elapsed / WAVE_MS);
  return Math.min(raw, MAX_WAVES - 1);
}

function matchingRadiusKm(createdAt, nowMs = Date.now()) {
  const radius = START_RADIUS_KM + matchingWaveIndex(createdAt, nowMs) * STEP_KM;
  return Math.min(radius, MAX_RADIUS_KM);
}

/** عدد الكباتن ضمن كل نطاق من نفس لقطة المواقع المتاحة. */
function nearbyCountsByRadius(drivers) {
  const counts = {};
  const distances = (Array.isArray(drivers) ? drivers : [])
    .map((driver) => driver.distanceKm)
    .filter((distance) => Number.isFinite(distance) && distance >= 0);
  for (let radius = START_RADIUS_KM; radius <= MAX_RADIUS_KM; radius += STEP_KM) {
    counts[radius] = distances.filter((distance) => distance <= radius).length;
  }
  return counts;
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
  MAX_WAVES,
  MAX_RADIUS_KM,
  SEARCH_TIMEOUT_MS,
  LOCATION_PING_WAIT_MS,
  usesExpandingTaxiSearch,
  matchingWaveIndex,
  matchingRadiusKm,
  nearbyCountsByRadius,
  isWithinSearchTimeout,
};
