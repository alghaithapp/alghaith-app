/**
 * Taxi Pricing Service
 *
 * الأسعار تُقرأ من app_configs (قابلة للتعديل بدون تحديث).
 * القيم الافتراضية:
 *   تكتك: حتى 2 كم = 1,000 د.ع، ثم +250 لكل كم إضافي
 *   واز: حتى 2 كم = 1,500 د.ع، ثم +300 لكل كم إضافي
 *   تكسي اقتصادي (يومية / نفس المحافظة): حتى 1.5 كم = 2,000 د.ع، ثم +500 لكل كم حتى 15 كم
 *   بعد 15 كم: +400 د.ع لكل كم إضافي، بدون سقف أعلى
 *   تكسي اقتصادي (محافظات): 300 د.ع لكل كم، بحد أدنى وطني
 *   ذهاب 28,000 د.ع وذهاب وعودة 45,000 د.ع (العودة = 60٪ من الذهاب)
 */

const { getTaxiPricing } = require('./app_config_service');
const { shouldUseInterGovernorateRate } = require('../lib/iraq_governorate');

const ECONOMIC_ONLY_DISTANCE_KM = 10;

const _DEFAULTS = {
  tuktuk: { base: 1000, extraKm: 250, min: 1000 },
  wazz: { base: 1500, extraKm: 300, min: 1500 },
  economic: { base: 2000, extraKm: 500, min: 2000, includedKm: 1.5 },
  includedKm: 2.0,
  longDistanceThresholdKm: 15.0,
  longDistanceExtraKm: 400,
  roundingStep: 250,
  interGovernorateKmRate: 300,
  interGovernorateMinKm: 50,
  interGovernorateReturnRate: 0.6,
  interGovernorateMinOneWayFare: 28000,
  interGovernorateMinRoundTripFare: 45000,
};

async function _loadPricing() {
  try {
    return await getTaxiPricing();
  } catch (error) {
    const msg = String(error?.message || '');
    console.error('taxi_pricing_service: fallback to defaults:', msg.substring(0, 120));
    return { ..._DEFAULTS };
  }
}

async function _pricing() {
  return await _loadPricing();
}

function normalizeTaxiType(value) {
  const type = String(value || 'economic').trim().toLowerCase();
  if (type === 'tuktuk' || type === 'tuk_tuk') return 'tuktuk';
  if (type === 'wazz') return 'wazz';
  if (type === 'super') return 'economic';
  return type in { tuktuk:1, wazz:1, economic:1 } ? type : 'economic';
}

function isEconomicOnlyDistance(distanceKm) {
  const distance = Number(distanceKm);
  return Number.isFinite(distance) && distance > ECONOMIC_ONLY_DISTANCE_KM;
}

async function fareForType(distanceKm, taxiType, options = {}) {
  const pricing = await _pricing();
  const type = normalizeTaxiType(taxiType);
  const roundingStep = Number(pricing.roundingStep) || 250;
  const safeDistance = Number.isFinite(distanceKm) && distanceKm > 0 ? distanceKm : 0;

  if (options.interGovernorate && type === 'economic') {
    const rate = Number(pricing.interGovernorateKmRate) || 300;
    const minOneWay = Number(pricing.interGovernorateMinOneWayFare) || 28000;
    const raw = Math.round(safeDistance * rate);
    return roundFareToNearestStep(Math.max(raw, minOneWay), roundingStep);
  }

  const config = pricing[type] || { base: 2000, extraKm: 500, min: 2000, includedKm: 1.5 };
  const { base, extraKm, min } = config;
  const includedKm = Number(config.includedKm ?? pricing.includedKm) || 2.0;
  const longDistanceThresholdKm = Math.max(
    Number(pricing.longDistanceThresholdKm) || 15,
    includedKm,
  );
  const longDistanceExtraKm = Number(pricing.longDistanceExtraKm) || 400;

  const regularDistance = Math.max(
    Math.min(safeDistance, longDistanceThresholdKm) - includedKm,
    0,
  );
  const longDistance = Math.max(safeDistance - longDistanceThresholdKm, 0);
  const raw =
    base +
    Math.round(regularDistance * extraKm) +
    Math.round(longDistance * longDistanceExtraKm);
  const bounded = Math.max(raw, min);
  return roundFareToNearestStep(bounded, roundingStep);
}

function roundFareToNearestStep(raw, step = 250) {
  const safe = Math.max(0, Math.round(Number(raw) || 0));
  if (safe <= 0) return step;
  return Math.round(safe / step) * step;
}

async function isInterGovernorateTrip(oneWayDistanceKm, options = {}) {
  const pricing = await _pricing();
  const minKm = Number(options.minKm ?? pricing.interGovernorateMinKm) || 50;
  return shouldUseInterGovernorateRate({
    oneWayDistanceKm,
    pickupAddress: options.pickupAddress,
    dropoffAddress: options.dropoffAddress,
    pickupLat: options.pickupLat,
    pickupLng: options.pickupLng,
    dropoffLat: options.dropoffLat,
    dropoffLng: options.dropoffLng,
    minKm,
  });
}

function applyInterGovernorateRoundTrip(oneWayFare, returnRate, roundingStep, minRoundTripFare) {
  const outbound = Math.max(0, Math.round(Number(oneWayFare) || 0));
  const rate = Number.isFinite(Number(returnRate)) ? Number(returnRate) : 0.6;
  const total = Math.round(outbound * (1 + rate));
  const minRound = Number(minRoundTripFare) || 45000;
  return roundFareToNearestStep(Math.max(total, minRound), roundingStep);
}

async function calculateFare(distanceKm, taxiType = 'economic', tripType = 'one_way', options = {}) {
  const type = normalizeTaxiType(taxiType);
  const interGovernorate = await isInterGovernorateTrip(distanceKm, options);
  const isRoundTrip = tripType === 'round_trip';
  const fareOpts = { interGovernorate };

  if (interGovernorate && isRoundTrip) {
    const pricing = await _pricing();
    const roundingStep = Number(pricing.roundingStep) || 250;
    const returnRate = Number.isFinite(Number(pricing.interGovernorateReturnRate))
      ? Number(pricing.interGovernorateReturnRate)
      : 0.6;
    const minRound = Number(pricing.interGovernorateMinRoundTripFare) || 45000;
    const oneWay = await fareForType(distanceKm, type, fareOpts);
    const oneWayEconomic = await fareForType(distanceKm, 'economic', fareOpts);
    const fare = applyInterGovernorateRoundTrip(oneWay, returnRate, roundingStep, minRound);
    const fareEconomic = applyInterGovernorateRoundTrip(
      oneWayEconomic,
      returnRate,
      roundingStep,
      minRound,
    );
    return { fareEconomic, fareSuper: fare, fare, interGovernorate };
  }

  const effectiveDistance = isRoundTrip ? distanceKm * 2 : distanceKm;
  const fare = await fareForType(effectiveDistance, type, fareOpts);
  const fareEconomic = await fareForType(effectiveDistance, 'economic', fareOpts);
  return { fareEconomic, fareSuper: fare, fare, interGovernorate };
}

module.exports = {
  calculateFare,
  normalizeTaxiType,
  isEconomicOnlyDistance,
  isInterGovernorateTrip,
  fareForType,
  roundFareToNearestStep,
};
