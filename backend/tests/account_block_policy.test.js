'use strict';
const test = require('node:test');
const assert = require('node:assert');

const { ALLOWED_APP_STATE_KEYS } = require('../services/app_state_policy');

// sessionEpoch لا يجب أن يكون في قائمة الكتابة العامة،
// وإلا يستطيع العميل التلاعب به. يتعامل معه السيرفر عبر writer خاص.
test('sessionEpoch غير مسموح للكتابة من العميل (حماية من رفع epoch قديم)', () => {
  assert.ok(!ALLOWED_APP_STATE_KEYS.includes('sessionEpoch'));
  assert.ok(!ALLOWED_APP_STATE_KEYS.includes('session_epoch'));
});

// مفاتيح الحظر يجب أن تكون مسموحة حتى لا يحذفها sanitizeAppState.
test('مفاتيح سبب ونطاق الحظر مسموحة في app_state', () => {
  assert.ok(ALLOWED_APP_STATE_KEYS.includes('accountSuspended'));
  assert.ok(ALLOWED_APP_STATE_KEYS.includes('accountSuspendedReason'));
  assert.ok(ALLOWED_APP_STATE_KEYS.includes('accountSuspendedScope'));
  assert.ok(ALLOWED_APP_STATE_KEYS.includes('suspendedAt'));
});

test('sanitizeAppState يحذف sessionEpoch ويحفظ سبب الحظر', () => {
  const { sanitizeAppState } = require('../services/app_state_policy');
  const out = sanitizeAppState({
    accountSuspended: true,
    accountSuspendedReason: 'تم حظرك من التطبيق بسبب شكاوي السائقين.',
    accountSuspendedScope: 'all',
    sessionEpoch: 99,
  });
  assert.equal(out.sessionEpoch, undefined);
  assert.equal(out.accountSuspendedReason, 'تم حظرك من التطبيق بسبب شكاوي السائقين.');
  assert.equal(out.accountSuspendedScope, 'all');
});

test('session_gate يوفّر writer للـ epoch منفصل عن saveUserState', () => {
  const fs = require('fs');
  const path = require('path');
  const src = fs.readFileSync(path.join(__dirname, '..', 'lib', 'session_gate.js'), 'utf8');
  assert.ok(
    src.includes('bumpSessionEpochState'),
    'bumpSessionEpoch يجب أن يستخدم bumpSessionEpochState لا saveUserState',
  );
});
