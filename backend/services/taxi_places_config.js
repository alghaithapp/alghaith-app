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
  const now = new Date().toISOString();
  const normalized = normalizeName(displayName);
  const existingIndex = places.findIndex(
    (item) => normalizeName(item?.name) === normalized,
  );

  const entry = {
    id:
      existingIndex >= 0 && places[existingIndex]?.id
        ? places[existingIndex].id
        : crypto.randomUUID(),
    name: displayName,
    latitude: resolved.latitude,
    longitude: resolved.longitude,
    mapsUrl: String(mapsUrl || '').trim(),
    resolvedUrl: resolved.resolvedUrl,
    updatedAt: now,
    addedAt: existingIndex >= 0 ? places[existingIndex]?.addedAt || now : now,
  };

  if (existingIndex >= 0) {
    places[existingIndex] = { ...places[existingIndex], ...entry };
  } else {
    places.push(entry);
  }

  await updateConfig('neighborhoods', { ...config, places });
  return { place: entry, places, updated: existingIndex >= 0 };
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
};
