'use strict';
const test = require('node:test');
const assert = require('node:assert');

const {
  usesExpandingTaxiSearch,
  matchingWaveIndex,
  matchingRadiusKm,
  nearbyCountsByRadius,
  isWithinSearchTimeout,
  MAX_WAVES,
  MAX_RADIUS_KM,
} = require('../lib/expanding_search_radius');

test('البحث المتوسّع للاقتصادي وستاركس 11 فقط', () => {
  assert.equal(usesExpandingTaxiSearch('economic'), true);
  assert.equal(usesExpandingTaxiSearch('starx11'), true);
  assert.equal(usesExpandingTaxiSearch('tuktuk'), false);
  assert.equal(usesExpandingTaxiSearch('wazz'), false);
});

test('أول 15 ثانية = 2 كم ثم +2 كم كل 15 ثانية حتى 10 كم', () => {
  const createdAt = '2026-08-28T15:00:00.000Z';
  const t0 = Date.parse(createdAt);
  assert.equal(MAX_WAVES, 10);
  assert.equal(MAX_RADIUS_KM, 10);
  assert.equal(matchingWaveIndex(createdAt, t0), 0);
  assert.equal(matchingRadiusKm(createdAt, t0), 2);
  assert.equal(matchingRadiusKm(createdAt, t0 + 14_999), 2);
  assert.equal(matchingRadiusKm(createdAt, t0 + 15_000), 4);
  assert.equal(matchingRadiusKm(createdAt, t0 + 30_000), 6);
  assert.equal(matchingRadiusKm(createdAt, t0 + 60_000), 10);
  assert.equal(matchingWaveIndex(createdAt, t0 + 600_000), 9);
  assert.equal(matchingRadiusKm(createdAt, t0 + 600_000), 10);
});

test('مهلة البحث 5 دقائق', () => {
  const createdAt = '2026-08-28T15:00:00.000Z';
  const t0 = Date.parse(createdAt);
  assert.equal(isWithinSearchTimeout(createdAt, t0 + 299_000), true);
  assert.equal(isWithinSearchTimeout(createdAt, t0 + 300_000), false);
});

test('عدد الكباتن يطابق النطاق الحالي من نفس لقطة المواقع', () => {
  const distances = [0.5, 1.9, 2.5, 3.7, 5.2, 7.9, 9.5, 11];
  const drivers = distances.map((distanceKm) => ({ distanceKm }));
  const counts = nearbyCountsByRadius(drivers);
  assert.deepEqual(counts, { 2: 2, 4: 4, 6: 5, 8: 6, 10: 7 });
  const start = '2026-12-20T12:00:00.000Z';
  const now = Date.parse(start);
  assert.equal(counts[matchingRadiusKm(start, now)], 2);
  assert.equal(counts[matchingRadiusKm(start, now + 15000)], 4);
  assert.equal(counts[matchingRadiusKm(start, now + 60000)], 7);
  assert.deepEqual(nearbyCountsByRadius([{ distanceKm: 1 }]), { 2: 1, 4: 1, 6: 1, 8: 1, 10: 1 });
});
