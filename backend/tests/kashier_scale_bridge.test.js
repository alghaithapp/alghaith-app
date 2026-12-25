'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const market = require('../supabase_repo/kashier_market');
let config = {};
let rows = [];
market.requirePosStore = async phone => ({ phone, config });
market.listStoreProducts = async () => rows;
market.updatePosConfig = async (_phone, mutate) => mutate(config);
const bridge = require('../supabase_repo/kashier_scale_bridge');

test('scale catalog reports verified current revision only after readback', async () => {
  rows = [{ id: 'a', scaleCode: '00001', nameAr: 'جبن', price: 8000, stockQuantity: 20000 }, { id: 'b', nameAr: 'قطعة', price: 1000 }];
  config = {};
  let catalog = await bridge.getCatalog('store');
  assert.equal(catalog.products.length, 1);
  assert.equal(catalog.bridge, null);
  await assert.rejects(bridge.reportSync('store', { serial: 'CL1', revision: catalog.revision, ok: true, verified: 0 }));
  await bridge.reportSync('store', { serial: 'CL1', revision: catalog.revision, ok: true, verified: 1 });
  assert.equal((await bridge.getCatalog('store')).bridge.synchronized, true);
  rows[0].stockQuantity = 19000;
  assert.equal((await bridge.getCatalog('store')).revision, catalog.revision);
  rows[0].price = 9000;
  assert.equal((await bridge.getCatalog('store')).bridge.synchronized, false);
  await assert.rejects(bridge.reportSync('store', { serial: 'CL1', revision: catalog.revision, ok: true, verified: 1 }));
  catalog = await bridge.getCatalog('store');
  await bridge.reportSync('store', { serial: 'CL1', revision: catalog.revision, ok: false, error: 'Offline' });
  assert.equal((await bridge.getCatalog('store')).bridge.synchronized, false);
  assert.equal((await bridge.getCatalog('store')).bridge.error, 'Offline');
});

test('paired bridge capability is limited to correct device and can be revoked', async () => {
  const paired = await bridge.pair('store','CL1');
  assert.equal(paired.token.length, 64);
  assert.notEqual(config.scaleBridgePairing.hash, paired.token);
  const catalog = await bridge.bridgeCatalog('store', paired);
  await assert.rejects(bridge.bridgeCatalog('store', { ...paired, serial: 'OTHER' }));
  await assert.rejects(bridge.bridgeCatalog('store', { ...paired, token: '0'.repeat(64) }));
  await bridge.bridgeReport('store', { ...paired, revision: catalog.revision, ok: true, verified: catalog.products.length });
  await bridge.unpair('store');
  await assert.rejects(bridge.bridgeCatalog('store', paired));
});
