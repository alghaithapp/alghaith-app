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

test('أجرة المحافظات 300 د.ع/كم للصويرة → كربلاء', async () => {
  const opts = {
    pickupAddress: 'الصويرة، محافظة واسط',
    dropoffAddress: 'شارع باب بغداد، كربلاء',
    pickupLat: 32.948441,
    pickupLng: 44.777220,
    dropoffLat: 32.621012,
    dropoffLng: 44.038816,
  };
  const one = await pricing.calculateFare(93.5, 'economic', 'one_way', opts);
  const round = await pricing.calculateFare(93.5, 'economic', 'round_trip', opts);
  assert.equal(one.interGovernorate, true);
  assert.equal(one.fare, 28000);
  // ذهاب 28,000 + عودة 60٪ ثم حد أدنى وطني للذهاب والعودة 45,000
  assert.equal(round.fare, 45000);
});

test('حد أدنى وطني لمحافظات قريبة مثل واسط → بغداد', async () => {
  const opts = {
    pickupAddress: 'الصويرة، محافظة واسط',
    dropoffAddress: 'بغداد',
    pickupLat: 32.948441,
    pickupLng: 44.777220,
    dropoffLat: 33.315241,
    dropoffLng: 44.366067,
  };
  const one = await pricing.calculateFare(63, 'economic', 'one_way', opts);
  const round = await pricing.calculateFare(63, 'economic', 'round_trip', opts);
  assert.equal(one.interGovernorate, true);
  assert.equal(one.fare, 28000);
  assert.equal(round.fare, 45000);
});

test('الرحلات الأطول بين المحافظات تتجاوز الحد الأدنى حسب الكم', async () => {
  const opts = {
    pickupAddress: 'البصرة',
    dropoffAddress: 'بغداد',
  };
  const one = await pricing.calculateFare(150, 'economic', 'one_way', opts);
  const round = await pricing.calculateFare(150, 'economic', 'round_trip', opts);
  assert.equal(one.interGovernorate, true);
  assert.equal(one.fare, 45000);
  assert.equal(round.fare, 72000);
});

test('نفس المحافظة تبقى على تسعيرة المدينة حتى لو المسافة طويلة', async () => {
  const opts = {
    pickupAddress: 'الصويرة، محافظة واسط',
    dropoffAddress: 'الكوت، محافظة واسط',
  };
  const city = await pricing.calculateFare(60, 'economic', 'one_way', opts);
  assert.equal(city.interGovernorate, false);
  assert.equal(city.fare, 26750);
});

test('المسافة القصيرة لا تستخدم تسعيرة المحافظات', async () => {
  const opts = {
    pickupAddress: 'الصويرة، واسط',
    dropoffAddress: 'كربلاء',
  };
  const short = await pricing.calculateFare(8, 'economic', 'one_way', opts);
  assert.equal(short.interGovernorate, false);
  assert.equal(short.fare, 5250);
});
