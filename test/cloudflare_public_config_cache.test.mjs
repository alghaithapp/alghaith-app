import test from 'node:test';
import assert from 'node:assert/strict';
import worker from '../cloudflare_worker.js';
const records = new Map();
globalThis.caches = { default: {
  match: async key => records.get(key.url)?.clone(),
  put: async (key, value) => { records.set(key.url, value.clone()); },
}};
let calls = 0;
globalThis.fetch = async () => {
  calls++;
  return Response.json({ sample: true });
};
const env = { RAILWAY_API_ORIGIN: 'https://example.invalid', EDGE_CACHE_TTL_SECONDS: '120' };
const call = (path, token='test') => worker.fetch(new Request(`https://worker.example${path}`, { headers: {Authorization: `Bearer ${token}`} }), env);

test('public presentation config is shared for 30 seconds; operational and private APIs bypass', async () => {
  const first = await call('/railway/app/config/app-theme', 'alice');
  assert.equal(first.headers.get('X-Edge-Cache'), 'MISS');
  assert.equal(first.headers.get('Cache-Control'), 'public, max-age=30');
  assert.equal((await call('/railway/app/config/app-theme', 'bob')).headers.get('X-Edge-Cache'), 'HIT');
  assert.equal(calls, 1);
  for (const path of ['/railway/app/config/taxi-config','/railway/app/config/taxi-pricing','/railway/db/taxi/active','/railway/app/config/admin/configs']) {
    const r = await call(path);
    assert.equal(r.headers.get('X-Edge-Cache'), 'BYPASS');
  }
  assert.equal(calls, 5);
});
