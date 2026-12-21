'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { canonicalRoom, authorizeRoom } = require('../routes/realtime');
const { getCloudflareBroadcastConfig } = require('../lib/socket_broadcast');

const phone = '+9647700000001';
const other = '+9647700000002';
const deps = {
  operators: {
    getDriverProfile: async () => ({ isApproved: true, isSuspended: false, taxiType: 'economic' }),
    getCourierProfile: async () => ({ isApproved: true, isSuspended: false }),
  },
  chat: { assertCanAccessThread: async (type, id, actor) => {
    if (type !== 'taxi' || id !== 'ride-1' || actor !== phone) throw Error('Denied');
  } },
  admin: { assertAdminAccess: async () => { throw Error('Denied'); } },
  selectSingle: async () => ({ phone, driver_phone: other }),
};

test('real-time personal room is canonical and isolated by phone', async () => {
  assert.equal(canonicalRoom('merchant:07700000001'), `merchant:${phone}`);
  assert.equal(await authorizeRoom(phone, `customer:${phone}`, null, deps), `customer:${phone}`);
  assert.equal(await authorizeRoom(phone, `customer:${other}`, null, deps), null);
  assert.equal(await authorizeRoom(phone, `merchant:${phone}`, {staffId:'1'}, deps), `merchant:${phone}`);
  assert.equal(await authorizeRoom(phone, `customer:${phone}`, {staffId:'1'}, deps), null);
  assert.equal(await authorizeRoom(phone, 'unrecognized:room', null, deps), null);
});

test('driver type, trip and chat subscriptions require the correct role or parties', async () => {
  assert.equal(await authorizeRoom(phone, 'drivers:economic', null, deps), 'drivers:economic');
  assert.equal(await authorizeRoom(phone, 'drivers:starx11', null, deps), null);
  assert.equal(await authorizeRoom(phone, 'drivers:economic', null, {
    ...deps, operators: { getDriverProfile: async () => ({ isApproved: false }) },
  }), null);
  assert.equal(await authorizeRoom(phone, 'trip:ride-1', null, deps), 'trip:ride-1');
  assert.equal(await authorizeRoom(other, 'trip:ride-1', null, deps), null);
  assert.equal(await authorizeRoom(phone, 'taxi:ride-1', null, deps), 'taxi:ride-1');
  await assert.rejects(authorizeRoom(other, 'taxi:ride-1', null, deps));
  await assert.rejects(authorizeRoom(phone, 'admin:ops', null, deps));
});

test('Cloudflare mirror requires an independent HTTPS configuration', () => {
  assert.equal(getCloudflareBroadcastConfig({}), null);
  assert.equal(getCloudflareBroadcastConfig({ SOCKET_CLOUDFLARE_URL: 'http://127.0.0.1:3000', SOCKET_CLOUDFLARE_KEY: 'x'.repeat(32) }).ok, false);
  const config = getCloudflareBroadcastConfig({ SOCKET_CLOUDFLARE_URL: 'https://example.invalid', SOCKET_CLOUDFLARE_KEY: 'x'.repeat(32) });
  assert.equal(config.ok, true);
  assert.equal(config.url.pathname, '/api/broadcast');
});
