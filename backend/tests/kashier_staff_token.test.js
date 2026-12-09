const test = require('node:test');
const assert = require('node:assert/strict');
const { samePhone } = require('../supabase_repo/kashier_market');

// التوكن يحمل الرقم بلا + (964…) وجدول الموظفين يحفظه بـ + — يجب أن يتطابقا.
test('staff token phone matches the stored store phone whatever the format', () => {
  assert.equal(samePhone('+9647872117733', '9647872117733'), true);
  assert.equal(samePhone('+9647872117733', '07872117733'), true);
  assert.equal(samePhone('+9647872117733', '9647700000000'), false);
  assert.equal(samePhone('', ''), false);
});
