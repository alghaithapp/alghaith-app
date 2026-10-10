/**
 * أكواد الدخول اليدوية للأرقام المحلية التي تبدأ بـ 09.
 *
 * لا يُستخدم OTPIQ لهذه الأرقام. يُنشئ Backend رمزاً عشوائياً، يخزّنه
 * مشفّراً، ويعرضه للأدمن الذي يرسله لصاحب الرقم يدوياً.
 */

const {
  createCipheriv,
  createDecipheriv,
  createHash,
  randomBytes,
  randomInt,
  randomUUID,
  timingSafeEqual,
} = require('crypto');

const {
  nowIso,
  selectMany,
  selectSingle,
  saveRow,
  updateRow,
} = require('./common');
const { assertAdminAccess } = require('./users');

const AUTH_PHONE_VERIFICATIONS_TABLE = 'auth_phone_verification_requests';
const TTL_MS = 15 * 60 * 1000;
const MAX_ATTEMPTS = 5;
const CODE_LENGTH = 6;

function encryptionKey() {
  const secret = String(
    process.env.AUTH_PHONE_VERIFICATION_SECRET ||
      process.env.SESSION_SECRET ||
      process.env.GLOBAL_STORE_VERIFICATION_SECRET ||
      ''
  ).trim();
  return createHash('sha256')
    .update(secret || 'alghaith-local-auth-phone-verification')
    .digest();
}

function encryptCode(code) {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', encryptionKey(), iv);
  const encrypted = Buffer.concat([cipher.update(String(code), 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  return [iv, tag, encrypted].map((part) => part.toString('base64url')).join('.');
}

function decryptCode(value) {
  try {
    const [ivRaw, tagRaw, encryptedRaw] = String(value || '').split('.');
    if (!ivRaw || !tagRaw || !encryptedRaw) return '';
    const decipher = createDecipheriv(
      'aes-256-gcm',
      encryptionKey(),
      Buffer.from(ivRaw, 'base64url')
    );
    decipher.setAuthTag(Buffer.from(tagRaw, 'base64url'));
    return Buffer.concat([
      decipher.update(Buffer.from(encryptedRaw, 'base64url')),
      decipher.final(),
    ]).toString('utf8');
  } catch (_) {
    return '';
  }
}

function generateCode() {
  return String(randomInt(0, 10 ** CODE_LENGTH)).padStart(CODE_LENGTH, '0');
}

/**
 * كود ثابت اختياري لأرقام يدوية محددة عبر البيئة:
 * MANUAL_AUTH_FIXED_CODES='09900000777:246810,07700001111:112233'
 * المطابقة بآخر 9 خانات — تعمل للصيغتين المحلية والدولية.
 */
function fixedCodeForPhone(canonicalPhone) {
  const raw = String(process.env.MANUAL_AUTH_FIXED_CODES || '').trim();
  if (!raw) return '';
  const phone = phoneDigits(canonicalPhone);
  if (!phone) return '';
  for (const pair of raw.split(/[,;\s]+/)) {
    const [p, c] = String(pair || '').split(':');
    const pDigits = phoneDigits(p);
    const code = String(c || '').replace(/\D/g, '');
    if (!pDigits || code.length !== CODE_LENGTH) continue;
    const suffix = pDigits.slice(-9);
    if (phone.endsWith(suffix) || pDigits.endsWith(phone.slice(-9))) {
      return code;
    }
  }
  return '';
}

function codesMatch(expected, actual) {
  const left = Buffer.from(String(expected || ''), 'utf8');
  const right = Buffer.from(String(actual || ''), 'utf8');
  return left.length === right.length && timingSafeEqual(left, right);
}

function phoneDigits(phone) {
  return String(phone || '').replace(/\D/g, '');
}

/**
 * الأرقام التي تبدأ محلياً بـ 09، أو الصيغة الدولية المكافئة 98…
 * مع دعم توافق مع النسخة القديمة التي كانت تضيف 964.
 */
function isManualAuthPhone(phone) {
  const digits = phoneDigits(phone);
  return /^09\d{9}$/.test(digits) || /^989\d{9}$/.test(digits) || /^9649\d{9}$/.test(digits);
}

function serializeForAdmin(row) {
  return {
    id: row.id,
    phone: row.phone,
    phoneDisplay: row.phone_display || row.phone,
    channel: row.channel || 'sms',
    code: decryptCode(row.code_ciphertext),
    codeLast4: row.code_last4,
    status: row.status,
    attempts: Number(row.attempts || 0),
    maxAttempts: MAX_ATTEMPTS,
    expiresAt: row.expires_at,
    sentAt: row.sent_at,
    createdAt: row.created_at,
  };
}

function displayPhoneForAdmin(value, canonical) {
  const raw = String(value || canonical || '').trim();
  const digits = phoneDigits(raw);
  if (/^9649\d{9}$/.test(digits) && canonical.startsWith('98')) {
    return `0${canonical.slice(2)}`;
  }
  return raw;
}

async function createAuthPhoneVerification(phone, options = {}) {
  const canonical = phoneDigits(phone);
  if (!isManualAuthPhone(canonical)) {
    throw new Error('هذا الرقم لا يستخدم الكود اليدوي.');
  }

  const recent = await selectMany(
    AUTH_PHONE_VERIFICATIONS_TABLE,
    [{ method: 'eq', column: 'phone', value: canonical }],
    { column: 'created_at', ascending: false },
    1
  );
  if (
    recent[0]?.created_at &&
    Date.now() - new Date(recent[0].created_at).getTime() < 60_000
  ) {
    throw new Error('انتظر دقيقة قبل طلب رمز جديد.');
  }

  const oldRequests = await selectMany(
    AUTH_PHONE_VERIFICATIONS_TABLE,
    [
      { method: 'eq', column: 'phone', value: canonical },
      { method: 'eq', column: 'status', value: 'pending' },
    ],
    null,
    20
  );
  for (const oldRequest of oldRequests) {
    await updateRow(AUTH_PHONE_VERIFICATIONS_TABLE, 'id', oldRequest.id, {
      status: 'expired',
      updated_at: nowIso(),
    });
  }

  const code = fixedCodeForPhone(canonical) || generateCode();
  const expiresAt = new Date(Date.now() + TTL_MS).toISOString();
  const row = {
    id: `auth-phone-verification-${randomUUID()}`,
    phone: canonical,
    phone_display: displayPhoneForAdmin(options.displayPhone || phone, canonical),
    channel: String(options.channel || 'sms').trim().toLowerCase() || 'sms',
    code_ciphertext: encryptCode(code),
    code_last4: code.slice(-4),
    status: 'pending',
    attempts: 0,
    expires_at: expiresAt,
    created_at: nowIso(),
    updated_at: nowIso(),
  };
  const saved = await saveRow(AUTH_PHONE_VERIFICATIONS_TABLE, row, 'id');
  return {
    success: true,
    manual: true,
    requestId: saved.id,
    phone: row.phone_display,
    expiresAt,
    message: 'تم إنشاء كود يدوي. سيرسله الأدمن إلى رقمك.',
  };
}

async function verifyAuthPhoneCode(phone, code) {
  const canonical = phoneDigits(phone);
  if (!isManualAuthPhone(canonical)) {
    throw new Error('هذا الرقم لا يستخدم الكود اليدوي.');
  }
  const normalizedCode = String(code || '').replace(/\D/g, '');
  if (normalizedCode.length !== CODE_LENGTH) {
    throw new Error('أدخل رمز التحقق المكوّن من 6 أرقام.');
  }

  const rows = await selectMany(
    AUTH_PHONE_VERIFICATIONS_TABLE,
    [
      { method: 'eq', column: 'phone', value: canonical },
      { method: 'eq', column: 'status', value: 'pending' },
    ],
    { column: 'created_at', ascending: false },
    1
  );
  const request = rows[0];
  if (!request) throw new Error('لا يوجد طلب كود. اطلب رمزاً جديداً.');

  if (new Date(request.expires_at).getTime() <= Date.now()) {
    await updateRow(AUTH_PHONE_VERIFICATIONS_TABLE, 'id', request.id, {
      status: 'expired',
      updated_at: nowIso(),
    });
    throw new Error('انتهت صلاحية الكود. اطلب رمزاً جديداً.');
  }

  const attempts = Number(request.attempts || 0);
  if (attempts >= MAX_ATTEMPTS) {
    await updateRow(AUTH_PHONE_VERIFICATIONS_TABLE, 'id', request.id, {
      status: 'expired',
      updated_at: nowIso(),
    });
    throw new Error('انتهت عدد المحاولات. اطلب رمزاً جديداً.');
  }

  const expected = decryptCode(request.code_ciphertext);
  if (!expected || !codesMatch(expected, normalizedCode)) {
    const nextAttempts = attempts + 1;
    await updateRow(AUTH_PHONE_VERIFICATIONS_TABLE, 'id', request.id, {
      attempts: nextAttempts,
      status: nextAttempts >= MAX_ATTEMPTS ? 'expired' : 'pending',
      updated_at: nowIso(),
    });
    throw new Error(
      nextAttempts >= MAX_ATTEMPTS
        ? 'انتهت عدد المحاولات. اطلب رمزاً جديداً.'
        : 'الكود غير صحيح. حاول مرة أخرى.'
    );
  }

  const verifiedAt = nowIso();
  await updateRow(AUTH_PHONE_VERIFICATIONS_TABLE, 'id', request.id, {
    status: 'verified',
    verified_at: verifiedAt,
    updated_at: verifiedAt,
  });
  return { success: true, manual: true };
}

async function listPendingAuthPhoneVerifications(adminPhone) {
  await assertAdminAccess(adminPhone);
  const rows = await selectMany(
    AUTH_PHONE_VERIFICATIONS_TABLE,
    [{ method: 'eq', column: 'status', value: 'pending' }],
    { column: 'created_at', ascending: false },
    200
  );
  return rows.map(serializeForAdmin);
}

async function markAuthPhoneVerificationSent(adminPhone, requestId) {
  await assertAdminAccess(adminPhone);
  const id = String(requestId || '').trim();
  const request = await selectSingle(AUTH_PHONE_VERIFICATIONS_TABLE, 'id', id);
  if (!request) throw new Error('طلب الكود غير موجود.');
  if (request.status !== 'pending') throw new Error('طلب الكود لم يعد معلّقاً.');
  const updated = await updateRow(AUTH_PHONE_VERIFICATIONS_TABLE, 'id', id, {
    sent_at: nowIso(),
    updated_at: nowIso(),
  });
  return serializeForAdmin(updated);
}

module.exports = {
  AUTH_PHONE_VERIFICATIONS_TABLE,
  isManualAuthPhone,
  createAuthPhoneVerification,
  verifyAuthPhoneCode,
  listPendingAuthPhoneVerifications,
  markAuthPhoneVerificationSent,
};
