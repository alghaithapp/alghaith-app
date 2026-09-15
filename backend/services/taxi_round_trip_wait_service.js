/**
 * انتظار الزبون في رحلة ذهاب وعودة (في الوجهة قبل العودة).
 * أول 5 دقائق مجانية — الخيارات المدفوعة فقط:
 *   10 د → 500، 20 د → 1000، 30 د → 1500، 40 د → 2000 د.ع
 */

const ROUND_TRIP_WAIT_OPTIONS = Object.freeze([
  { minutes: 10, extraFare: 500 },
  { minutes: 20, extraFare: 1000 },
  { minutes: 30, extraFare: 1500 },
  { minutes: 40, extraFare: 2000 },
]);

const ALLOWED_MINUTES = ROUND_TRIP_WAIT_OPTIONS.map((row) => row.minutes);
const FREE_GRACE_MINUTES = 5;

function normalizeRoundTripWaitMinutes(value) {
  const minutes = Number(value);
  if (!Number.isFinite(minutes) || minutes <= 0) return null;
  return ALLOWED_MINUTES.includes(minutes) ? minutes : null;
}

function roundTripWaitFeeSync(minutes) {
  const normalized = normalizeRoundTripWaitMinutes(minutes);
  if (!normalized) return 0;
  const match = ROUND_TRIP_WAIT_OPTIONS.find((row) => row.minutes === normalized);
  return match ? match.extraFare : 0;
}

module.exports = {
  ROUND_TRIP_WAIT_OPTIONS,
  ALLOWED_MINUTES,
  FREE_GRACE_MINUTES,
  normalizeRoundTripWaitMinutes,
  roundTripWaitFeeSync,
};
