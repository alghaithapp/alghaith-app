'use strict';
const test = require('node:test');
const assert = require('node:assert');

const {
  DEFAULT_SUSPENSION_MESSAGE,
  isBlockedForScope,
  buildBlockPayload,
} = require('../lib/session_gate');

test('حظر كامل (scope=all) يغطي كل الخدمات بما فيها التكسي', () => {
  const gate = { suspended: true, scope: 'all', reason: 'تم حظرك من التطبيق بسبب شكاوي السائقين.' };
  assert.equal(isBlockedForScope(gate, 'all'), true);
  assert.equal(isBlockedForScope(gate, 'taxi'), true);
});

test('نطاق taxi يحصر الحظر في خدمة التكسي فقط', () => {
  const gate = { suspended: true, scope: 'taxi', reason: 'حظر التكسي' };
  assert.equal(isBlockedForScope(gate, 'taxi'), true);
  assert.equal(isBlockedForScope(gate, 'all'), false);
});

test('حساب غير موقوف يمر دائماً', () => {
  assert.equal(isBlockedForScope({ suspended: false }, 'all'), false);
  assert.equal(isBlockedForScope(null, 'all'), false);
});

test('نطاق مفقود أو غير صالح يُعامل كحظر كامل افتراضياً', () => {
  assert.equal(isBlockedForScope({ suspended: true, scope: '' }, 'all'), true);
  assert.equal(isBlockedForScope({ suspended: true, scope: 'weird' }, 'all'), true);
});

test('رسالة الحظر تأتي من السيرفر باستخدام code جديد لا تتثبته التطبيق', () => {
  const payload = buildBlockPayload({
    suspended: true,
    scope: 'all',
    reason: 'تم حظرك من التطبيق بسبب شكاوي السائقين.',
  });
  assert.equal(payload.code, 'ACCOUNT_BLOCKED');
  assert.equal(payload.message, 'تم حظرك من التطبيق بسبب شكاوي السائقين.');
  assert.equal(payload.scope, 'all');
  // لازم نختلف عن ACCOUNT_SUSPENDED لأن التطبيق يثبّت رسالته.
  assert.notEqual(payload.code, 'ACCOUNT_SUSPENDED');
});

test('بدون سبب مخزن نستخدم الرسالة الافتراضية', () => {
  const payload = buildBlockPayload({ suspended: true, scope: 'all', reason: '' });
  assert.equal(payload.message, DEFAULT_SUSPENSION_MESSAGE);
});
