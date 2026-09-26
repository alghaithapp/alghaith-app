'use strict';
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const adminSrc = fs.readFileSync(
  path.join(__dirname, '..', 'supabase_repo', 'admin.js'),
  'utf8',
);

// نستخرج دالة syncOperatorSuspendAndForceOffline فقط
function extractFunction(src, name) {
  const start = src.indexOf(`async function ${name}(`);
  assert.ok(start >= 0, `${name} غير موجودة`);
  const next = src.indexOf('\nasync function ', start + 10);
  return src.slice(start, next > 0 ? next : undefined);
}

const fn = extractFunction(adminSrc, 'syncOperatorSuspendAndForceOffline');

test('مسار الإيقاف لا ينشئ ملف سائق جديد (يستخدم updateRow فقط)', () => {
  assert.ok(
    fn.includes("updateRow('driver_profiles'"),
    'يجب استخدام updateRow لتحديث driver_profiles',
  );
  assert.ok(
    fn.includes("updateRow('courier_profiles'"),
    'يجب استخدام updateRow لتحديث courier_profiles',
  );
  assert.ok(
    !fn.includes('saveDriverProfile('),
    'ممنوع استدعاء saveDriverProfile داخل مسار الإيقاف (يقوم بـ upsert)',
  );
  assert.ok(
    !fn.includes('saveCourierProfile('),
    'ممنوع استدعاء saveCourierProfile داخل مسار الإيقاف (يقوم بـ upsert)',
  );
});

test('مسار الإيقاف لا يغيّر دور المستخدم في app_users', () => {
  assert.ok(
    !fn.includes("account_type: 'driver'"),
    'مسار الإيقاف لا يجوز أن يكتب account_type = driver',
  );
  assert.ok(
    !fn.includes("role: 'driver'"),
    'مسار الإيقاف لا يجوز أن يكتب role = driver',
  );
  assert.ok(
    !fn.includes("from('app_users')"),
    'مسار الإيقاف لا يجوز أن يعدّل app_users إطلاقاً',
  );
});

test('مسار الإيقاف يضبط is_suspended و available بشكل صحيح', () => {
  assert.ok(fn.includes('is_suspended: Boolean(isSuspended)'));
  assert.ok(fn.includes('available: isSuspended ? false : true'));
});

// تذكير: saveDriverProfile نفسه يحتوي التحديث الجانبي الخطير —
// يجب ألا يُستدعى من أي مسار حظر.
test('saveDriverProfile يكتب app_users.role=driver (سبب المشكلة) — موثّق', () => {
  const opSrc = fs.readFileSync(
    path.join(__dirname, '..', 'supabase_repo', 'operator_profiles.js'),
    'utf8',
  );
  assert.ok(
    opSrc.includes("update({ role: 'driver', account_type: 'driver' })"),
    'السلوك المتوقع في saveDriverProfile تغيّر — راجع callers مرة أخرى',
  );
});
