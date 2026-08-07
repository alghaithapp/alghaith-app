/**
 * Taxi Pricing Service
 *
 * الأسعار تُقرأ من app_configs (قابلة للتعديل بدون تحديث).
 * القيم الافتراضية:
 *   تكتك: حتى 2 كم = 1,000 د.ع، ثم +250 لكل كم إضافي
 *   واز: حتى 2 كم = 1,500 د.ع، ثم +300 لكل كم إضافي
 *   تكسي اقتصادي: حتى 1.5 كم = 2,000 د.ع، ثم +500 لكل كم حتى 15 كم
 *   بعد 15 كم: +400 د.ع لكل كم إضافي، بدون سقف أعلى
 */

const { getTaxiPricing } = require('./app_config_service');

const ECONOMIC_ONLY_DISTANCE_KM = 10;

let _cachedPricing = null;
let _cachePromise = null;

const _DEFAULTS = {
  tuktuk: { base: 1000, extraKm: 250, min: 1000 },
  wazz: { base: 1500, extraKm: 300, min: 1500 },
  economic: { base: 2000, extraKm: 500, min: 2000, includedKm: 1.5 },
  includedKm: 2.0,
  longDistanceThresholdKm: 15.0,
  longDistanceExtraKm: 400,
  roundingStep: 250,
};

async function _loadPricing() {
  try {
    const cp = await getTaxiPricing();
    _cachedPricing = cp;
    return cp;
  } catch (error) {
    const msg = String(error?.message || '');
    console.error('taxi_pricing_service: fallback to defaults:', msg.substring(0, 120));
    _cachedPricing = { ..._DEFAULTS };
    return _cachedPricing;
  }
}

async function _pricing() {
  if (_cachedPricing) return _cachedPricing;
  if (!_cachePromise) _cachePromise = _loadPricing();
  return await _cachePromise;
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

async function fareForType(distanceKm, taxiType) {
  const pricing = await _pricing();
  const type = normalizeTaxiType(taxiType);
  const config = pricing[type] || { base: 2000, extraKm: 500, min: 2000, includedKm: 1.5 };
  const { base, extraKm, min } = config;
  const includedKm = Number(config.includedKm ?? pricing.includedKm) || 2.0;
  const longDistanceThresholdKm = Math.max(
    Number(pricing.longDistanceThresholdKm) || 15,
    includedKm,
  );
  const longDistanceExtraKm = Number(pricing.longDistanceExtraKm) || 400;
  const roundingStep = Number(pricing.roundingStep) || 250;

  const safeDistance = Number.isFinite(distanceKm) && distanceKm > 0 ? distanceKm : 0;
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

async function calculateFare(distanceKm, taxiType = 'economic', tripType = 'one_way') {
  const type = normalizeTaxiType(taxiType);
  const effectiveDistance = tripType === 'round_trip' ? distanceKm * 2 : distanceKm;
  const fare = await fareForType(effectiveDistance, type);
  const fareEconomic = await fareForType(effectiveDistance, 'economic');
  return { fareEconomic, fareSuper: fare, fare };
}

module.exports = {
  calculateFare,
  normalizeTaxiType,
  isEconomicOnlyDistance,
  fareForType,
  roundFareToNearestStep,
};
