/**
 * Taxi Matching Service
 *
 * يبحث عن سائق بديل بعد رفض السائق الحالي.
 * للتكسي الاقتصادي وستاركس 11: يستخدم نطاق البحث المتوسّع (1 كم ثم +1 كل 30 ث).
 * لباقي الأنواع: 5km → 10km → all
 */

const { getNearbyDrivers } = require('../supabase_repo/taxi');
const {
  usesExpandingTaxiSearch,
  matchingRadiusKm,
} = require('../lib/expanding_search_radius');

/**
 * البحث عن أول سائق متاح بعد الرفض
 *
 * @param {string} requestId - معرف الطلب
 * @param {number} pickupLat - خط عرض موقع الالتقاط
 * @param {number} pickupLng - خط طول موقع الالتقاط
 * @param {string} taxiType - نوع التكسي
 * @param {string[]} rejectedByDrivers - قائمة السائقين الذين رفضوا
 * @param {string|Date} [createdAt] - وقت إنشاء الطلب لحساب النطاق المتوسّع
 * @returns {Promise<{ driverPhone: string|null, distanceKm: number|null }>}
 */
async function findNextAvailableDriver(
  requestId,
  pickupLat,
  pickupLng,
  taxiType,
  rejectedByDrivers = [],
  createdAt = null,
) {
  const excludeDrivers = rejectedByDrivers.filter(Boolean);

  const radiusSteps = usesExpandingTaxiSearch(taxiType)
    ? [matchingRadiusKm(createdAt || Date.now())]
    : [5, 10, 99999];

  for (const radiusKm of radiusSteps) {
    const drivers = await getNearbyDrivers(
      pickupLat,
      pickupLng,
      taxiType,
      excludeDrivers,
      radiusKm,
    );

    if (Array.isArray(drivers) && drivers.length > 0) {
      const best = drivers[0];
      return {
        driverPhone: best.phone || best.driverPhone,
        distanceKm: best.distanceKm,
      };
    }
  }

  return { driverPhone: null, distanceKm: null };
}

module.exports = { findNextAvailableDriver };
