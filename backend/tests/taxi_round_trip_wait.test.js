'use strict';
const test = require('node:test');
const assert = require('node:assert');

const wait = require('../services/taxi_round_trip_wait_service');

test('ذهاب وعودة: خيارات الانتظار المسموحة فقط', () => {
  assert.equal(wait.normalizeRoundTripWaitMinutes(10), 10);
  assert.equal(wait.normalizeRoundTripWaitMinutes(40), 40);
  assert.equal(wait.normalizeRoundTripWaitMinutes(15), null);
  assert.equal(wait.normalizeRoundTripWaitMinutes(5), null);
});

test('ذهاب وعودة: رسوم الانتظار', () => {
  assert.equal(wait.roundTripWaitFeeSync(10), 500);
  assert.equal(wait.roundTripWaitFeeSync(20), 1000);
  assert.equal(wait.roundTripWaitFeeSync(30), 1500);
  assert.equal(wait.roundTripWaitFeeSync(40), 2000);
  assert.equal(wait.roundTripWaitFeeSync(60), 0);
});
