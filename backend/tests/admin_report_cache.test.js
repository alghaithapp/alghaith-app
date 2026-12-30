const test = require('node:test');
const assert = require('node:assert/strict');
const { createAdminReportReader } = require('../lib/admin_report_cache');
const sample = totalOrders => ({ totalOrders, totalUsers: 1403, totalProducts: 2155, taxiTripsTotal: 2655 });
function memoryCache() {
  let fresh = null, last = null;
  return {
    getCached: async () => fresh && ({value: fresh}),
    getLastGood: async () => last && ({value: last}),
    setCachedWithLastGood: async (_, value) => { fresh = value; last = value; },
    expire: () => { fresh = null; },
    last: () => last,
  };
}
test('retains last complete figures when Supabase fails and replaces them after recovery', async () => {
  const cache = memoryCache(); let fail = false; let orders = 191; let errors = 0;
  const read = createAdminReportReader({cache, ttlMs: 1, load: async () => { if (fail) throw new Error('timeout'); return sample(orders); }, onError: () => { errors++; }});
  assert.equal((await read('admin')).totalOrders, 191);
  cache.expire(); fail = true;
  const stale = await read('admin'); assert.equal(stale.totalOrders, 191); assert.equal(stale.stale, true);
  await new Promise(resolve => setImmediate(resolve)); assert.equal(errors, 1); assert.equal(cache.last().totalOrders, 191);
  fail = false; orders = 195; await read('admin'); await new Promise(resolve => setImmediate(resolve));
  const updated = await read('admin'); assert.equal(updated.totalOrders, 195); assert.equal(updated.stale, false);
});
test('cold failure returns 503 and rejects partial zero counts', async () => {
  const cache = memoryCache(); const read = createAdminReportReader({ cache, ttlMs: 1, load: async () => ({ ...sample(0), degraded:true }) });
  await assert.rejects(read('admin'), {status:503}); assert.equal(cache.last(), null);
});
test('concurrent cache misses share a single database refresh', async () => {
  const cache = memoryCache(); let calls = 0;
  const read = createAdminReportReader({cache, ttlMs:1, load:async()=>{calls++;await new Promise(resolve=>setImmediate(resolve));return sample(191)}});
  const results = await Promise.all([read('admin'),read('admin'),read('admin')]); assert.equal(calls,1); assert.ok(results.every(r=>r.totalOrders===191));
});
