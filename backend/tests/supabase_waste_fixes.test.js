/** أخطاء كانت تستهلك طلبات وسجلات بلا فائدة: تنظيف توكنات الأجهزة، وفحص الإشعارات المتكرر. */
const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { createClient } = require('@supabase/supabase-js');

const requests = [];
const json = (body) => new Response(JSON.stringify(body), { status: 200, headers: { 'Content-Type': 'application/json' } });
const client = createClient('http://supabase.test', 'test-key', {
  global: {
    fetch: async (url, init) => {
      const u = new URL(String(url));
      requests.push({ method: init.method, table: u.pathname.split('/').pop(), params: u.searchParams });
      if (init.method === 'GET' && u.pathname.endsWith('/device_tokens')) return json([{ id: 'a-1' }, { id: 'b-2' }, { id: 'c-3' }]);
      return json([]);
    },
  },
});

const commonPath = path.join(__dirname, '..', 'supabase_repo', 'common.js');
const realCommon = require(commonPath);
require.cache[commonPath].exports = { ...realCommon, assertSupabaseAdmin: () => client };

const { saveDeviceToken } = require('../supabase_repo/push_notifications');
const { removeOldPolls } = require('../services/notification_queue');

test('تنظيف التوكنات القديمة يرسل فلتراً صحيحاً لقاعدة البيانات', async () => {
  await saveDeviceToken('+9647700000001', { token: 'tok', platform: 'ios' });
  await new Promise((r) => setTimeout(r, 50));
  const prune = requests.find((r) => r.method === 'DELETE' && r.params.get('id'));
  assert.ok(prune, 'لم يُرسل طلب التنظيف');
  assert.equal(prune.params.get('id'), 'not.in.(a-1,b-2,c-3)');
  assert.match(prune.params.get('updated_at'), /^lt\./);
  assert.equal(prune.params.get('platform'), 'eq.ios');
});

test('الفحص المتكرر القديم يُحذف من Redis ويبقى الحالي وغيره', async () => {
  const removed = [];
  await removeOldPolls({
    getRepeatableJobs: async () => [
      { key: 'old', name: 'poll', every: '5000' },
      { key: 'current', name: 'poll', every: '30000' },
      { key: 'other', name: 'something', every: '5000' },
    ],
    removeRepeatableByKey: async (key) => removed.push(key),
  });
  assert.deepEqual(removed, ['old']);
});
