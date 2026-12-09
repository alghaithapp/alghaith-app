const test = require('node:test');
const assert = require('node:assert/strict');
const { isSessionRevoked } = require('../lib/session_gate');

test('sessionsRevokedBefore revokes every earlier login, with or without se', () => {
  const gate = { epoch: 0, revokedSessions: {}, revokedBefore: 1000 };
  assert.equal(isSessionRevoked({ iat: 900, authAt: 900, hasSe: false }, gate), true);
  assert.equal(isSessionRevoked({ iat: 1500, authAt: 900, hasSe: true, se: 0 }, gate), true);
  assert.equal(isSessionRevoked({ iat: 1100, authAt: 1100, hasSe: true, se: 0 }, gate), false);
  assert.equal(isSessionRevoked({ iat: 900, authAt: 900 }, { epoch: 0, revokedSessions: {} }), false);
});
