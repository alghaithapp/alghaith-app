const test = require('node:test');
const assert = require('node:assert/strict');
const { canTrackDriverLocation } = require('../services/taxi_trip_service');

test('captain location remains trackable in every active taxi phase', () => {
  for (const status of [
    'accepted', 'on_way', 'arrived', 'picked_up', 'in_progress',
    'cancel_requested', 'return_waiting', 'return_on_way', 'return_arrived',
  ]) {
    assert.equal(canTrackDriverLocation(status), true, status);
  }
  for (const status of ['pending', 'completed', 'cancelled', '']) {
    assert.equal(canTrackDriverLocation(status), false, status);
  }
});
