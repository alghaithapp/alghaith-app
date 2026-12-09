/**
 * صندوق إرسال الإشعارات (notification_outbox):
 * - الإرسال الفوري يحجز الصف عند إدخاله فلا يرسله المُستطلع مرة ثانية.
 * - حجز الدفعة يُرجع فقط ما حُجز فعلاً.
 * - صفوف «قيد المعالجة» العالقة بعد توقف الخادم تعود للانتظار (أو تُغلق إن فات وقتها).
 * - أخطاء FCM لا تحذف توكناً سليماً إلا إن كان الخطأ عن التوكن نفسه.
 */
const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');

const rows = [];

function matches(row, filters) {
  return filters.every(([op, col, val]) => {
    if (op === 'eq') return row[col] === val;
    if (op === 'in') return val.includes(row[col]);
    if (op === 'lt') return String(row[col]) < String(val);
    if (op === 'lte') return String(row[col]) <= String(val);
    return true;
  });
}

function builder(kind, payload) {
  const filters = [];
  let limitN = Infinity;
  let single = false;
  const api = {
    select() { return api; },
    eq(c, v) { filters.push(['eq', c, v]); return api; },
    in(c, v) { filters.push(['in', c, v]); return api; },
    lt(c, v) { filters.push(['lt', c, v]); return api; },
    lte(c, v) { filters.push(['lte', c, v]); return api; },
    order() { return api; },
    limit(n) { limitN = n; return api; },
    single() { single = true; return api; },
    then(resolve, reject) {
      try {
        let data;
        if (kind === 'insert') {
          rows.push({ ...payload });
          data = single ? { ...payload } : [{ ...payload }];
        } else if (kind === 'update') {
          const hit = rows.filter((r) => matches(r, filters));
          for (const r of hit) Object.assign(r, payload);
          data = hit.map((r) => ({ ...r }));
          if (single) data = data[0] || null;
        } else if (kind === 'delete') {
          const hit = rows.filter((r) => matches(r, filters));
          for (const r of hit) rows.splice(rows.indexOf(r), 1);
          data = hit.map((r) => ({ ...r }));
        } else {
          data = rows.filter((r) => matches(r, filters)).slice(0, limitN).map((r) => ({ ...r }));
        }
        resolve({ data, error: null });
      } catch (e) {
        reject(e);
      }
    },
  };
  return api;
}

const fakeSupabase = {
  from() {
    return {
      select: () => builder('select'),
      insert: (p) => builder('insert', p),
      update: (p) => builder('update', p),
      delete: () => builder('delete'),
    };
  },
};

// نستبدل اتصال Supabase بجدول في الذاكرة قبل تحميل الوحدات.
const commonPath = path.join(__dirname, '..', 'supabase_repo', 'common.js');
const realCommon = require(commonPath);
require.cache[commonPath].exports = { ...realCommon, assertSupabaseAdmin: () => fakeSupabase };

const outbox = require('../supabase_repo/notification_outbox');
const { isDeadTokenError } = require('../services/notification_delivery');

const iso = (msAgo) => new Date(Date.now() - msAgo).toISOString();

test.beforeEach(() => {
  rows.length = 0;
});

test('inline insert is claimed immediately so the poller skips it', async () => {
  await outbox.insertOutboxRow({ id: 'a', status: 'processing', fcm_tokens: ['t'] });
  await outbox.insertOutboxRow({ id: 'b', fcm_tokens: ['t'] });
  const claimed = await outbox.claimPendingOutboxBatch(25);
  assert.deepEqual(claimed.map((r) => r.id), ['b']);
});

test('claim returns only rows this worker actually claimed', async () => {
  rows.push({ id: 'x', status: 'pending', scheduled_at: iso(1000) });
  rows.push({ id: 'y', status: 'pending', scheduled_at: iso(1000) });
  const first = await outbox.claimPendingOutboxBatch(25);
  const second = await outbox.claimPendingOutboxBatch(25);
  assert.equal(first.length, 2);
  assert.equal(second.length, 0);
});

test('stale processing rows are released; very old ones are closed', async () => {
  rows.push({ id: 'fresh', status: 'processing', updated_at: iso(10_000), created_at: iso(10_000) });
  rows.push({ id: 'stuck', status: 'processing', updated_at: iso(5 * 60_000), created_at: iso(5 * 60_000) });
  rows.push({ id: 'old', status: 'processing', updated_at: iso(60 * 60_000), created_at: iso(60 * 60_000) });
  const result = await outbox.releaseStaleOutboxRows();
  assert.deepEqual(result, { released: 1, expired: 1 });
  const byId = Object.fromEntries(rows.map((r) => [r.id, r.status]));
  assert.deepEqual(byId, { fresh: 'processing', stuck: 'pending', old: 'failed' });
});

test('final failure is not retried', async () => {
  rows.push({ id: 'f', status: 'processing', attempts: 0 });
  await outbox.markOutboxFailed('f', 'all_tokens_invalid', 0, { final: true });
  assert.equal(rows[0].status, 'failed');
  rows.push({ id: 'r', status: 'processing', attempts: 0 });
  await outbox.markOutboxFailed('r', 'temporary', 0);
  assert.equal(rows[1].status, 'pending');
});

test('purge removes only finished rows older than the cutoff', async () => {
  const day = 24 * 60 * 60_000;
  rows.push({ id: 'oldSent', status: 'sent', created_at: iso(20 * day) });
  rows.push({ id: 'oldFailed', status: 'failed', created_at: iso(20 * day) });
  rows.push({ id: 'oldPending', status: 'pending', created_at: iso(20 * day) });
  rows.push({ id: 'newSent', status: 'sent', created_at: iso(2 * day) });
  const removed = await outbox.purgeOldOutboxRows();
  assert.equal(removed, 2);
  assert.deepEqual(rows.map((r) => r.id).sort(), ['newSent', 'oldPending']);
});

test('only token errors mark a token as dead', () => {
  assert.equal(isDeadTokenError('messaging/registration-token-not-registered'), true);
  assert.equal(isDeadTokenError('messaging/invalid-registration-token'), true);
  assert.equal(
    isDeadTokenError('messaging/invalid-argument', 'The registration token is not a valid FCM registration token'),
    true
  );
  assert.equal(isDeadTokenError('messaging/invalid-argument', 'Message payload too big'), false);
  assert.equal(isDeadTokenError('messaging/invalid-payload'), false);
  assert.equal(isDeadTokenError('messaging/internal-error'), false);
});
