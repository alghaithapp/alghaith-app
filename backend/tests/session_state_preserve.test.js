'use strict';
const test = require('node:test');
const assert = require('node:assert');

// صف app_state مزيّف؛ merge_app_state يحذف مفاتيح السيرفر كما في قاعدة البيانات.
let row;
const common = require('../supabase_repo/common');
common.resolvePhoneKey = async (p) => p;
common.selectSingleByPhone = async (table) => {
  await new Promise((r) => setImmediate(r));
  return table === 'app_state' ? row && { ...row } : { id: '1' };
};
common.assertSupabaseAdmin = () => ({
  rpc: async (_name, { p_state: p }) => {
    await new Promise((r) => setImmediate(r));
    const { sessionEpoch, revokedSessions, ...rest } = row?.state || {};
    row = { state: { ...rest, ...p } };
    return { data: row.state, error: null };
  },
  from: () => ({
    upsert: async (payload) => {
      await new Promise((r) => setImmediate(r));
      row = payload;
      return { error: null };
    },
  }),
});
const users = require('../supabase_repo/users');
const PHONE = '9647700000001';
const until = Math.floor(Date.now() / 1000) + 1000;

test('حفظ إعدادات المستخدم لا يمسح إلغاء الجلسات ولا epoch', async () => {
  row = { state: { lang: 'ar', sessionEpoch: 3, revokedSessions: { a: until } } };
  await users.saveUserState(PHONE, { darkMode: true });
  assert.equal(row.state.darkMode, true);
  assert.equal(row.state.sessionEpoch, 3);
  assert.deepEqual(row.state.revokedSessions, { a: until });
});

test('حفظ وخروج متزامنان لا يُضيّعان بعضهما', async () => {
  row = { state: { revokedSessions: { a: until } } };
  await Promise.all([
    users.saveUserState(PHONE, { darkMode: true }),
    users.revokeSessionState(PHONE, 'b', until),
    users.saveUserState(PHONE, { lang: 'ku' }),
    users.revokeSessionState(PHONE, 'c', until),
  ]);
  assert.deepEqual(Object.keys(row.state.revokedSessions).sort(), ['a', 'b', 'c']);
  assert.equal(row.state.darkMode, true);
  assert.equal(row.state.lang, 'ku');
});

test('المنتهي يُنظَّف، وتجاوز الحد يُلغي كل الجلسات بدل إسقاط إلغاء', async () => {
  row = { state: { revokedSessions: { old: 1 } } };
  await users.revokeSessionState(PHONE, 'n', until);
  assert.deepEqual(row.state.revokedSessions, { n: until });
  row = { state: { revokedSessions: Object.fromEntries(Array.from({ length: 100 }, (_, i) => [`s${i}`, until])) } };
  await users.revokeSessionState(PHONE, 'x', until);
  assert.equal(row.state.sessionEpoch, 1);
});
