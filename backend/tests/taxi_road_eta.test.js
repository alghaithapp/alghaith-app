const test = require('node:test');
const assert = require('node:assert/strict');
const {
  attachLiveEtaToClientRequest,
  computeLiveEtaRoad,
  _roadEtaCache,
} = require('../services/taxi_trip_service');

test('cached road ETA is preferred over aerial estimate', () => {
  const base = {
    id: 'req-1',
    statusKey: 'accepted',
    driverLat: 33.3,
    driverLng: 44.4,
    pickupLat: 33.31,
    pickupLng: 44.41,
  };
  const key = 'req-1:accepted:33.3100,44.4100';
  _roadEtaCache.set(key, {
    etaSeconds: 540,
    distanceKm: 4.2,
    at: Date.now(),
    fromLat: 33.3,
    fromLng: 44.4,
  });
  const out = attachLiveEtaToClientRequest(base);
  assert.equal(out.liveEtaSeconds, 540);
  assert.equal(out.liveEtaDistanceKm, 4.2);
  _roadEtaCache.clear();
});

test('aerial fallback used when no road ETA cached yet', () => {
  _roadEtaCache.clear();
  const out = attachLiveEtaToClientRequest({
    id: 'req-2',
    statusKey: 'accepted',
    driverLat: 33.3,
    driverLng: 44.4,
    pickupLat: 33.35,
    pickupLng: 44.45,
  });
  // ~7 كم جوياً × (1/28 كم/س) × 1.3 ≈ 19.5 دقيقة — أي حوالي 1170 ثانية.
  assert.ok(out.liveEtaSeconds > 900 && out.liveEtaSeconds < 1500, out.liveEtaSeconds);
  _roadEtaCache.clear();
});

test('computeLiveEtaRoad falls back to aerial when Mapbox unavailable', async () => {
  const live = await computeLiveEtaRoad(33.3, 44.4, 33.35, 44.45);
  assert.ok(live.etaSeconds >= 60);
  assert.ok(live.distanceKm > 0);
});

test('ETA cleared for statuses without a target', () => {
  const out = attachLiveEtaToClientRequest({
    id: 'req-3',
    statusKey: 'arrived',
    driverLat: 33.3,
    driverLng: 44.4,
    pickupLat: 33.31,
    pickupLng: 44.41,
  });
  assert.equal(out.liveEtaSeconds, null);
  assert.equal(out.liveEtaDistanceKm, null);
});
