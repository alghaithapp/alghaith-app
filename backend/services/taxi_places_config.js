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

module.exports = {
  listTaxiPlaces,
  addTaxiPlaceFromMapsUrl,
  deleteTaxiPlace,
  findDuplicatePlace,
  duplicateErrorMessage,
};
