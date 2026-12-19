/**
 * توزيع طلب التكسي على الكباتن:
 * - الطلب نفسه لا يصل مرتين (حجز الموجة قبل الإرسال لا بعده).
 * - من فشل إرساله يعود للموجة التالية.
 * - رفع الأجرة والتحويل وإعادة الإرسال من الإدارة تُشعِر من وصلهم سابقاً مرة
 *   واحدة، ويبقى المحوِّل والرافضون مستبعدين، دون سيل إشعارات.
 *
 * كل ما يلمس القاعدة أو FCM أو الخرائط مستبدل بنسخة في الذاكرة.
 */
const test = require('node:test');
const assert = require('node:assert/strict');

function stub(relPath, exports) {
  const file = require.resolve(relPath);
  require.cache[file] = { id: file, filename: file, loaded: true, exports };
}

// ── قاعدة في الذاكرة ────────────────────────────────────────────────────────
const tables = { taxi_requests: [], user_notifications: [], driver_profiles: [] };
let version = 0;
let failClaimWrites = false; // كتابات القفل التفاؤلي وحدها

function query(table) {
  const filters = [];
  let kind = 'select';
  let payload = null;
  let single = false;
  let locked = false;
  const run = () => {
    const rows = tables[table] || (tables[table] = []);
    if (kind === 'insert') {
      rows.push(...[].concat(payload).map((row) => structuredClone(row)));
      return [].concat(payload);
    }
    const hit = rows.filter((row) => filters.every((match) => match(row)));
    if (kind === 'update') {
      for (const row of hit) {
        // مثل مشغّل updated_at في القاعدة: كل تحديث يغيّر القيمة.
        version += 1;
        Object.assign(row, structuredClone(payload), { updated_at: `v${version}` });
      }
    }
    return hit.map((row) => structuredClone(row));
  };
  const api = {
    select() { return api; },
    insert(value) { kind = 'insert'; payload = value; return api; },
    update(value) { kind = 'update'; payload = value; return api; },
    eq(column, value) {
      locked = locked || column === 'updated_at';
      filters.push((row) => row[column] === value);
      return api;
    },
    in(column, values) { filters.push((row) => values.includes(row[column])); return api; },
    not() { return api; },
    order() { return api; },
    limit() { return api; },
    maybeSingle() { single = true; return api; },
    then(resolve, reject) {
      try {
        if (failClaimWrites && locked && kind === 'update') {
          resolve({ data: null, error: { message: 'db down' } });
          return;
        }
        const data = run();
        resolve({ data: single ? data[0] || null : data, error: null });
      } catch (error) {
        reject(error);
      }
    },
  };
  return api;
}

const fakeSupabase = {
  from: query,
  rpc: async () => ({ data: null, error: null }),
};

const realCommon = require('../supabase_repo/common');
const findRow = (table, column, value) =>
  (tables[table] || []).find((row) => row[column] === value);
stub('../supabase_repo/common', {
  ...realCommon,
  assertSupabaseAdmin: () => fakeSupabase,
  resolvePhoneKey: async (phone) => String(phone || '').trim(),
  hasColumn: async () => true,
  selectSingle: async (table, column, value) =>
    structuredClone(findRow(table, column, value) || null),
  selectMany: async (table, filters = []) =>
    structuredClone(
      (tables[table] || []).filter((row) =>
        filters.every((f) => f.method !== 'eq' || row[f.column] === f.value),
      ),
    ),
  updateRow: async (table, column, value, payload) => {
    const { data } = await query(table).update(payload).eq(column, value);
    return data[0] || null;
  },
});

// ── الكباتن ─────────────────────────────────────────────────────────────────
const A = '+9647700000001';
const B = '+9647700000002';
const C = '+9647700000003';
const CUSTOMER = '+9647800000009';

let roster = [A, B, C];
let holdNextLookup = null; // يؤخّر بحث الكباتن التالي وحده
const nearby = async ({ excludeDriverIds = [] } = {}) => {
  const hold = holdNextLookup;
  holdNextLookup = null;
  await hold;
  const excluded = new Set(excludeDriverIds.flatMap(realCommon.getPhoneVariants));
  return roster
    .filter((phone) => !excluded.has(phone))
    .map((phone) => ({ phone, currentLat: 32.92, currentLng: 44.77 }));
};
stub('../domains/taxi/repository/driver_locations', {
  findNearbyDrivers: nearby,
  getActiveDriversByTaxiType: nearby,
  getActiveDriverPhonesByTaxiType: async () => [A, B, C],
  getFreshDriverLocation: async () => null,
});
stub('../services/feature_flags_service', {
  isExpandingTaxiSearchEnabled: async () => true,
  isExpandingTaxiSearchEnabledSync: () => true,
});
let designatedDrivers = [];
stub('../services/app_config_service', {
  getTaxiConfig: async () => ({ hurryBumpStep: 1000, maxHurryBumps: 10 }),
  getTaxiPricing: async () => ({}),
  getTaxiDeliveryConfig: async () => ({ designatedDriverPhones: designatedDrivers }),
  normalizePhoneLast10: (phone) => String(phone || '').replace(/\D/g, '').slice(-10),
});
stub('../lib/mapbox_road_distance', {
  roadDistanceKm: async () => null,
  roadDistancesKmBatch: async () => null,
  formatDriverAwayRoadAr: () => '',
});
stub('../lib/socket_broadcast', {
  socketBroadcast: async () => {},
  driverRoom: (phone) => `driver:${phone}`,
  customerRoom: (phone) => `customer:${phone}`,
  tripRoom: (id) => `trip:${id}`,
  adminOpsRoom: () => 'admin',
  driverTypeRoom: (type) => `drivers:${type}`,
});
const busy = require('../lib/taxi_driver_busy');
busy.filterOutBusyDrivers = async (list) => list;

// ── الإرسال ─────────────────────────────────────────────────────────────────
let pushes = [];
let sendBehaviour = async () => ({ sent: 1, failed: 0 });
stub('../push_events', {
  sendPushToPhone: async (phone, payload) => {
    if (phone === CUSTOMER) return { sent: 1, failed: 0 };
    pushes.push({ phone, title: payload.title, body: payload.body, data: payload.data });
    return sendBehaviour(phone);
  },
});
stub('../services/notification_delivery', {
  sendPushToTokensDirect: async () => ({ sent: 0, failed: 0, invalidTokens: [] }),
});
stub('../supabase_repo', {
  getDeviceTokensForPhone: async () => [],
  removeDeviceTokens: async () => {},
  selectMany: async () => [],
});

const repo = require('../domains/taxi/repository/taxi');

// ── أدوات الاختبار ──────────────────────────────────────────────────────────
function seedRequest(id, { ageMs = 0, payload = {}, columns = {} } = {}) {
  const createdAt = new Date(Date.now() - ageMs).toISOString();
  tables.taxi_requests.push({
    id,
    phone: CUSTOMER,
    status_key: 'pending',
    driver_phone: null,
    created_at: createdAt,
    updated_at: createdAt,
    request_payload: {
      id,
      createdAt,
      taxiType: 'economic',
      statusKey: 'pending',
      fare: 5000,
      pickupLat: 32.92,
      pickupLng: 44.77,
      rejectedByDriverIds: [],
      ...payload,
    },
    ...columns,
  });
}

const row = (id) => findRow('taxi_requests', 'id', id);
const pushedPhones = () => pushes.map((p) => p.phone).sort();

/** الإشعارات بعد الرد تُرسل في الخلفية — ننتظر حتى تنتهي. */
async function settle() {
  for (let i = 0; i < 40; i += 1) {
    await new Promise((resolve) => setImmediate(resolve));
  }
}

test.beforeEach(() => {
  for (const name of Object.keys(tables)) tables[name].length = 0;
  pushes = [];
  designatedDrivers = [];
  roster = [A, B, C];
  holdNextLookup = null;
  failClaimWrites = false;
  sendBehaviour = async () => ({ sent: 1, failed: 0 });
});

// ── (أ) الطلب لا يصل مرتين ──────────────────────────────────────────────────
test('دورتان متزامنتان: كل كابتن يصله الطلب مرة واحدة', async () => {
  seedRequest('twice-1');
  await Promise.all([repo.runExpandingSearchWaves(), repo.runExpandingSearchWaves()]);
  assert.deepEqual(pushedPhones(), [A, B, C]);
});

test('دورة تبدأ والإرسال السابق لم ينتهِ: لا تعيد إرسال شيء', async () => {
  seedRequest('slow-1');
  let release;
  const gate = new Promise((resolve) => { release = resolve; });
  sendBehaviour = async () => { await gate; return { sent: 1, failed: 0 }; };

  const first = repo.runExpandingSearchWaves();
  await settle();
  assert.equal(pushes.length, 3, 'الدورة الأولى عالقة في الإرسال');

  await repo.runExpandingSearchWaves();
  // حتى مع دخول موجة جديدة أثناء الإرسال لا يُعاد من حُجز.
  row('slow-1').request_payload.matchingWaveIndex = -1;
  await repo.runExpandingSearchWaves();
  assert.equal(pushes.length, 3);

  release();
  await first;
});

test('من فشل إرساله يعود للموجة التالية — حتى الأخيرة — ولا يعاد الناجحون', async () => {
  seedRequest('fail-1', { ageMs: 200_000 });
  sendBehaviour = async (phone) =>
    phone === B ? { sent: 0, failed: 1 } : { sent: 1, failed: 0 };
  await repo.runExpandingSearchWaves();
  assert.deepEqual(pushedPhones(), [A, B, C]);
  assert.deepEqual([...row('fail-1').request_payload.notifiedDriverPhones].sort(), [A, C]);

  pushes = [];
  sendBehaviour = async () => ({ sent: 1, failed: 0 });
  await repo.runExpandingSearchWaves();
  assert.deepEqual(pushedPhones(), [B]);

  pushes = [];
  await repo.runExpandingSearchWaves();
  assert.equal(pushes.length, 0);
});

test('توصيل البازار: السائق المحدد يصله الطلب مرة واحدة لا في كل موجة', async () => {
  designatedDrivers = [A, B];
  seedRequest('bazaar-1', { payload: { serviceKind: 'taxi_delivery' } });
  await repo.runExpandingSearchWaves();
  row('bazaar-1').request_payload.matchingWaveIndex = -1; // موجة تالية
  await repo.runExpandingSearchWaves();
  assert.deepEqual(pushedPhones(), [A, B]);
});

test('الرافض يبقى مستبعداً ولو خُزّن رقمه بصيغة أخرى', async () => {
  tables.driver_profiles.push({
    phone: '07700000003',
    latitude: 32.92,
    longitude: 44.77,
    profile_payload: {},
    is_approved: true,
    available: true,
    is_suspended: false,
  });
  const found = await repo.getNearbyDrivers(32.92, 44.77, 'economic', [A, B, C], 5);
  assert.deepEqual(found, []);
});

// ── (ب) رفع الأجرة والتحويل وإعادة الإرسال ──────────────────────────────────
test('رفع الأجرة يُشعِر من وصلهم سابقاً مرة واحدة ويستبعد الرافض', async () => {
  seedRequest('bump-1');
  await repo.runExpandingSearchWaves();
  row('bump-1').request_payload.rejectedByDriverIds = [C];
  pushes = [];

  await repo.bumpCustomerTaxiFare(CUSTOMER, 'bump-1');
  await settle();
  assert.deepEqual(pushedPhones(), [A, B]);
  assert.equal(pushes[0].data.eventKey, 'taxi:hurry_bump');
  assert.equal(pushes[0].data.fare, '6000');

  pushes = [];
  await repo.runExpandingSearchWaves();
  assert.equal(pushes.length, 0);

  // صندوق الإشعارات لا يبتلع التنبيه المجدَّد.
  const keys = tables.user_notifications.filter((n) => n.phone === A).map((n) => n.event_key);
  assert.deepEqual(keys, ['taxi:pool_new:bump-1', 'taxi:hurry_bump:bump-1:1']);
});

test('موجة تمرّ أثناء بحث رفع الأجرة لا تبتلع إشعار الرفع', async () => {
  roster = [A, B];
  seedRequest('race-1', { ageMs: 40_000 });
  await repo.runExpandingSearchWaves();
  pushes = [];

  let release;
  holdNextLookup = new Promise((resolve) => { release = resolve; });
  await repo.bumpCustomerTaxiFare(CUSTOMER, 'race-1');
  await settle();
  assert.equal(pushes.length, 0, 'بحث الرفع لم ينتهِ بعد');

  roster = [A, B, C]; // كابتن دخل النطاق
  row('race-1').request_payload.matchingWaveIndex = -1; // حدّ موجة جديدة
  await repo.runExpandingSearchWaves();
  assert.deepEqual(pushedPhones(), [C], 'الموجة تلتقط الجديد وحده');

  release();
  await settle();
  for (const phone of [A, B]) {
    const got = pushes.filter((p) => p.phone === phone).map((p) => p.data.eventKey);
    assert.deepEqual(got, ['taxi:hurry_bump']);
  }
});

test('من لم يبلغه إشعار الرفع (خارج النطاق حينها) تلتقطه موجة لاحقة', async () => {
  seedRequest('later-1', { ageMs: 40_000 });
  await repo.runExpandingSearchWaves();
  pushes = [];

  roster = [A, B];
  await repo.bumpCustomerTaxiFare(CUSTOMER, 'later-1');
  await settle();
  assert.deepEqual(pushedPhones(), [A, B]);

  pushes = [];
  roster = [A, B, C];
  row('later-1').request_payload.matchingWaveIndex = -1;
  await repo.runExpandingSearchWaves();
  assert.deepEqual(pushedPhones(), [C]);
});

test('رفعات متتالية تُدمج: إشعار فوري ثم واحد بآخر أجرة', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  seedRequest('storm-1', { ageMs: 40_000 });

  for (let i = 0; i < 5; i += 1) {
    await repo.bumpCustomerTaxiFare(CUSTOMER, 'storm-1');
    await settle();
  }
  assert.deepEqual(pushedPhones(), [A, B, C]);
  assert.equal(pushes[0].data.fare, '6000');

  pushes = [];
  t.mock.timers.tick(30_000);
  await settle();
  assert.deepEqual(pushedPhones(), [A, B, C]);
  assert.equal(pushes[0].data.fare, '10000');

  pushes = [];
  t.mock.timers.tick(30_000);
  await settle();
  assert.equal(pushes.length, 0);
});

test('رفعة لطلب قُبل أثناء مهلة الدمج لا تُرسل', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  seedRequest('taken-1');
  await repo.bumpCustomerTaxiFare(CUSTOMER, 'taken-1');
  await settle();
  await repo.bumpCustomerTaxiFare(CUSTOMER, 'taken-1');
  row('taken-1').status_key = 'accepted';
  pushes = [];
  t.mock.timers.tick(30_000);
  await settle();
  assert.equal(pushes.length, 0);
});

test('تحويل الرحلة يُشعِر السابقين من جديد عدا المحوِّل والرافض', async () => {
  seedRequest('move-1', { ageMs: 60_000 });
  await repo.runExpandingSearchWaves();
  Object.assign(row('move-1'), { status_key: 'accepted', driver_phone: A });
  row('move-1').request_payload.rejectedByDriverIds = [C];
  pushes = [];

  await repo.transferTaxiRequest(A, 'move-1');
  await settle();
  assert.deepEqual(pushedPhones(), [B]);

  pushes = [];
  await repo.runExpandingSearchWaves();
  assert.equal(pushes.length, 0);

  const keys = tables.user_notifications.filter((n) => n.phone === B).map((n) => n.event_key);
  assert.deepEqual(keys, ['taxi:pool_new:move-1', 'taxi:pool_new:move-1:1']);
});

test('إعادة الإرسال من الإدارة تُشعِر السابقين عدا الكابتن المسحوبة منه', async () => {
  seedRequest('admin-1', { ageMs: 60_000 });
  await repo.runExpandingSearchWaves();
  Object.assign(row('admin-1'), { status_key: 'accepted', driver_phone: B });
  pushes = [];

  await repo.adminRematchTaxiRequest('admin-1', {});
  await settle();
  assert.deepEqual(pushedPhones(), [A, C]);
});

test('تعذّر كتابة الحجز لا يُسقط الإشعار ولا يرمي — للموجة ولرفع الأجرة', async (t) => {
  t.mock.method(console, 'error', () => {});
  seedRequest('down-1', { ageMs: 40_000 });
  failClaimWrites = true;
  await repo.runExpandingSearchWaves();
  assert.deepEqual(pushedPhones(), [A, B, C]);
  assert.equal(row('down-1').request_payload.notifiedDriverPhones, undefined);

  // ما لم يُحفظ يُعاد في الدورة التالية (كما قبل الإصلاح): تكرار أهون من ضياع.
  pushes = [];
  await repo.runExpandingSearchWaves();
  assert.deepEqual(pushedPhones(), [A, B, C]);

  pushes = [];
  await repo.bumpCustomerTaxiFare(CUSTOMER, 'down-1');
  for (let i = 0; i < 100 && pushes.length < 3; i += 1) {
    await new Promise((resolve) => setTimeout(resolve, 50));
  }
  assert.deepEqual(pushedPhones(), [A, B, C]);
  assert.equal(pushes[0].data.eventKey, 'taxi:hurry_bump');
});
