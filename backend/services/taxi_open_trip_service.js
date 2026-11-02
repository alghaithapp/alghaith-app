/**
 * خدمة "الرحلة المفتوحة" (عداد) — تسعير يعمل بالمسافة + الوقت.
 *
 * النموذج الحالي:
 *   أجرة = 2,000 د.ع (بداية) + 340 د.ع لكل كم بعد أول 1.2 كم
 *          + 100 د.ع لكل دقيقة بعد تجاوز 1.2 كم
 *
 * يبدأ تجميع المسافة عند picked_up، لكن احتساب الوقت والمسافة المدفوعة
 * لا يبدأ إلا بعد قطع freeKm (1.2 كم للرحلات الجديدة).
 * الرحلات القديمة (freeKm < 1) تبقى: الوقت من بداية العداد كما كان.
 */

const OPEN_TRIP_PRICING = {
  base: 2000,
  perKm: 340,
  perMin: 100,
  freeKm: 1.2,
};

/** المسافة المجانية قبل بدء احتساب الوقت + المسافة المدفوعة. */
const METER_FREE_DISTANCE_KM = OPEN_TRIP_PRICING.freeKm;

/** رحلات قديمة: freeKm صغير → الوقت يُحسب من meterStartedAt مباشرة. */
const LEGACY_IMMEDIATE_TIME_FREE_KM = 1;

function _positiveNumber(value, fallback) {
  const n = Number(value);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

/** هل هذه رحلة مفتوحة (عداد)؟ */
function isOpenTrip(payload = {}) {
  return (
    String(payload.tripMode || '').trim() === 'open' ||
    String(payload.serviceKind || '').trim() === 'open_trip'
  );
}

/** قراءة إعدادات العداد من الحمولة مع القيم الافتراضية. */
function openTripPricing(payload = {}) {
  return {
    base: _positiveNumber(payload.base ?? payload.tripMeterBase, OPEN_TRIP_PRICING.base),
    perKm: _positiveNumber(payload.perKm ?? payload.tripPerKm, OPEN_TRIP_PRICING.perKm),
    perMin: _positiveNumber(payload.perMin ?? payload.tripPerMin, OPEN_TRIP_PRICING.perMin),
    freeKm: _positiveNumber(payload.freeKm ?? payload.tripFreeKm, OPEN_TRIP_PRICING.freeKm),
  };
}

/** عدد الدقائق المنقضية منذ وقت معيّن (بحد أدنى 0). */
function openTripMinutesSince(startedAtIso, nowMs = Date.now()) {
  const started = Date.parse(String(startedAtIso || ''));
  if (!Number.isFinite(started)) return 0;
  return Math.max(0, Math.floor((nowMs - started) / 60_000));
}

/**
 * دقائق الأجرة: بعد freeKm للرحلات الجديدة، ومن بداية العداد للقديمة.
 */
function openTripBillableMinutes(payload = {}, nowMs = Date.now()) {
  const p = openTripPricing(payload);
  const km = Math.max(Number(payload.tripDistanceKm) || 0, 0);

  if (p.freeKm < LEGACY_IMMEDIATE_TIME_FREE_KM) {
    return openTripMinutesSince(
      payload.meterChargeStartedAt || payload.meterStartedAt || payload.pickedUpAt,
      nowMs
    );
  }

  const chargeAt = payload.meterChargeStartedAt;
  if (chargeAt) return openTripMinutesSince(chargeAt, nowMs);
  if (km < p.freeKm) return 0;
  // تجاوز المسافة المجانية ولم يُثبَّت الوقت بعد (بين تحديثين).
  return 0;
}

/**
 * حساب أجرة الرحلة المفتوحة.
 * @param {number} km - المسافة المجمّعة بالكيلومتر
 * @param {number} minutes - الدقائق المنقضية القابلة للفوترة
 * @param {Object} pricing - إعدادات { base, perKm, perMin, freeKm } أو حمولة الطلب
 * @returns {number} الأجرة النهائية (لا تقل عن الحد الأدنى)
 */
function computeOpenTripFare({ km = 0, minutes = 0, pricing = OPEN_TRIP_PRICING } = {}) {
  const p = openTripPricing(pricing || {});
  const distance = Math.max(Number(km) || 0, 0);
  const time = Math.max(Number(minutes) || 0, 0);
  const chargeableDistance = Math.max(distance - p.freeKm, 0);
  return Math.max(
    Math.round(p.base + p.perKm * chargeableDistance + p.perMin * time),
    p.base
  );
}

/**
 * أجرة الإكمال النهائية: نفس حساب العداد ثم تقريب للأقرب بخطوة طلب التكسي (افتراضي 250).
 * لا يُستخدم أثناء عرض العداد الحي — فقط عند إنهاء الرحلة.
 */
function finalizeOpenTripFare({
  km = 0,
  minutes = 0,
  pricing = OPEN_TRIP_PRICING,
  roundingStep = 250,
} = {}) {
  const { roundFareToNearestStep } = require('./taxi_pricing_service');
  const raw = computeOpenTripFare({ km, minutes, pricing });
  const step = Number(roundingStep);
  return roundFareToNearestStep(raw, Number.isFinite(step) && step > 0 ? step : 250);
}

/** مسافة هافرسين بين نقطتين بالكيلومتر. */
function haversineKm(lat1, lng1, lat2, lng2) {
  const R = 6371;
  const toRad = (deg) => (deg * Math.PI) / 180;
  const dLat = toRad(Number(lat2) - Number(lat1));
  const dLng = toRad(Number(lng2) - Number(lng1));
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(Number(lat1))) * Math.cos(toRad(Number(lat2))) * Math.sin(dLng / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/**
 * تجميع مسافة العداد من تحديث موقع جديد.
 * @param {Object} payload - request_payload الحالي
 * @param {number} lat - خط عرض جديد
 * @param {number} lng - خط طول جديد
 * @returns {Object} الحمولة بعد التحديث { tripDistanceKm, tripLastLat, tripLastLng, meterFare }
 */
function accumulateOpenTripMeter(payload = {}, lat, lng) {
  // لا تُجمَّع المسافة قبل بدء العداد (صعد زبون).
  if (!payload.meterStartedAt) return { ...payload };

  const next = { ...payload };
  const pricing = openTripPricing(payload);
  const currentKm = Number(payload.tripDistanceKm) || 0;
  const prevLat = Number(payload.tripLastLat);
  const prevLng = Number(payload.tripLastLng);
  const newLat = Number(lat);
  const newLng = Number(lng);
  if (!newLat || !newLng) return next;

  let km = currentKm;
  if (prevLat && prevLng && Math.abs(prevLat - newLat) > 0.0000001) {
    km += haversineKm(prevLat, prevLng, newLat, newLng);
  }
  next.tripDistanceKm = Math.round(km * 1000) / 1000;
  next.tripLastLat = newLat;
  next.tripLastLng = newLng;

  // بعد تجاوز المسافة المجانية: ابدأ عدّ الوقت (للرحلات الجديدة).
  if (
    next.tripDistanceKm >= pricing.freeKm &&
    !next.meterChargeStartedAt
  ) {
    next.meterChargeStartedAt = new Date().toISOString();
  }

  const minutes = openTripBillableMinutes(next);
  next.meterFare = computeOpenTripFare({
    km: next.tripDistanceKm,
    minutes,
    pricing,
  });
  return next;
}

module.exports = {
  OPEN_TRIP_PRICING,
  METER_FREE_DISTANCE_KM,
  isOpenTrip,
  openTripPricing,
  openTripMinutesSince,
  openTripBillableMinutes,
  computeOpenTripFare,
  finalizeOpenTripFare,
  haversineKm,
  accumulateOpenTripMeter,
};
