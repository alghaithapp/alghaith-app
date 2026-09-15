#!/usr/bin/env node
/**
 * تصدير كل الأماكن المسجّلة في خدمة طلب التكسي إلى ملف JSON واحد.
 *
 * التشغيل من backend/:
 *   node scripts/export_taxi_places_all.js
 *   node scripts/export_taxi_places_all.js --out ../exports/taxi-places-all.json
 */
const fs = require('fs');
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });

const { listTaxiPlaces } = require('../services/taxi_places_config');

function parseOutArg() {
  const idx = process.argv.indexOf('--out');
  if (idx >= 0 && process.argv[idx + 1]) {
    return path.resolve(process.cwd(), process.argv[idx + 1]);
  }
  return path.resolve(__dirname, '..', '..', 'exports', 'taxi-places-all.json');
}

function simplifyPlace(place) {
  return {
    id: place.id,
    name: place.name,
    latitude: place.latitude,
    longitude: place.longitude,
    serviceAreaId: place.serviceAreaId,
    serviceAreaNameAr: place.serviceAreaNameAr,
    kind: place.kind,
    subtitle: place.subtitle || null,
    quickPick: place.quickPick === true,
    enabled: place.enabled !== false,
    mapsUrl: place.mapsUrl || '',
    resolvedUrl: place.resolvedUrl || '',
    origin: place.origin || '',
    addedAt: place.addedAt || null,
    updatedAt: place.updatedAt || null,
  };
}

async function main() {
  const outPath = parseOutArg();
  const data = await listTaxiPlaces();
  const places = (data.places || []).map(simplifyPlace);

  const payload = {
    exportedAt: new Date().toISOString(),
    source: 'alghaith-app taxi service catalog (app_configs.neighborhoods)',
    schemaVersion: data.schemaVersion,
    configUpdatedAt: data.updatedAt,
    serviceAreas: data.serviceAreas || [],
    count: places.length,
    enabledCount: places.filter((p) => p.enabled).length,
    places,
  };

  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  fs.writeFileSync(outPath, `${JSON.stringify(payload, null, 2)}\n`, 'utf8');

  console.log(`Exported ${places.length} places -> ${outPath}`);
}

main().catch((error) => {
  console.error('Fatal:', error?.message || error);
  process.exit(1);
});
