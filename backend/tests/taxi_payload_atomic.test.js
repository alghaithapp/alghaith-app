const test = require('node:test');
const assert = require('node:assert/strict');

const { taxiPayloadDiff } = require('../domains/taxi/repository/taxi');
const {
  accumulateOpenTripMeter,
  openTripPricing,
  OPEN_TRIP_PRICING,
  computeOpenTripFare,
  finalizeOpenTripFare,
} = require('../services/taxi_open_trip_service');

// ── سياق الحادثة الفعلية ───────────────────────────────────────────────────
// رحلة مفتوحة: تحديث موقع بدأ قبل «صعد زبون» وانتهى بعده كان يكتب الحمولة
// كاملة من نسخة قديمة فيمسح meterStartedAt → العداد يبقى صفراً إلى الإنهاء
// (TX-144137: 42 دقيقة، 0 كم، 2000 د.ع). الاختبارات هنا تحمي هذا الحد.

const openTripBase = () => ({
  id: 'req-1',
  statusKey: 'arrived',
  tripMode: 'open',
  tripType: 'one_way',
  fare: 2000,
  fareEconomic: 2000,
  fareSuper: 2000,
  meterFare: 2000,
  tripMeterBase: 2000,
  tripPerKm: 330,
  tripPerMin: 90,
  tripFreeKm: 1.2,
  meterStartedAt: null,
  meterChargeStartedAt: null,
  tripDistanceKm: 0,
  tripLastLat: null,
  tripLastLng: null,
  arrivedAt: '2026-11-10T06:29:35.081Z',
  driverLat: 32.9241,
  driverLng: 44.7712,
  liveEtaSeconds: null,
});

test('new open trips use 330 IQD per additional km and 90 IQD per billable minute; existing snapshots keep their rates', () => {
  assert.deepEqual(OPEN_TRIP_PRICING, { base: 2000, perKm: 330, perMin: 90, freeKm: 1.2 });
  assert.equal(computeOpenTripFare({ km: 1.2, minutes: 0 }), 2000);
  assert.equal(computeOpenTripFare({ km: 2.2, minutes: 1 }), 2420);
  assert.equal(computeOpenTripFare({ km: 10, minutes: 20 }), 6704);
  assert.equal(finalizeOpenTripFare({ km: 10, minutes: 20 }), 6750);
  assert.equal(computeOpenTripFare({ km: 10, minutes: 20, pricing: { tripPerKm: 340, tripPerMin: 100, tripMeterBase: 2000, tripFreeKm: 1.2 } }), 6992);
});

test('taxiPayloadDiff يرسل الحقول المتغيّرة فقط ولا يعيد كتابة أي حقل آخر', () => {
  const before = openTripBase();
  const after = { ...before, statusKey: 'picked_up', updatedAt: '2026-11-10T07:11:00.000Z' };
  const patch = taxiPayloadDiff(before, after);

  assert.deepEqual(Object.keys(patch).sort(), ['statusKey', 'updatedAt']);
  // الحقول الحسّاسة غير المتغيّرة لا تُرسل — فلا يمكن أن تُمحى بالخطأ.
  for (const key of ['meterStartedAt', 'tripDistanceKm', 'tripLastLat', 'driverLat']) {
    assert.equal(Object.prototype.hasOwnProperty.call(patch, key), false, key);
  }
});

test('حزمة «صعد زبون» تحمل بداية العداد، وحزمة الموقع لا تحملها أبداً', () => {
  const before = openTripBase();
  const pickedUp = {
    ...before,
    statusKey: 'picked_up',
    pickedUpAt: '2026-11-10T07:10:00.000Z',
    meterStartedAt: '2026-11-10T07:10:00.000Z',
    tripLastLat: before.driverLat,
    tripLastLng: before.driverLng,
  };
  const statusPatch = taxiPayloadDiff(before, pickedUp);
  assert.equal(statusPatch.statusKey, 'picked_up');
  assert.equal(statusPatch.meterStartedAt, '2026-11-10T07:10:00.000Z');
  assert.equal(statusPatch.pickedUpAt, '2026-11-10T07:10:00.000Z');

  // تحديث موقع أثناء الرحلة: يرسل حقول الموقع فقط، فلا يمسح بداية العداد.
  const located = {
    ...pickedUp,
    driverLat: 32.9255,
    driverLng: 44.7701,
    driverLocationUpdatedAt: '2026-11-10T07:10:31.000Z',
    updatedAt: '2026-11-10T07:10:31.000Z',
    liveEtaSeconds: 120,
  };
  const locationPatch = taxiPayloadDiff(pickedUp, located);
  assert.deepEqual(
    Object.keys(locationPatch).sort(),
    ['driverLat', 'driverLng', 'driverLocationUpdatedAt', 'liveEtaSeconds', 'updatedAt']
  );
  assert.equal('meterStartedAt' in locationPatch, false);
});

test('taxiPayloadDiff يمرّر القيم الفارغة والقيم الجديدة بدون فقدان', () => {
  const patch = taxiPayloadDiff(
    { a: 1, b: null, c: 'x', d: { k: 1 } },
    { a: 1, b: 'now', c: null, d: { k: 2 } }
  );
  assert.deepEqual(patch, { b: 'now', c: null, d: { k: 2 } });
  assert.deepEqual(taxiPayloadDiff(null, { x: 1 }), { x: 1 });
  assert.deepEqual(taxiPayloadDiff({ x: 1 }, { x: 1 }), {});
});

// ── منطق العداد (المسار الاحتياطي في JS) ──────────────────────────────────

test('عداد الرحلة المفتوحة لا يتحرك قبل بدء العداد', () => {
  const payload = { ...openTripBase(), statusKey: 'picked_up' };
  const next = accumulateOpenTripMeter(payload, 32.95, 44.8);
  assert.equal(next.tripDistanceKm, 0);
  assert.equal(next.tripLastLat, null);
});

test('عداد الرحلة المفتوحة يجمع المسافة ويبدأ عدّ الوقت بعد المسافة المجانية', () => {
  const startedAt = new Date(Date.now() - 60_000).toISOString();
  const payload = {
    ...openTripBase(),
    statusKey: 'picked_up',
    meterStartedAt: startedAt,
    tripLastLat: 32.9241,
    tripLastLng: 44.7712,
  };

  // رحلة ~1 كم: أقل من المسافة المجانية 1.2 كم ⇒ لا وقت ولا مسافة مدفوعة.
  const short = accumulateOpenTripMeter(payload, 32.9331, 44.7712);
  assert.ok(short.tripDistanceKm > 0.9 && short.tripDistanceKm < 1.1, String(short.tripDistanceKm));
  assert.equal(short.meterChargeStartedAt, null);
  assert.equal(short.meterFare, OPEN_TRIP_PRICING.base);

  // تجاوز 1.2 كم ⇒ تبدأ المسافة المدفوعة (وبعدها الوقت).
  const longer = accumulateOpenTripMeter(short, 32.9421, 44.7712);
  assert.ok(longer.tripDistanceKm >= 1.2, String(longer.tripDistanceKm));
  assert.ok(longer.meterChargeStartedAt, 'meterChargeStartedAt must be set after free km');
  assert.ok(longer.meterFare > OPEN_TRIP_PRICING.base, String(longer.meterFare));
  assert.ok(openTripPricing(longer).perKm === OPEN_TRIP_PRICING.perKm, 'pricing preserved');
});
