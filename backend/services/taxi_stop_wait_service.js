/**
 * رسوم الانتظار عند نقطة التوقف في رحلة تكسي.
 *
 * 15 دقيقة = 500 د.ع
 * 30 دقيقة = 1,000 د.ع
 * كل ساعة (1–5) = 4,000 د.ع للساعة
 */

const STOP_WAIT_OPTIONS = Object.freeze([
  { minutes: 15, extraFare: 500 },
  { minutes: 30, extraFare: 1000 },
  { minutes: 60, extraFare: 4000 },
  { minutes: 120, extraFare: 8000 },
  { minutes: 180, extraFare: 12000 },
  { minutes: 240, extraFare: 16000 },
  { minutes: 300, extraFare: 20000 },
]);

function normalizeStopWaitMinutes(value) {
  const minutes = Number(value);
  if (!Number.isFinite(minutes) || minutes <= 0) return null;
  const match = STOP_WAIT_OPTIONS.find((option) => option.minutes === minutes);
  return match ? match.minutes : null;
}

function stopWaitFee(minutes) {
  const normalized = normalizeStopWaitMinutes(minutes);
  if (!normalized) return 0;
  const match = STOP_WAIT_OPTIONS.find((option) => option.minutes === normalized);
  return match ? match.extraFare : 0;
}

module.exports = {
  STOP_WAIT_OPTIONS,
  normalizeStopWaitMinutes,
  stopWaitFee,
};
