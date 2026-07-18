#!/usr/bin/env node
/**
 * إضافة مكان تكسي من رابط Google Maps إلى taxi_extra_places.dart
 *
 * الاستخدام:
 *   node scripts/add_taxi_place_from_maps.mjs "https://maps.app.goo.gl/..."
 *   node scripts/add_taxi_place_from_maps.mjs "https://maps.app.goo.gl/..." "اسم مخصص"
 */

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
const targetFile = path.join(root, 'lib', 'core', 'data', 'taxi_extra_places.dart');

const inputUrl = process.argv[2];
const nameOverride = process.argv[3]?.trim();

if (!inputUrl) {
  console.error('الاستخدام: node scripts/add_taxi_place_from_maps.mjs "<رابط_Google_Maps>" ["اسم اختياري"]');
  process.exit(1);
}

function decodeNameFromUrl(url) {
  const placeMatch = url.match(/\/maps\/place\/([^/@]+)/i);
  if (!placeMatch) return '';
  return decodeURIComponent(placeMatch[1].replace(/\+/g, ' '))
    .replace(/\u200e|\u200f/g, '')
    .trim();
}

function coordsFromUrl(url) {
  const precise = url.match(/!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)/);
  if (precise) {
    return { lat: Number(precise[1]), lng: Number(precise[2]) };
  }
  const atMatch = url.match(/@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)/);
  if (atMatch) {
    return { lat: Number(atMatch[1]), lng: Number(atMatch[2]) };
  }
  return null;
}

async function resolveFinalUrl(url) {
  const res = await fetch(url, { redirect: 'follow' });
  return res.url;
}

function escapeDartString(value) {
  return value.replace(/\\/g, '\\\\').replace(/'/g, "\\'");
}

function buildEntry(name, lat, lng) {
  return `  SuwayraPlace(\n    name: '${escapeDartString(name)}',\n    latitude: ${lat},\n    longitude: ${lng},\n  ),`;
}

function appendToDartFile(entry, name) {
  const source = fs.readFileSync(targetFile, 'utf8');
  if (source.includes(`name: '${escapeDartString(name)}'`)) {
    console.log(`⏭️  "${name}" موجود مسبقاً — لم يُضف شيء.`);
    return false;
  }

  const updated = source.replace(
    /const List<SuwayraPlace> taxiExtraPlaces = \[\n/,
    `const List<SuwayraPlace> taxiExtraPlaces = [\n${entry}\n`,
  );

  if (updated === source) {
    throw new Error('تعذر تحديث taxi_extra_places.dart — تحقق من بنية الملف.');
  }

  fs.writeFileSync(targetFile, updated, 'utf8');
  return true;
}

try {
  const finalUrl = await resolveFinalUrl(inputUrl);
  const coords = coordsFromUrl(finalUrl);
  if (!coords) {
    throw new Error('تعذر استخراج الإحداثيات من الرابط.');
  }

  const name = nameOverride || decodeNameFromUrl(finalUrl);
  if (!name) {
    throw new Error('تعذر استخراج اسم المكان — مرّر الاسم كمعامل ثانٍ.');
  }

  const entry = buildEntry(name, coords.lat, coords.lng);
  console.log('✅ المكان:');
  console.log(`   الاسم: ${name}`);
  console.log(`   lat: ${coords.lat}, lng: ${coords.lng}`);
  console.log('\n📝 السطر:');
  console.log(entry);

  if (appendToDartFile(entry, name)) {
    console.log(`\n✔️  تمت الإضافة إلى ${path.relative(root, targetFile)}`);
  }
} catch (error) {
  console.error(`❌ ${error.message || error}`);
  process.exit(1);
}
