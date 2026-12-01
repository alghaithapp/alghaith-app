'use strict';
process.env.SESSION_SECRET = 'test-secret-for-unit-tests-only';
const test = require('node:test');
const assert = require('node:assert');
const crypto = require('crypto');
const http = require('node:http');
const express = require('express');

const DAY = 86400;
const now = () => Math.floor(Date.now() / 1000);

// حالة قاعدة البيانات المزيّفة
let db;
const users = require('../supabase_repo/users');
const common = require('../supabase_repo/common');
common.resolvePhoneKey = async (p) => p;
const raw = (p) => db.state[p] || {};
users.getUserGateState = async (p) => {
  if (db.down) throw new Error('db down');
  return {
    accountSuspended: !!raw(p).suspended,
    accountSuspendedReason: '',
    accountSuspendedScope: raw(p).scope || 'all',
    sessionEpoch: raw(p).epoch || 0,
    revokedSessions: raw(p).revoked || {},
  };
};
users.revokeSessionState = async (p, sid, until) => {
  db.state[p] = { ...raw(p), revoked: { ...raw(p).revoked, [sid]: until } };
};
users.isAdminAccount = async (p) => {
  if (db.down) throw new Error('db down');
  return db.admins.includes(p);
};
users.getAppUser = async () => (db.deleted ? null : { id: '1' });
const repo = require('../supabase_repo');
repo.ensureAppUser = async () => ({ id: '1' });

const { base64UrlEncode, verifySessionToken } = require('../lib/session');
const gateLib = require('../lib/session_gate');
const app = express();
app.use(express.json());
app.use('/auth', require('../routes/auth'));
let server;
let base;
test.before(async () => {
  server = http.createServer(app);
  await new Promise((r) => server.listen(0, r));
  base = `http://127.0.0.1:${server.address().port}/auth`;
});
test.after(() => server.close());

const PHONE = '9647700000001';
test.beforeEach(() => {
  db = { state: {}, admins: [], down: false, deleted: false };
  gateLib.invalidateSessionGate(PHONE);
});

function sign(payload) {
  const enc = base64UrlEncode(JSON.stringify({ phone: PHONE, ...payload }));
  const sig = crypto.createHmac('sha256', process.env.SESSION_SECRET).update(enc).digest();
  return `${enc}.${base64UrlEncode(sig)}`;
}
/** توكن قديم (30 يوماً) صدر قبل ageDays. */
const legacy = (ageDays, extra = {}) =>
  sign({ iat: now() - ageDays * DAY, exp: now() + (30 - ageDays) * DAY, ...extra });
async function call(path, token) {
  const res = await fetch(`${base}${path}`, { method: 'POST', headers: { Authorization: `Bearer ${token}` } });
  return { status: res.status, body: await res.json() };
}
const days = (token) => Math.round((verifySessionToken(token).exp - now()) / DAY);

test('توكن منتهٍ منذ أشهر يُجدَّد لـ180 يوماً', async () => {
  const r = await call('/upgrade-session', legacy(100));
  assert.equal(r.status, 200);
  assert.equal(days(r.body.token), 180);
  assert.ok(r.body.expiresInSeconds > 179 * DAY);
});
test('الغياب أكثر من 180 يوماً يحتاج رمزاً', async () => {
  assert.equal((await call('/upgrade-session', legacy(181))).status, 401);
});
test('التوقيع المزوّر مرفوض', async () => {
  const t = legacy(40);
  assert.equal((await call('/upgrade-session', `${t.slice(0, -4)}AAAA`)).status, 401);
});
test('المشرف: التجديد لا يمدّد بعد 30 يوماً من الدخول', async () => {
  db.admins = [PHONE];
  const r = await call('/upgrade-session', legacy(10));
  assert.equal(days(r.body.token), 20);
  const again = await call('/upgrade-session', r.body.token);
  assert.equal(days(again.body.token), 20);
  assert.equal((await call('/upgrade-session', legacy(31))).status, 401);
});
test('الخروج يلغي هذا الجهاز وكل توكناته المجدَّدة فقط', async () => {
  const deviceA = legacy(40);
  const deviceB = legacy(41);
  const renewedA = (await call('/upgrade-session', deviceA)).body.token;
  assert.equal((await call('/logout', renewedA)).status, 200);
  for (const t of [deviceA, renewedA]) assert.equal((await call('/upgrade-session', t)).status, 401);
  assert.equal((await call('/upgrade-session', deviceB)).status, 200);
});
test('توكن ملغى عبر epoch لا يُجدَّد', async () => {
  db.state[PHONE] = { epoch: 2 };
  assert.equal((await call('/upgrade-session', legacy(1, { se: 1 }))).status, 401);
  assert.equal((await call('/upgrade-session', legacy(1, { se: 2 }))).status, 200);
});
test('المحظور لا يُجدَّد، وحظر التكسي وحده لا يُخرج من التطبيق', async () => {
  db.state[PHONE] = { suspended: true };
  const r = await call('/upgrade-session', legacy(40));
  assert.equal(r.status, 403);
  assert.equal(r.body.code, 'ACCOUNT_BLOCKED');
  db.state[PHONE] = { suspended: true, scope: 'taxi' };
  gateLib.invalidateSessionGate(PHONE);
  assert.equal((await call('/upgrade-session', legacy(40))).status, 200);
});
test('عطل قاعدة البيانات = 503 لا 401', async () => {
  db.down = true;
  assert.equal((await call('/upgrade-session', legacy(40))).status, 503);
});
test('توكن الكاشير لا يتحوّل إلى جلسة صاحب المتجر', async () => {
  for (const p of ['/upgrade-session', '/exchange-session'])
    assert.equal((await call(p, legacy(1, { typ: 'kashier' }))).status, 401);
});
test('الحساب المحذوف لا يعود بالتجديد؛ والدخول الجديد مسموح', async () => {
  db.deleted = true;
  assert.equal((await call('/upgrade-session', legacy(40))).status, 401);
  assert.equal((await call('/upgrade-session', legacy(0))).status, 200);
});
