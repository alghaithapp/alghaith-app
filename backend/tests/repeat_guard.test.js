/** حارس التكرار: يوقف حلقات الهواتف القديمة دون أن يمس الاستخدام العادي. */
const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const express = require('express');
const { createRepeatGuard, FREE_REPEATS } = require('../lib/repeat_guard');

async function setup(t, handler) {
  const clock = { at: 1_000_000 };
  const hits = [];
  const app = express();
  app.use(express.json());
  app.use('/db', (req, _res, next) => {
    req.authPhone = req.headers['x-phone'];
    next();
  });
  app.use('/db', createRepeatGuard({ now: () => clock.at, replayDelayMs: 0 }));
  app.use('/db', async (req, res) => {
    hits.push({ method: req.method, path: req.path, body: req.body, phone: req.authPhone });
    if (handler) return handler(req, res, hits.length);
    return res.json({ success: true, n: hits.length });
  });
  const server = http.createServer(app).listen(0);
  await new Promise((r) => server.once('listening', r));
  t.after(() => server.close());
  const call = async (method, path, body, phone = 'a') => {
    const res = await fetch(`http://127.0.0.1:${server.address().port}/db${path}`, {
      method,
      headers: { 'Content-Type': 'application/json', 'x-phone': phone, Connection: 'close' },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, body: await res.json() };
  };
  return { clock, hits, call };
}

const ONLINE = { isOnline: true, manual: true };
const OFFLINE = { isOnline: false, manual: true };
const times = async (n, fn) => {
  let last;
  for (let i = 0; i < n; i += 1) last = await fn();
  return last;
};

test('الاستخدام العادي يصل كله للخادم', async (t) => {
  const { call, hits } = await setup(t);
  await times(FREE_REPEATS, () => call('POST', '/taxi/driver-status', ONLINE));
  assert.equal(hits.length, FREE_REPEATS);
});

test('حلقة التكرار: طلب واحد يُنفَّذ والباقي يأخذ الرد نفسه', async (t) => {
  const { call, hits, clock } = await setup(t);
  const last = await times(40, () => call('POST', '/taxi/driver-status', ONLINE));
  assert.equal(hits.length, FREE_REPEATS + 1);
  assert.deepEqual(last, { status: 200, body: { success: true, n: FREE_REPEATS + 1 } });
  // يتجدد فعلياً كل نصف دقيقة، فلا يُعتبر السائق غير متصل.
  clock.at += 31_000;
  await times(10, () => call('POST', '/taxi/driver-status', ONLINE));
  assert.ok(hits.length > FREE_REPEATS + 1);
});

test('الطلبات المتزامنة تنتظر التنفيذ الجاري', async (t) => {
  const { call, hits } = await setup(t, async (_req, res, n) => {
    await new Promise((r) => setTimeout(r, 60));
    res.json({ n });
  });
  const out = await Promise.all(Array.from({ length: 30 }, () => call('GET', '/taxi/incoming-requests?lat=1')));
  assert.equal(hits.length, FREE_REPEATS + 1);
  assert.ok(out.every((r) => r.status === 200));
});

test('تغيير الحالة لا يُهمل أبداً: متصل ثم غير متصل ثم متصل', async (t) => {
  const { call, hits } = await setup(t);
  await times(20, () => call('POST', '/taxi/driver-status', ONLINE));
  await call('POST', '/taxi/driver-status', OFFLINE);
  await call('POST', '/taxi/driver-status', ONLINE);
  assert.deepEqual(hits.slice(-2).map((h) => h.body), [OFFLINE, ONLINE]);
});

test('حذف التوكن ثم تسجيله من جديد يصل للخادم', async (t) => {
  const { call, hits } = await setup(t);
  await times(20, () => call('PUT', '/device-token', { token: 'x' }));
  await call('DELETE', '/device-token', { token: 'x' });
  await call('PUT', '/device-token', { token: 'x' });
  assert.deepEqual(hits.slice(-2).map((h) => h.method), ['DELETE', 'PUT']);
});

test('القراءة تتجدد خلال 5 ثوانٍ', async (t) => {
  const { call, hits, clock } = await setup(t);
  await times(20, () => call('GET', '/taxi/incoming-requests'));
  clock.at += 5_100;
  await call('GET', '/taxi/incoming-requests');
  assert.equal(hits.length, FREE_REPEATS + 2);
});

test('الرد الفاشل أو المؤجل لا يُحفظ', async (t) => {
  const { call, hits } = await setup(t, (_req, res, n) =>
    n % 2 ? res.status(500).json({ message: 'x' }) : res.json({ success: false, deferred: true }),
  );
  await times(12, () => call('PUT', '/device-token', { token: 'x' }));
  assert.equal(hits.length, 12);
});

test('كل مستخدم مستقل، والمسارات الأخرى لا تُمس', async (t) => {
  const { call, hits } = await setup(t);
  await times(20, () => call('GET', '/voice/pending', undefined, 'a'));
  await call('GET', '/voice/pending', undefined, 'b');
  assert.equal(hits.at(-1).phone, 'b');
  const before = hits.length;
  await times(20, () => call('POST', '/taxi/driver-location', { lat: 1 }));
  assert.equal(hits.length, before + 20);
});

test('حلقة مستمرة دقيقة كاملة: تنفيذ واحد كل نصف دقيقة تقريباً', async (t) => {
  const { call, hits, clock } = await setup(t);
  for (let i = 0; i < 120; i += 1) {
    await call('POST', '/taxi/driver-status', ONLINE);
    clock.at += 500;
  }
  assert.ok(hits.length <= FREE_REPEATS + 2, `hits=${hits.length}`);
});
