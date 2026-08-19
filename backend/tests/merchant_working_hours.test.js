'use strict';
const test = require('node:test');
const assert = require('node:assert');

const hours = require('../services/merchant_working_hours');

function atHour(hour, minute = 0) {
  const d = hours.nowInBaghdad();
  d.setHours(hour, minute, 0, 0);
  return d;
}

test('بعد الساعة 1 صباحاً المنصة مغلقة للطلبات', () => {
  assert.equal(hours.isPlatformNightClosed(atHour(1, 0)), true);
  assert.equal(hours.isPlatformNightClosed(atHour(3, 30)), true);
  assert.equal(hours.isPlatformNightClosed(atHour(8, 59)), true);
});

test('قبل 1 صباحاً وبعد 9 صباحاً المنصة مفتوحة', () => {
  assert.equal(hours.isPlatformNightClosed(atHour(0, 59)), false);
  assert.equal(hours.isPlatformNightClosed(atHour(9, 0)), false);
  assert.equal(hours.isPlatformNightClosed(atHour(12, 0)), false);
  assert.equal(hours.isPlatformNightClosed(atHour(23, 30)), false);
});

test('رسالة الإغلاق تظهر للزبون بعد الساعة 1', () => {
  const result = hours.merchantAcceptsCustomerCalls({}, atHour(1, 15));
  assert.equal(result.allowed, false);
  assert.equal(result.messageAr, hours.PLATFORM_NIGHT_CLOSED_MESSAGE_AR);
});
