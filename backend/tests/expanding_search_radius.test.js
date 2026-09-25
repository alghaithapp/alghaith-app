'use strict';
const test = require('node:test');
const assert = require('node:assert');

const {
  usesExpandingTaxiSearch,
  matchingWaveIndex,
  matchingRadiusKm,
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

test('أول 15 ثانية = 1 كم ثم +1 كم كل 15 ثانية حتى 10 موجات', () => {
  const createdAt = '2026-08-28T15:00:00.000Z';
  const t0 = Date.parse(createdAt);
  assert.equal(MAX_WAVES, 10);
  assert.equal(MAX_RADIUS_KM, 10);
  assert.equal(matchingWaveIndex(createdAt, t0), 0);
  assert.equal(matchingRadiusKm(createdAt, t0), 1);
  assert.equal(matchingRadiusKm(createdAt, t0 + 14_999), 1);
  assert.equal(matchingRadiusKm(createdAt, t0 + 15_000), 2);
  assert.equal(matchingRadiusKm(createdAt, t0 + 30_000), 3);
  assert.equal(matchingRadiusKm(createdAt, t0 + 135_000), 10);
  assert.equal(matchingWaveIndex(createdAt, t0 + 600_000), 9);
  assert.equal(matchingRadiusKm(createdAt, t0 + 600_000), 10);
});

test('مهلة البحث 5 دقائق', () => {
  const createdAt = '2026-08-28T15:00:00.000Z';
  const t0 = Date.parse(createdAt);
  assert.equal(isWithinSearchTimeout(createdAt, t0 + 299_000), true);
  assert.equal(isWithinSearchTimeout(createdAt, t0 + 300_000), false);
});
