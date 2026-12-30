const test = require('node:test');
const assert = require('node:assert/strict');
const common = require('../supabase_repo/common');
let reads = 0;
let taxiRows = [{driver_phone:'07700000001'}];
common.assertSupabaseAdmin = () => ({from: table => ({
  select() { return this; }, in() { return this; }, eq() { return this; }, not() { return this; },
  async limit() { reads++; await new Promise(resolve => setImmediate(resolve)); return {data: table === 'taxi_requests' ? taxiRows : []}; },
})});
const { isDriverOnActiveTrip } = require('../lib/taxi_driver_busy');
test('concurrent driver eligibility checks share two database reads; next check sees changed trip state', async () => {
  const results = await Promise.all(Array.from({length:100}, (_,i) => isDriverOnActiveTrip(i%2 ? '07700000001' : '07700000002')));
  assert.equal(reads, 2);
  assert.ok(results.every((value,i) => value === Boolean(i%2)));
  taxiRows = [];
  assert.equal(await isDriverOnActiveTrip('07700000001'), false);
  assert.equal(reads, 4);
});
