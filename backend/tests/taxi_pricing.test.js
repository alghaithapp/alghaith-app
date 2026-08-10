'use strict';
const test = require('node:test');
const assert = require('node:assert');

const pricing = require('../services/taxi_pricing_service');

test('calculateFare يحسب أجرة اقتصادية أساسية', async () => {
  const fare = await pricing.calculateFare(3, 'economic', 'one_way');
  assert.ok(fare.fare > 0, 'fare يجب أن يكون موجباً');
  assert.ok(fare.fareEconomic > 0);
  assert.ok(fare.fareSuper > 0);
  // اقتصادي ≤ عادي ≤ سوبر
  assert.ok(fare.fareEconomic <= fare.fare);
  assert.ok(fare.fare <= fare.fareSuper);
});

test('calculateFare المسافة الأطول أجرة أعلى', async () => {
  const short = await pricing.calculateFare(2, 'economic', 'one_way');
  const long = await pricing.calculateFare(8, 'economic', 'one_way');
  assert.ok(long.fare > short.fare, 'المسافة الأطول يجب أن ترفع الأجرة');
});

test('normalizeTaxiType يعيد الاقتصادي للقيم غير الصالحة', () => {
  assert.equal(pricing.normalizeTaxiType('economic'), 'economic');
  assert.equal(pricing.normalizeTaxiType('tuktuk'), 'tuktuk');
  assert.equal(pricing.normalizeTaxiType('xyz'), 'economic');
  assert.equal(pricing.normalizeTaxiType(undefined), 'economic');
});
