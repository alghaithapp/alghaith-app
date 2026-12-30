const test = require('node:test');
const assert = require('node:assert/strict');
process.env.SUPABASE_URL = 'https://example.invalid';
process.env.SUPABASE_SERVICE_ROLE_KEY = 'test-only-key';
let reads = 0;
global.fetch = async (input) => {
  const url = new URL(input);
  assert.equal(url.hostname, 'example.invalid');
  reads++;
  await new Promise(resolve => setImmediate(resolve));
  return new Response(JSON.stringify([{ phone: '07700000001' }]), { status: 200, headers: { 'content-type': 'application/json' } });
};
const { resolvePhoneKey } = require('../supabase_repo/common');
test('parallel lookups for equivalent phone numbers share a single database read', async () => {
  const forms = ['07700000001', '+9647700000001', '9647700000001'];
  const results = await Promise.all(Array.from({ length: 100 }, (_, i) => resolvePhoneKey(forms[i % forms.length])));
  assert.ok(results.every(phone => phone === '07700000001'));
  assert.equal(reads, 1);
});
