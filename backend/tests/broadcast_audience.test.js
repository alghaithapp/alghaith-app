/**
 * البث الإداري إلى «الكل» / «الزبائن» كان يفشل: in() بأكثر من ~800 رقم على
 * app_users، وكل select بلا ترقيم يُقطع عند 1000 صف.
 *
 * Supabase و Firebase هنا وهميان بالكامل — لا قاعدة بيانات ولا إرسال.
 */
const test = require('node:test');
const assert = require('node:assert/strict');

process.env.SUPABASE_URL = 'http://supabase.invalid';
process.env.SUPABASE_SERVICE_ROLE_KEY = 'test-key';
process.env.FIREBASE_SERVICE_ACCOUNT_JSON = JSON.stringify({
  project_id: 'test',
  client_email: 'test@example.invalid',
  private_key: 'test',
});

function stubModule(request, exports) {
  const id = require.resolve(request);
  require.cache[id] = { id, filename: id, loaded: true, exports };
}

let db;
let pushBatches;

/** يحاكي حدّي الخادم الحقيقي: 1000 صف لكل select، وفشل in() الطويلة. */
class Query {
  constructor(table) {
    this.table = table;
    this.filters = [];
    this.action = 'select';
  }

  select() {
    return this;
  }

  insert(rows) {
    this.action = 'insert';
    this.rows = rows;
    return this;
  }

  upsert(rows) {
    this.action = 'upsert';
    this.rows = rows;
    return this;
  }

  order(column) {
    this.orderColumn = column;
    return this;
  }

  limit(count) {
    this.max = count;
    return this;
  }

  eq(column, value) {
    this.filters.push((row) => row[column] === value);
    return this;
  }

  gt(column, value) {
    this.filters.push((row) => row[column] > value);
    return this;
  }

  in(column, values) {
    this.inSize = Math.max(this.inSize || 0, values.length);
    const set = new Set(values);
    this.filters.push((row) => set.has(row[column]));
    return this;
  }

  run() {
    db.maxIn = Math.max(db.maxIn, this.inSize || 0);
    const failure = db.fail?.(this);
    if (failure) return { data: null, error: { message: failure } };
    if (this.inSize > 800) return { data: null, error: { message: 'TypeError: fetch failed' } };
    const table = db.tables[this.table];
    if (this.action === 'insert') {
      table.push(...this.rows);
      return { data: null, error: null };
    }
    if (this.action === 'upsert') {
      // push_inbox_state.phone مفتاح أجنبي على app_users: صف واحد مخالف يُسقط الدفعة.
      const accounts = new Set(db.tables.app_users.map((row) => row.phone));
      if (this.table === 'push_inbox_state' && this.rows.some((row) => !accounts.has(row.phone))) {
        return { data: null, error: { code: '23503', message: 'violates foreign key constraint' } };
      }
      for (const row of this.rows) {
        const existing = table.find((item) => item.phone === row.phone);
        if (existing) Object.assign(existing, row);
        else table.push({ ...row });
      }
      return { data: null, error: null };
    }
    let data = table.filter((row) => this.filters.every((filter) => filter(row)));
    const column = this.orderColumn;
    if (column) data = data.sort((a, b) => (a[column] < b[column] ? -1 : 1));
    return { data: data.slice(0, Math.min(this.max ?? 1000, 1000)), error: null };
  }

  then(resolve, reject) {
    return Promise.resolve(this.run()).then(resolve, reject);
  }
}

stubModule('@supabase/supabase-js', {
  createClient: () => ({ from: (table) => new Query(table) }),
});
stubModule('firebase-admin', {
  initializeApp: () => {},
  credential: { cert: () => ({}) },
  messaging: () => ({
    sendEachForMulticast: async ({ tokens }) => {
      pushBatches.push(tokens);
      return {
        successCount: tokens.length,
        failureCount: 0,
        responses: tokens.map(() => ({ success: true })),
      };
    },
  }),
});
stubModule('../supabase_repo/users', {
  assertAdminAccess: async () => {},
  ensureAppUser: async () => {},
});

const {
  broadcastAdminUserMessage,
  resolveAudiencePhones,
} = require('../supabase_repo/user_notifications');
const { listPushInboxStatesNeedingReminder } = require('../supabase_repo/push_notifications');

const phone = (i) => `+96477${String(i).padStart(8, '0')}`;
const pad = (i) => String(i).padStart(6, '0');
const range = (count) => Array.from({ length: count }, (_, i) => i);

/** 2000 مستخدم، أول 1500 منهم لديهم جهاز، وأول 1300 زبائن. */
function reset() {
  pushBatches = [];
  db = {
    maxIn: 0,
    fail: null,
    tables: {
      app_users: range(2000).map((i) => ({ phone: phone(i), role: i < 1300 ? 'customer' : 'merchant' })),
      customer_profiles: range(1300).map((i) => ({ phone: phone(i) })),
      merchant_profiles: range(700).map((i) => ({ phone: phone(1300 + i) })),
      driver_profiles: [],
      courier_profiles: [],
      device_tokens: range(1500).map((i) => ({
        id: pad(i),
        phone: phone(i),
        token: `token-${pad(i)}`,
        platform: i % 2 ? 'ios' : 'android',
      })),
      user_notifications: [],
      push_inbox_state: [
        { phone: phone(0), unread_count: 4, last_opened_at: '2026-01-01T00:00:00Z' },
      ],
    },
  };
}

const send = (extra = {}) =>
  broadcastAdminUserMessage('admin', { title: 'عنوان', body: 'نص', audience: 'all', ...extra });

const pushedTokens = () => pushBatches.flat();

test("broadcast to 'all' reaches every user and device beyond 1000 rows", async () => {
  reset();
  const result = await send();

  assert.equal(result.inAppCount, 2000);
  assert.equal(result.sent, 1500);
  assert.equal(result.tokenCount, 1500);
  assert.equal(new Set(db.tables.user_notifications.map((row) => row.phone)).size, 2000);
  assert.equal(db.tables.user_notifications[1999].audience, 'merchant');
  assert.equal(new Set(pushedTokens()).size, 1500);
  assert.equal(pushedTokens().length, 1500);
  assert.ok(pushBatches.every((batch) => batch.length <= 500));
  assert.ok(db.maxIn <= 200, `in() list of ${db.maxIn}`);

  const inbox = db.tables.push_inbox_state;
  assert.equal(inbox.length, 1500);
  const first = inbox.find((row) => row.phone === phone(0));
  assert.equal(first.unread_count, 5);
  assert.equal(first.last_opened_at, '2026-01-01T00:00:00Z');
  assert.equal(inbox.find((row) => row.phone === phone(1499)).unread_count, 1);
});

test("broadcast to 'customers' with a platform filter targets only those devices", async () => {
  reset();
  const result = await send({ audience: 'customers', platform: 'ios' });

  assert.equal(result.inAppCount, 1300);
  assert.equal(result.sent, 650);
  assert.deepEqual(result.platforms, ['ios']);
  assert.ok(pushedTokens().every((token) => Number(token.slice(6)) < 1300));
});

test('every audience is paginated and empty audiences stay empty', async () => {
  reset();
  assert.equal((await resolveAudiencePhones('all')).length, 2000);
  assert.equal((await resolveAudiencePhones('customers')).length, 1300);
  assert.equal((await resolveAudiencePhones('merchants')).length, 700);
  assert.equal((await send({ audience: 'drivers' })).inAppCount, 0);
  assert.equal(pushBatches.length, 0);
});

test('a failed token page aborts before anything is saved or sent', async () => {
  reset();
  let tokenPages = 0;
  db.fail = (query) =>
    query.table === 'device_tokens' && ++tokenPages === 2 ? 'fetch failed' : null;

  await assert.rejects(send(), /fetch failed/);
  assert.equal(db.tables.user_notifications.length, 0);
  assert.equal(pushBatches.length, 0);
});

test('one failed insert chunk is reported without failing the broadcast', async (t) => {
  t.mock.method(console, 'error', () => {});
  reset();
  let inserts = 0;
  db.fail = (query) =>
    query.action === 'insert' && ++inserts === 3 ? 'fetch failed' : null;

  const result = await send();

  assert.equal(result.inAppCount, 1800);
  assert.equal(db.tables.user_notifications.length, 1800);
  assert.match(result.message, /تعذّر الحفظ داخل التطبيق لـ 200 مستخدم/);
  assert.equal(pushedTokens().length, 1500);
});

test('when nothing could be saved the broadcast fails and nothing is pushed', async (t) => {
  t.mock.method(console, 'error', () => {});
  reset();
  db.fail = (query) => (query.action === 'insert' ? 'fetch failed' : null);

  await assert.rejects(send(), /fetch failed/);
  assert.equal(pushBatches.length, 0);
});

test('a push inbox failure after sending does not fail the broadcast', async (t) => {
  t.mock.method(console, 'error', () => {});
  reset();
  db.fail = (query) => (query.table === 'push_inbox_state' ? 'fetch failed' : null);

  const result = await send();

  assert.equal(result.sent, 1500);
});

test('a device token without an account does not lose its chunk of unread counts', async () => {
  reset();
  db.tables.device_tokens.push({
    id: pad(1500),
    phone: phone(9000),
    token: `token-${pad(1500)}`,
    platform: 'android',
  });

  const result = await send();

  assert.equal(result.sent, 1501);
  const inbox = db.tables.push_inbox_state;
  assert.equal(inbox.length, 1500);
  assert.ok(!inbox.some((row) => row.phone === phone(9000)));
  assert.equal(inbox.find((row) => row.phone === phone(1499)).unread_count, 1);
});

const hoursAgo = (hours) => new Date(Date.now() - hours * 60 * 60 * 1000).toISOString();

test('unread reminders see rows beyond the first 1000', async () => {
  reset();
  const lastPushAt = hoursAgo(3);
  db.tables.push_inbox_state = range(1254).map((i) => ({
    phone: phone(i),
    unread_count: 1,
    last_push_at: lastPushAt,
  }));

  const rows = await listPushInboxStatesNeedingReminder();

  assert.equal(rows.length, 1254);
  assert.equal(new Set(rows.map((row) => row.phone)).size, 1254);
});

test('unread reminders skip pushes older than 7 days', async () => {
  reset();
  const ages = { fresh: 1, due: 3, almostWeek: 7 * 24 - 1, overWeek: 7 * 24 + 1, months: 90 * 24 };
  db.tables.push_inbox_state = [
    ...Object.entries(ages).map(([name, hours]) => ({
      phone: name,
      unread_count: 1,
      last_push_at: hoursAgo(hours),
    })),
    { phone: 'never', unread_count: 1, last_push_at: null },
  ];

  const rows = await listPushInboxStatesNeedingReminder();

  assert.deepEqual(rows.map((row) => row.phone).sort(), ['almostWeek', 'due']);
});
