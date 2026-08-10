const crypto = require('crypto');

const { getNeighborhoods, updateConfig } = require('./app_config_service');
const { resolveGoogleMapsUrl } = require('../lib/maps_url_resolver');

function normalizePlaces(config) {
  const places = config?.places;
  return Array.isArray(places) ? places : [];
}

function normalizeName(value) {
  return String(value || '').trim().toLowerCase();
}

function normalizeMapsUrl(value) {
  return String(value || '').trim().toLowerCase().replace(/\/+$/, '');
}

function findDuplicatePlace(places, { name, mapsUrl }) {
  const normalizedName = normalizeName(name);
  const normalizedUrl = normalizeMapsUrl(mapsUrl);

  for (const item of places) {
    if (normalizeName(item?.name) === normalizedName) {
      return { reason: 'name', place: item };
    }

    const itemUrl = normalizeMapsUrl(item?.mapsUrl);
    if (normalizedUrl && itemUrl && normalizedUrl === itemUrl) {
      return { reason: 'url', place: item };
    }
  }

  return null;
}

function duplicateErrorMessage(duplicate) {
  const existingName = String(duplicate.place?.name || 'مكان موجود').trim();
  if (duplicate.reason === 'name') {
    return `المكان «${existingName}» مسجّل مسبقاً بنفس الاسم.`;
  }
  return `هذا الرابط مسجّل مسبقاً باسم «${existingName}».`;
}

async function listTaxiPlaces() {
  const config = await getNeighborhoods();
  const places = normalizePlaces(config);
  return {
    places,
    count: places.length,
  };
}

async function addTaxiPlaceFromMapsUrl({ mapsUrl, name }) {
  const resolved = await resolveGoogleMapsUrl(mapsUrl);
  const displayName = String(name || resolved.name || '').trim();
  if (!displayName) {
    throw new Error('تعذر استخراج اسم المكان — أدخل الاسم يدوياً.');
  }

  const config = await getNeighborhoods();
  const places = normalizePlaces(config);
  const duplicate = findDuplicatePlace(places, {
    name: displayName,
    mapsUrl,
  });
  if (duplicate) {
    const error = new Error(duplicateErrorMessage(duplicate));
    error.statusCode = 409;
    throw error;
  }

  const now = new Date().toISOString();
  const entry = {
    id: crypto.randomUUID(),
    name: displayName,
    latitude: resolved.latitude,
    longitude: resolved.longitude,
    mapsUrl: String(mapsUrl || '').trim(),
    resolvedUrl: resolved.resolvedUrl,
    updatedAt: now,
    addedAt: now,
  };

  places.push(entry);
  await updateConfig('neighborhoods', { ...config, places });
  return { place: entry, places, updated: false };
}

async function deleteTaxiPlace(id) {
  const targetId = String(id || '').trim();
  if (!targetId) {
    throw new Error('معرّف المكان مطلوب.');
  }

  const config = await getNeighborhoods();
  const places = normalizePlaces(config);
  const next = places.filter((item) => String(item?.id || '') !== targetId);
  if (next.length === places.length) {
    throw new Error('المكان غير موجود.');
  }

  await updateConfig('neighborhoods', { ...config, places: next });
  return { places: next, count: next.length };
}

// ── استخراج أماكن من منطقة عبر OpenStreetMap (Overpass API) ──

const OSM_CATEGORIES = {
  all: { regex: '^(amenity|shop|tourism|leisure|office)$', label: 'الكل' },
  education: { regex: '^(school|university|college|kindergarten|library)$', label: 'مدارس وجامعات' },
  health: { regex: '^(hospital|clinic|doctors|pharmacy|dentist)$', label: 'مستشفيات وعيادات' },
  religious: { regex: '^(place_of_worship|mosque)$', label: 'مساجد وأماكن دينية' },
  food: { regex: '^(restaurant|cafe|fast_food|bar)$', label: 'مطاعم ومقاهٍ' },
  shops: { regex: '^shops$', label: 'محلات وأسواق' },
  fuel: { regex: '^(fuel|charging_station)$', label: 'محطات وقود' },
  services: { regex: '^(police|fire_station|townhall|post_office|bank|atm)$', label: 'خدمات حكومية وبنوك' },
};

function buildOverpassQuery({ latitude, longitude, radiusKm, types }) {
  const radiusMeters = Math.max(200, Math.min(Number(radiusKm) || 5, 30) * 1000);
  const cats = Array.isArray(types) && types.length ? types : ['all'];
  const regexes = new Set();
  for (const cat of cats) {
    const entry = OSM_CATEGORIES[cat];
    if (entry) regexes.add(entry.regex);
  }
  const regex = [...regexes].join('|');

  // استعلام جامع: node + way لكل مجموعة tags ضمن دائرة.
  const blocks = [];
  if (regexes.has('^shops$')) {
    blocks.push(`node["shop"](around:${radiusMeters},${latitude},${longitude});`);
    blocks.push(`way["shop"](around:${radiusMeters},${latitude},${longitude});`);
  }
  const mainRegex = [...regexes].filter((r) => r !== '^shops$').join('|');
  if (mainRegex) {
    blocks.push(`node["amenity"~"${mainRegex}"](around:${radiusMeters},${latitude},${longitude});`);
    blocks.push(`way["amenity"~"${mainRegex}"](around:${radiusMeters},${latitude},${longitude});`);
    blocks.push(`node["tourism"~"${mainRegex}"](around:${radiusMeters},${latitude},${longitude});`);
    blocks.push(`node["leisure"~"${mainRegex}"](around:${radiusMeters},${latitude},${longitude});`);
  }
  return `[out:json][timeout:30];(${blocks.join('')});out center tags;`;
}

function extractName(tags) {
  const raw =
    tags?.name ||
    tags?.['name:ar'] ||
    tags?.brand ||
    tags?.operator ||
    '';
  const clean = String(raw || '').replace(/[\u200e\u200f]/g, '').trim();
  return clean;
}

function categoryOf(tags) {
  if (tags?.shop) return 'محل';
  if (tags?.amenity === 'school' || tags?.amenity === 'university' || tags?.amenity === 'college') return 'مدرسة/جامعة';
  if (tags?.amenity === 'hospital' || tags?.amenity === 'clinic' || tags?.amenity === 'doctors') return 'صحة';
  if (tags?.amenity === 'pharmacy') return 'صيدلية';
  if (tags?.amenity === 'mosque' || tags?.amenity === 'place_of_worship') return 'مسجد';
  if (tags?.amenity === 'restaurant' || tags?.amenity === 'fast_food') return 'مطعم';
  if (tags?.amenity === 'cafe') return 'مقهى';
  if (tags?.amenity === 'fuel') return 'محطة وقود';
  if (tags?.amenity === 'police') return 'شرطة';
  return 'أخرى';
}

const OVERPASS_ENDPOINTS = [
  'https://overpass-api.de/api/interpreter',
  'https://overpass.kumi.systems/api/interpreter',
  'https://overpass.osm.jp/api/interpreter',
];

async function extractPlacesAround({ latitude, longitude, radiusKm, types }) {
  const lat = Number(latitude);
  const lng = Number(longitude);
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
    throw new Error('إحداثيات المركز مطلوبة.');
  }
  const query = buildOverpassQuery({ latitude: lat, longitude: lng, radiusKm, types });
  const body = new URLSearchParams({ data: query }).toString();

  let lastError = null;
  for (const endpoint of OVERPASS_ENDPOINTS) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 30000);
    try {
      const response = await fetch(endpoint, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'User-Agent': 'AlGhaithAdmin/1.0 (taxi places extraction)',
        },
        body,
        signal: controller.signal,
      });
      if (!response.ok) {
        lastError = `فشل الاتصال بمصدر الخرائط (${response.status}).`;
        continue;
      }
      const payload = await response.json();
      const elements = Array.isArray(payload.elements) ? payload.elements : [];

      const seen = new Set();
      const results = [];
      for (const el of elements) {
        const name = extractName(el?.tags);
        if (!name) continue;
        const latEl = Number(el?.lat ?? el?.center?.lat);
        const lngEl = Number(el?.lon ?? el?.center?.lon);
        if (!Number.isFinite(latEl) || !Number.isFinite(lngEl)) continue;
        const key = name.toLowerCase();
        if (seen.has(key)) continue;
        seen.add(key);
        results.push({
          name,
          latitude: Number(latEl.toFixed(6)),
          longitude: Number(lngEl.toFixed(6)),
          category: categoryOf(el?.tags),
        });
      }
      results.sort((a, b) => a.name.localeCompare(b.name, 'ar'));
      return results;
    } catch (error) {
      lastError = error?.message || String(error);
    } finally {
      clearTimeout(timer);
    }
  }
  throw new Error(lastError || 'تعذر الاتصال بمصدر الخرائط.');
}

async function addTaxiPlacesBatch(entries) {
  const list = Array.isArray(entries) ? entries : [];
  const config = await getNeighborhoods();
  const places = normalizePlaces(config);
  const existingNames = new Set(places.map((p) => normalizeName(p.name)));
  const now = new Date().toISOString();
  const added = [];
  const skipped = [];
  for (const entry of list) {
    const name = String(entry?.name || '').trim();
    const lat = Number(entry?.latitude);
    const lng = Number(entry?.longitude);
    if (!name || !Number.isFinite(lat) || !Number.isFinite(lng)) {
      skipped.push({ name, reason: 'invalid' });
      continue;
    }
    if (existingNames.has(normalizeName(name))) {
      skipped.push({ name, reason: 'duplicate' });
      continue;
    }
    const item = {
      id: crypto.randomUUID(),
      name,
      latitude: Number(lat.toFixed(6)),
      longitude: Number(lng.toFixed(6)),
      mapsUrl: '',
      resolvedUrl: '',
      updatedAt: now,
      addedAt: now,
    };
    places.push(item);
    existingNames.add(normalizeName(name));
    added.push(item);
  }
  await updateConfig('neighborhoods', { ...config, places });
  return { added, skipped, count: places.length };
}

module.exports = {
  listTaxiPlaces,
  addTaxiPlaceFromMapsUrl,
  deleteTaxiPlace,
  extractPlacesAround,
  addTaxiPlacesBatch,
  OSM_CATEGORIES,
};
