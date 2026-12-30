const test = require('node:test');
const assert = require('node:assert/strict');
const { remember, invalidateCachePrefix } = require('../lib/response_cache');

test('simultaneous catalog requests share one database read', async () => {
  let calls = 0;
  async function load() { calls++; await new Promise(resolve => setImmediate(resolve)); return ['product']; }
  const results = await Promise.all(Array.from({ length: 100 }, () => remember('test:catalog', 1000, load)));
  assert.equal(calls, 1);
  assert.ok(results.every(result => result.value[0] === 'product'));
  await invalidateCachePrefix('test:');
  await remember('test:catalog', 1000, load);
  assert.equal(calls, 2);
});
