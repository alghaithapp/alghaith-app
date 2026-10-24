/**
 * مسافة طريق عبر Mapbox Directions (بدون هندسة المسار).
 * للاستخدام في إشعارات الكابتن وغيرها حيث نحتاج الرقم فقط.
 */

const mapboxAccessToken = String(process.env.MAPBOX_ACCESS_TOKEN || '').trim();

function haversineKm(lat1, lng1, lat2, lng2) {
  const R = 6371;
  const toRad = (deg) => (deg * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/**
 * يجلب مسار القيادة الأول من Mapbox Directions.
 * @returns {Promise<object|null>} كائن route أو null.
 */
async function _fetchDrivingRoute(origin, destination, timeoutMs) {
  const oLat = Number(origin?.lat ?? origin?.latitude);
  const oLng = Number(origin?.lng ?? origin?.longitude);
  const dLat = Number(destination?.lat ?? destination?.latitude);
  const dLng = Number(destination?.lng ?? destination?.longitude);
  if (!(oLat && oLng && dLat && dLng)) return null;
  if (!mapboxAccessToken) return null;

  const coordinates = `${oLng},${oLat};${dLng},${dLat}`;
  const params = new URLSearchParams({
    alternatives: 'false',
    overview: 'false',
    language: 'ar',
    continue_straight: 'false',
    access_token: mapboxAccessToken,
  });

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const response = await fetch(
      `https://api.mapbox.com/directions/v5/mapbox/driving/${coordinates}?${params}`,
      { signal: controller.signal },
    );
    if (!response.ok) return null;
    const payload = await response.json();
    return payload?.routes?.[0] ?? null;
  } catch (_) {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

/**
 * @returns {Promise<number|null>} مسافة الطريق بالكيلومتر، أو null عند الفشل.
 */
async function roadDistanceKm(origin, destination, { timeoutMs = 2500 } = {}) {
  const route = await _fetchDrivingRoute(origin, destination, timeoutMs);
  const meters = Number(route?.distance);
  if (!Number.isFinite(meters) || meters <= 0) return null;
  return meters / 1000;
}

/**
 * مسافة الطريق + زمن القيادة الحقيقي من Mapbox.
 * @returns {Promise<{distanceKm:number, durationSeconds:number}|null>} أو null عند الفشل.
 */
async function roadRouteMetrics(origin, destination, { timeoutMs = 2500 } = {}) {
  const route = await _fetchDrivingRoute(origin, destination, timeoutMs);
  const meters = Number(route?.distance);
  const seconds = Number(route?.duration);
  if (!Number.isFinite(meters) || meters <= 0) return null;
  if (!Number.isFinite(seconds) || seconds <= 0) return null;
  return { distanceKm: meters / 1000, durationSeconds: seconds };
}

/**
 * مسافات الطريق لمجموعة منشآت إلى وجهة واحدة عبر Mapbox Directions Matrix.
 * نداء واحد لكل 24 منشأ (حد Matrix = 25 إحداثية).
 * @returns {Promise<Array<number|null>|null>} كم لكل منشأ بنفس الترتيب، أو null عند فشل الخدمة.
 */
async function roadDistancesKmBatch(origins, destination, { timeoutMs = 4000 } = {}) {
  const dLat = Number(destination?.lat ?? destination?.latitude);
  const dLng = Number(destination?.lng ?? destination?.longitude);
  if (!(dLat && dLng) || !mapboxAccessToken) return null;

  const indexed = (origins || [])
    .map((o, i) => ({
      i,
      lat: Number(o?.lat ?? o?.latitude ?? o?.currentLat ?? 0),
      lng: Number(o?.lng ?? o?.longitude ?? o?.currentLng ?? 0),
    }))
    .filter((p) => p.lat && p.lng);
  if (!indexed.length) return null;

  const results = new Array((origins || []).length).fill(null);
  const CHUNK = 24;
  const chunks = [];
  for (let i = 0; i < indexed.length; i += CHUNK) {
    chunks.push(indexed.slice(i, i + CHUNK));
  }

  await Promise.all(
    chunks.map(async (slice) => {
      const coords = [...slice.map((p) => `${p.lng},${p.lat}`), `${dLng},${dLat}`].join(';');
      const sources = slice.map((_, i) => i).join(';');
      const params = new URLSearchParams({
        sources,
        destinations: String(slice.length),
        annotations: 'distance',
        access_token: mapboxAccessToken,
      });
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), timeoutMs);
      try {
        const response = await fetch(
          `https://api.mapbox.com/directions-matrix/v1/mapbox/driving/${coords}?${params}`,
          { signal: controller.signal },
        );
        if (!response.ok) return;
        const payload = await response.json();
        const row = payload?.distances;
        if (!Array.isArray(row)) return;
        for (let i = 0; i < slice.length; i++) {
          const meters = Number(row?.[i]?.[0]);
          if (Number.isFinite(meters) && meters >= 0) {
            results[slice[i].i] = meters / 1000;
          }
        }
      } catch (_) {
        // فشل الجزء — تبقى قيمه null
      } finally {
        clearTimeout(timer);
      }
    }),
  );
  return results;
}

/** نص عربي لمسافة الطريق بين الكابتن ونقطة الانطلاق. */
function formatDriverAwayRoadAr(km) {
  const value = Number(km);
  if (!Number.isFinite(value) || value < 0) return '';
  if (value < 0.05) return 'الزبون بجانبك تقريباً';
  if (value < 1) {
    const meters = Math.max(50, Math.round(value * 1000));
    return `يبعد عنك ${meters} م (طريق)`;
  }
  const label =
    value < 10 ? `${value.toFixed(1)} كم` : `${Math.round(value)} كم`;
  return `يبعد عنك ${label} (طريق)`;
}

module.exports = {
  haversineKm,
  roadDistanceKm,
  roadRouteMetrics,
  roadDistancesKmBatch,
  formatDriverAwayRoadAr,
};
