/**
 * Al-Ghaith Auth Worker - Cloudflare Worker for OTP via OTPIQ
 */

const encoder = new TextEncoder();
const MAX_UPLOAD_BYTES = 40 * 1024 * 1024;

function normalizePublicBase(env, requestUrl) {
  const configured = String(env.R2_PUBLIC_BASE_URL || '').trim().replace(/\/+$/, '');
  if (configured) return configured;
  return new URL(requestUrl).origin;
}

function buildObjectPath(bucket, fileName) {
  return `${bucket}/${fileName}`;
}

function buildPublicImageUrl(publicBase, objectPath, useMediaPrefix) {
  const base = String(publicBase || '').replace(/\/+$/, '');
  const path = String(objectPath || '').replace(/^\/+/, '');
  return useMediaPrefix ? `${base}/media/${path}` : `${base}/${path}`;
}

async function uploadImageToR2(env, objectPath, body, contentType) {
  if (!env.IMAGES_BUCKET) return false;
  await env.IMAGES_BUCKET.put(objectPath, body, {
    httpMetadata: {
      contentType: contentType || 'image/jpeg',
      cacheControl: 'public, max-age=31536000, immutable',
    },
  });
  return true;
}

async function uploadImageToSupabase(env, objectPath, body, contentType) {
  let supabaseUrl = env.SUPABASE_URL;
  if (!supabaseUrl || !env.SUPABASE_SERVICE_ROLE_KEY) return null;
  if (supabaseUrl.endsWith('/rest/v1/')) {
    supabaseUrl = supabaseUrl.replace('/rest/v1/', '');
  } else if (supabaseUrl.endsWith('/rest/v1')) {
    supabaseUrl = supabaseUrl.replace('/rest/v1', '');
  }
  if (supabaseUrl.endsWith('/')) {
    supabaseUrl = supabaseUrl.slice(0, -1);
  }

  const uploadUrl = `${supabaseUrl}/storage/v1/object/${objectPath}`;
  const uploadResponse = await fetch(uploadUrl, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${env.SUPABASE_SERVICE_ROLE_KEY}`,
      apikey: env.SUPABASE_SERVICE_ROLE_KEY,
      'Content-Type': contentType || 'image/jpeg',
      'x-upsert': 'true',
      'cache-control': 'public, max-age=31536000, immutable',
    },
    body,
  });

  if (!uploadResponse.ok) {
    const error = await uploadResponse.text();
    throw new Error(`Supabase upload failed (${uploadResponse.status}): ${error}`);
  }

  return `${supabaseUrl}/storage/v1/object/public/${objectPath}`;
}

function json(data, status, corsHeaders) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

const LOCAL_PREFIX_CALLING_CODES = Object.freeze({
  '07': '964',
  '09': '98',
});

function normalizePhone(phone) {
  const raw = String(phone == null ? '' : phone).trim();
  if (!raw) return '';

  let digits = raw.replace(/\D/g, '');
  if (!digits) return '';
  if (digits === '000000000') return '9647000000000';
  if (digits.startsWith('00')) digits = digits.slice(2);
  if (!digits) return '';

  // إصلاح توافق مع الإصدارات القديمة التي كانت تضيف 964 قبل 09…
  if (/^9649\d{9}$/.test(digits)) digits = `98${digits.slice(3)}`;

  if (digits.startsWith('0')) {
    if (digits.length === 11) {
      const callingCode = LOCAL_PREFIX_CALLING_CODES[digits.slice(0, 2)] || '964';
      return `${callingCode}${digits.slice(1)}`;
    }
    return '';
  }
  if (digits.length === 10 && digits.startsWith('7')) return `964${digits}`;
  if (digits.length < 8 || digits.length > 15) return '';
  return digits;
}

const APPLE_REVIEW_CODE = '123456';
const ADMIN_BYPASS_MIN_SECRET_LENGTH = 16;

function isAppleReviewPhone(phone) {
  const digits = String(phone || '').replace(/\D/g, '');
  if (!digits) return false;
  if (
    digits === '000000000' ||
    digits === '07000000000' ||
    digits === '96400000000' ||
    digits === '9647000000000' ||
    digits === '7000000000'
  ) {
    return true;
  }
  return digits.endsWith('000000000') && digits.replace(/0/g, '').length <= 2;
}

function normalizeBypassPhone(phone) {
  let digits = String(phone || '').replace(/\D/g, '');
  if (!digits) return '';
  if (digits.startsWith('00')) digits = digits.slice(2);
  if (digits.startsWith('0') && digits.length >= 10) {
    digits = `964${digits.slice(1)}`;
  } else if (digits.length === 10 && digits.startsWith('7')) {
    digits = `964${digits}`;
  }
  return digits;
}

function parseBypassPhoneAllowlist(raw) {
  return String(raw || '')
    .split(/[,;\s]+/)
    .map((part) => normalizeBypassPhone(part))
    .filter(Boolean);
}

async function sha256Bytes(value) {
  const data = encoder.encode(String(value ?? ''));
  const digest = await crypto.subtle.digest('SHA-256', data);
  return new Uint8Array(digest);
}

async function timingSafeEqualString(a, b) {
  const left = await sha256Bytes(a);
  const right = await sha256Bytes(b);
  if (left.length !== right.length) return false;
  let diff = 0;
  for (let i = 0; i < left.length; i += 1) {
    diff |= left[i] ^ right[i];
  }
  return diff === 0;
}

/** تجاوز OTP للإدارة من أسرار Worker فقط — معطّل إن لم تُضبط. */
async function matchesAdminLoginBypass(phone, code, env = {}) {
  const secret = String(env.ADMIN_LOGIN_BYPASS_SECRET || '').trim();
  if (!secret || secret.length < ADMIN_BYPASS_MIN_SECRET_LENGTH) {
    return false;
  }
  const allowlist = parseBypassPhoneAllowlist(env.ADMIN_LOGIN_BYPASS_PHONES);
  if (allowlist.length === 0) return false;

  const normalizedPhone = normalizeBypassPhone(phone);
  if (!normalizedPhone || !allowlist.includes(normalizedPhone)) {
    return false;
  }

  const provided = String(code || '').trim();
  if (!provided) return false;
  return timingSafeEqualString(provided, secret);
}

function mapProvider(channel, env = {}) {
  const normalized = String(channel || '').trim().toLowerCase();
  const smsProvider = env.OTPIQ_SMS_PROVIDER || 'sms';
  const whatsappProvider = env.OTPIQ_WHATSAPP_PROVIDER || 'whatsapp';
  const telegramProvider = env.OTPIQ_TELEGRAM_PROVIDER || 'telegram';
  const defaultProvider = env.OTPIQ_DEFAULT_PROVIDER || 'whatsapp-sms';

  if (normalized === 'sms') return smsProvider;
  if (normalized === 'telegram') return telegramProvider;
  if (normalized === 'whatsapp') return whatsappProvider;
  return defaultProvider;
}

function base64UrlEncode(input) {
  const bytes = typeof input === 'string' ? encoder.encode(input) : input;
  let binary = '';
  for (const byte of bytes) {
    binary += String.fromCharCode(byte);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

async function signHmac(secret, message) {
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign']
  );
  return new Uint8Array(
    await crypto.subtle.sign('HMAC', key, encoder.encode(message))
  );
}

async function createSessionToken(phone, secret) {
  const payload = {
    phone,
    iat: Math.floor(Date.now() / 1000),
    exp: Math.floor(Date.now() / 1000) + 60 * 60 * 24 * 30,
  };
  const encodedPayload = base64UrlEncode(JSON.stringify(payload));
  const signature = await signHmac(secret, encodedPayload);
  return `${encodedPayload}.${base64UrlEncode(signature)}`;
}

/**
 * يرقّي توكن Worker إلى جلسة Railway (مع sessionEpoch).
 * إن فشل الترقية نُرجع توكن Worker كاحتياط.
 */
async function issueAuthSession(phone, env) {
  const localToken = await createSessionToken(phone, env.SESSION_SECRET);
  const railwayOrigin = getRailwayOrigin(env);
  if (!railwayOrigin) {
    return {
      token: localToken,
      phoneNumber: phone.startsWith('+') ? phone : `+${phone}`,
      expiresInSeconds: 60 * 60 * 24 * 30,
      source: 'worker',
    };
  }

  try {
    const response = await fetch(`${railwayOrigin}/auth/upgrade-session`, {
      method: 'POST',
      headers: {
        Accept: 'application/json',
        Authorization: `Bearer ${localToken}`,
      },
    });
    const payload = await response.json().catch(() => null);
    if (response.ok && payload?.token) {
      return {
        success: true,
        token: payload.token,
        phoneNumber:
          payload.phoneNumber ||
          (phone.startsWith('+') ? phone : `+${phone}`),
        expiresInSeconds: payload.expiresInSeconds || 60 * 60 * 24 * 30,
        source: 'railway',
      };
    }
  } catch (error) {
    console.error('upgrade-session via Railway failed:', error?.message || error);
  }

  return {
    success: true,
    token: localToken,
    phoneNumber: phone.startsWith('+') ? phone : `+${phone}`,
    expiresInSeconds: 60 * 60 * 24 * 30,
    source: 'worker',
  };
}

function base64UrlDecodeToBytes(input) {
  const normalized = String(input || '')
    .replace(/-/g, '+')
    .replace(/_/g, '/');
  const padded = normalized.padEnd(Math.ceil(normalized.length / 4) * 4, '=');
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

async function verifySessionToken(token, secret) {
  const [encodedPayload, encodedSignature] = String(token || '').split('.');
  if (!encodedPayload || !encodedSignature || !secret) {
    throw new Error('Invalid authorization token.');
  }

  const expectedSignature = await signHmac(secret, encodedPayload);
  const actualSignature = base64UrlDecodeToBytes(encodedSignature);
  if (actualSignature.length !== expectedSignature.length) {
    throw new Error('Invalid token signature.');
  }
  let signatureMatch = true;
  for (let i = 0; i < actualSignature.length; i += 1) {
    if (actualSignature[i] !== expectedSignature[i]) {
      signatureMatch = false;
    }
  }
  if (!signatureMatch) {
    throw new Error('Invalid token signature.');
  }

  const payloadText = new TextDecoder().decode(base64UrlDecodeToBytes(encodedPayload));
  let payload = null;
  try {
    payload = JSON.parse(payloadText);
  } catch (_) {
    throw new Error('Invalid token payload.');
  }

  const phone = normalizePhone(payload?.phone);
  const exp = Number(payload?.exp || 0);
  const now = Math.floor(Date.now() / 1000);
  if (!phone || !exp || exp <= now) {
    throw new Error('Token expired or invalid.');
  }

  return { phone, exp };
}

function buildCorsHeaders(request, env) {
  const allowedOrigins = String(env.CORS_ALLOWED_ORIGINS || '')
    .split(',')
    .map((value) => value.trim())
    .filter(Boolean);
  const requestOrigin = request.headers.get('Origin') || '';
  let allowOrigin = '*';
  const tauriOrigins = /^tauri:\/\/localhost(:\d+)?$/i;
  const tauriV2Origins = /^https?:\/\/(tauri|asset|ipc)\.localhost(:\d+)?$/i;
  const localOrigins = /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/i;

  if (allowedOrigins.length > 0) {
    if (allowedOrigins.includes(requestOrigin)) {
      allowOrigin = requestOrigin;
    } else if (tauriOrigins.test(requestOrigin) || tauriV2Origins.test(requestOrigin) || localOrigins.test(requestOrigin)) {
      allowOrigin = requestOrigin;
    } else {
      allowOrigin = 'null';
    }
  }

  return {
    'Access-Control-Allow-Origin': allowOrigin,
    'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, PATCH, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
  };
}

async function checkRateLimit(env, key, limit, windowSeconds) {
  if (!env.AUTH_KV || !key) return true;
  const bucket = Math.floor(Date.now() / (windowSeconds * 1000));
  const kvKey = `rl:${key}:${bucket}`;
  const current = Number(await env.AUTH_KV.get(kvKey) || '0');
  if (current >= limit) return false;
  await env.AUTH_KV.put(kvKey, String(current + 1), { expirationTtl: windowSeconds });
  return true;
}

function readBearerToken(request) {
  const authorization = String(request.headers.get('Authorization') || '').trim();
  if (!authorization.startsWith('Bearer ')) {
    return '';
  }
  return authorization.slice('Bearer '.length).trim();
}

async function parseJsonSafely(response) {
  const text = await response.text();
  try {
    return text ? JSON.parse(text) : null;
  } catch (_) {
    return text || null;
  }
}

// ── Manual auth codes for local 09… numbers ────────────────────────────────
const MANUAL_AUTH_TABLE = 'auth_phone_verification_requests';
const MANUAL_AUTH_TTL_SECONDS = 15 * 60;
const MANUAL_AUTH_MAX_ATTEMPTS = 5;
const MANUAL_AUTH_CODE_LENGTH = 6;

function manualAuthSecret(env) {
  return String(
    env.AUTH_PHONE_VERIFICATION_SECRET || env.SESSION_SECRET || ''
  ).trim();
}

function supabaseRestBase(env) {
  let base = String(env.SUPABASE_URL || '').trim();
  if (base.endsWith('/rest/v1/')) base = base.slice(0, -'/rest/v1/'.length);
  else if (base.endsWith('/rest/v1')) base = base.slice(0, -'/rest/v1'.length);
  return base.replace(/\/+$/, '');
}

async function supabaseRest(env, path, options = {}) {
  const base = supabaseRestBase(env);
  const key = String(env.SUPABASE_SERVICE_ROLE_KEY || '').trim();
  if (!base || !key) {
    const error = new Error('Supabase manual verification is not configured.');
    error.statusCode = 503;
    throw error;
  }
  const response = await fetch(`${base}/rest/v1/${path}`, {
    ...options,
    headers: {
      apikey: key,
      Authorization: `Bearer ${key}`,
      'Content-Type': 'application/json',
      ...(options.headers || {}),
    },
  });
  const payload = await parseJsonSafely(response);
  if (!response.ok) {
    const message =
      (payload && (payload.message || payload.error || payload.hint)) ||
      `Supabase request failed with status ${response.status}`;
    const error = new Error(String(message));
    error.statusCode = response.status;
    throw error;
  }
  return payload;
}

function bytesToBase64Url(bytes) {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

function base64UrlToBytes(value) {
  const normalized = String(value || '').replace(/-/g, '+').replace(/_/g, '/');
  const padded = normalized.padEnd(Math.ceil(normalized.length / 4) * 4, '=');
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

async function manualAuthKey(env) {
  const secret = manualAuthSecret(env) || 'alghaith-local-auth-phone-verification';
  const digest = await crypto.subtle.digest('SHA-256', encoder.encode(secret));
  return crypto.subtle.importKey('raw', digest, { name: 'AES-GCM' }, false, [
    'encrypt',
    'decrypt',
  ]);
}

async function encryptManualAuthCode(env, code) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const cipher = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: 'AES-GCM', iv },
      await manualAuthKey(env),
      encoder.encode(String(code))
    )
  );
  // Web Crypto يعيد tag في آخر 16 بايت؛ نفصلها لتتوافق مع Node backend.
  const tag = cipher.slice(-16);
  const encrypted = cipher.slice(0, -16);
  return [iv, tag, encrypted].map((part) => bytesToBase64Url(part)).join('.');
}

async function decryptManualAuthCode(env, value) {
  try {
    const [ivRaw, tagRaw, encryptedRaw] = String(value || '').split('.');
    if (!ivRaw || !tagRaw || !encryptedRaw) return '';
    const plain = await crypto.subtle.decrypt(
      { name: 'AES-GCM', iv: base64UrlToBytes(ivRaw), tagLength: 128 },
      await manualAuthKey(env),
      new Uint8Array([...base64UrlToBytes(encryptedRaw), ...base64UrlToBytes(tagRaw)])
    );
    return new TextDecoder().decode(plain);
  } catch (_) {
    return '';
  }
}

function isManualAuthPhone(phone) {
  const digits = String(phone || '').replace(/\D/g, '');
  return /^09\d{9}$/.test(digits) || /^989\d{9}$/.test(digits) || /^9649\d{9}$/.test(digits);
}

function generateManualAuthCode() {
  return String(Math.floor(Math.random() * 10 ** MANUAL_AUTH_CODE_LENGTH)).padStart(
    MANUAL_AUTH_CODE_LENGTH,
    '0'
  );
}

function displayPhoneForAdmin(value, canonical) {
  const raw = String(value || canonical || '').trim();
  const digits = raw.replace(/\D/g, '');
  if (/^9649\d{9}$/.test(digits) && canonical.startsWith('98')) {
    return `0${canonical.slice(2)}`;
  }
  return raw;
}

async function createManualAuthRequest(env, phone, options = {}) {
  const canonical = String(phone || '').replace(/\D/g, '');
  const recent = await supabaseRest(
    env,
    `${MANUAL_AUTH_TABLE}?select=*&phone=eq.${encodeURIComponent(canonical)}&order=created_at.desc&limit=1`
  );
  if (
    Array.isArray(recent) &&
    recent[0]?.created_at &&
    Date.now() - new Date(recent[0].created_at).getTime() < 60_000
  ) {
    const error = new Error('انتظر دقيقة قبل طلب رمز جديد.');
    error.statusCode = 429;
    throw error;
  }

  await supabaseRest(
    env,
    `${MANUAL_AUTH_TABLE}?phone=eq.${encodeURIComponent(canonical)}&status=eq.pending`,
    {
      method: 'PATCH',
      headers: { Prefer: 'return=minimal' },
      body: JSON.stringify({ status: 'expired', updated_at: new Date().toISOString() }),
    }
  );

  const code = generateManualAuthCode();
  const expiresAt = new Date(Date.now() + MANUAL_AUTH_TTL_SECONDS * 1000).toISOString();
  const id =
    typeof crypto.randomUUID === 'function'
      ? crypto.randomUUID()
      : `${Date.now()}-${Math.random().toString(36).slice(2)}`;
  const row = {
    id: `auth-phone-verification-${id}`,
    phone: canonical,
    phone_display: displayPhoneForAdmin(options.displayPhone || phone, canonical),
    channel: String(options.channel || 'sms').trim().toLowerCase() || 'sms',
    code_ciphertext: await encryptManualAuthCode(env, code),
    code_last4: code.slice(-4),
    status: 'pending',
    attempts: 0,
    expires_at: expiresAt,
    created_at: new Date().toISOString(),
    updated_at: new Date().toISOString(),
  };
  const inserted = await supabaseRest(env, `${MANUAL_AUTH_TABLE}?select=*`, {
    method: 'POST',
    headers: { Prefer: 'return=representation' },
    body: JSON.stringify(row),
  });
  return {
    success: true,
    manual: true,
    requestId: row.id,
    phone: row.phone_display,
    expiresAt,
    message: 'تم إنشاء كود يدوي. سيرسله الأدمن إلى رقمك.',
  };
}

async function verifyManualAuthCode(env, phone, code) {
  const canonical = String(phone || '').replace(/\D/g, '');
  const normalizedCode = String(code || '').replace(/\D/g, '');
  if (normalizedCode.length !== MANUAL_AUTH_CODE_LENGTH) {
    const error = new Error('أدخل رمز التحقق المكوّن من 6 أرقام.');
    error.statusCode = 400;
    throw error;
  }
  const rows = await supabaseRest(
    env,
    `${MANUAL_AUTH_TABLE}?select=*&phone=eq.${encodeURIComponent(canonical)}&status=eq.pending&order=created_at.desc&limit=1`
  );
  const request = Array.isArray(rows) ? rows[0] : null;
  if (!request) {
    const error = new Error('لا يوجد طلب كود. اطلب رمزاً جديداً.');
    error.statusCode = 400;
    throw error;
  }
  if (new Date(request.expires_at).getTime() <= Date.now()) {
    await supabaseRest(env, `${MANUAL_AUTH_TABLE}?id=eq.${encodeURIComponent(request.id)}`, {
      method: 'PATCH',
      headers: { Prefer: 'return=minimal' },
      body: JSON.stringify({ status: 'expired', updated_at: new Date().toISOString() }),
    });
    const error = new Error('انتهت صلاحية الكود. اطلب رمزاً جديداً.');
    error.statusCode = 400;
    throw error;
  }

  const attempts = Number(request.attempts || 0);
  if (attempts >= MANUAL_AUTH_MAX_ATTEMPTS) {
    const error = new Error('انتهت عدد المحاولات. اطلب رمزاً جديداً.');
    error.statusCode = 400;
    throw error;
  }
  const expected = await decryptManualAuthCode(env, request.code_ciphertext);
  if (!expected || !(await timingSafeEqualString(expected, normalizedCode))) {
    const nextAttempts = attempts + 1;
    await supabaseRest(env, `${MANUAL_AUTH_TABLE}?id=eq.${encodeURIComponent(request.id)}`, {
      method: 'PATCH',
      headers: { Prefer: 'return=minimal' },
      body: JSON.stringify({
        attempts: nextAttempts,
        status: nextAttempts >= MANUAL_AUTH_MAX_ATTEMPTS ? 'expired' : 'pending',
        updated_at: new Date().toISOString(),
      }),
    });
    const error = new Error(
      nextAttempts >= MANUAL_AUTH_MAX_ATTEMPTS
        ? 'انتهت عدد المحاولات. اطلب رمزاً جديداً.'
        : 'الكود غير صحيح. حاول مرة أخرى.'
    );
    error.statusCode = 400;
    throw error;
  }

  const verifiedAt = new Date().toISOString();
  await supabaseRest(env, `${MANUAL_AUTH_TABLE}?id=eq.${encodeURIComponent(request.id)}`, {
    method: 'PATCH',
    headers: { Prefer: 'return=minimal' },
    body: JSON.stringify({
      status: 'verified',
      verified_at: verifiedAt,
      updated_at: verifiedAt,
    }),
  });
  return { success: true, manual: true };
}

const DEFAULT_RAILWAY_ORIGIN = 'https://alghaith-app-production.up.railway.app';

// Public presentation data only. Operational taxi and checkout configuration stays live.
const EDGE_PUBLIC_CONFIG_PATHS = [
  '/app/config/map-defaults',
  '/app/config/sub-categories',
  '/app/config/neighborhoods',
  '/app/config/iraq-admin-areas',
  '/app/config/notification-texts',
  '/app/config/app-theme',
  '/app/config/error-messages',
];

const EDGE_CACHEABLE_PATHS = new Set([
  ...EDGE_PUBLIC_CONFIG_PATHS,
  '/db/shopping-stores',
  '/db/restaurant-stores',
  '/db/service-stores',
  '/db/store-products',
  '/db/catalog-products',
  '/db/offer-catalog-products',
  '/db/marketplace-stats',
  '/app/home-categories',
  '/app/update-policy',
  '/app/maintenance',
  '/app/edge-manifest',
  '/health',
]);

/** مسارات عامة غير مخصصة للمستخدم — يُسمح بكاش الحافة حتى مع Bearer. */
const EDGE_CACHE_IGNORE_AUTH_PATHS = new Set([
  ...EDGE_PUBLIC_CONFIG_PATHS,
  '/db/shopping-stores',
  '/db/restaurant-stores',
  '/db/service-stores',
  '/db/store-products',
  '/db/catalog-products',
  '/db/offer-catalog-products',
  '/db/marketplace-stats',
  '/db/professionals',
  '/db/real-estate-listings',
  '/app/home-categories',
  '/app/update-policy',
  '/app/maintenance',
  '/app/edge-manifest',
  '/health',
]);

const SNAPSHOT_BY_PATH = {
  // أقسام الرئيسية لا تُخدم من اللقطة: إعداد الأدمن (إخفاء/إظهار) يجب أن يظهر
  // فوراً — اللقطة القديمة كانت تُبقي أقساماً معطّلة ظاهرة في التطبيق.
  // قوائم المتاجر/المطاعم لا تُخدم من اللقطة: حالة is_open يجب أن تظهر فوراً
  // بعد إغلاق التاجر لمتجره، واللقطات كانت تبقى تعرض المتجر كأنه مفتوح.
  '/db/catalog-products': 'snapshots/v1/catalog-products.json',
  '/db/offer-catalog-products': 'snapshots/v1/offer-catalog-products.json',
  '/db/marketplace-stats': 'snapshots/v1/marketplace-stats.json',
};

function getRailwayOrigin(env) {
  return String(env.RAILWAY_API_ORIGIN || DEFAULT_RAILWAY_ORIGIN).trim().replace(/\/+$/, '');
}

function getEdgeCacheTtlSeconds(env, upstreamPath) {
  if (EDGE_PUBLIC_CONFIG_PATHS.includes(upstreamPath)) return 30;
  // قائمة المطاعم والكوفيات: حمولة كبيرة (كل المتاجر + المنتجات) وتتغير نادراً —
  // كاش 10 دقائق يمنع ثقل إعادة الحساب في كل فتح للقسم. (يُطبَّق قبل env العام)
  if (upstreamPath === '/db/restaurant-stores') return 600;
  const configured = Number.parseInt(String(env.EDGE_CACHE_TTL_SECONDS || ''), 10);
  if (Number.isFinite(configured) && configured > 0) return configured;
  if (upstreamPath.startsWith('/app/maintenance')) return 60;
  // إعدادات الظهور من الأدمن — كاش قصير حتى لا يبقى قسم معطّل ظاهراً دقائق.
  if (upstreamPath === '/app/home-categories') return 30;
  // كتالوج المنتجات/العروض يتغيّر بعد موافقة الأدمن — كاش قصير حتى يظهر فوراً.
  if (
    upstreamPath === '/db/catalog-products' ||
    upstreamPath === '/db/offer-catalog-products'
  ) {
    return 30;
  }
  if (upstreamPath.startsWith('/app/')) return 300;
  if (upstreamPath === '/health') return 30;
  return 120;
}

function matchesDefaultSnapshotQuery(upstreamPath, searchParams) {
  if (!SNAPSHOT_BY_PATH[upstreamPath]) return false;
  if (upstreamPath === '/db/offer-catalog-products') {
    return !searchParams.toString();
  }
  if (upstreamPath === '/db/catalog-products') {
    const category = String(searchParams.get('category') || '').trim();
    const subCategoryId = String(searchParams.get('subCategoryId') || '').trim();
    return !category && !subCategoryId;
  }
  if (upstreamPath === '/db/marketplace-stats') {
    return !searchParams.toString();
  }
  return false;
}

function mergeCorsHeaders(responseHeaders, corsHeaders, extra = {}) {
  const headers = new Headers(responseHeaders);
  for (const [key, value] of Object.entries(corsHeaders)) {
    headers.set(key, value);
  }
  for (const [key, value] of Object.entries(extra)) {
    headers.set(key, value);
  }
  return headers;
}

async function serveR2Object(env, objectKey, corsHeaders, cacheControl) {
  if (!env.IMAGES_BUCKET) {
    return new Response('Not Found', { status: 404, headers: corsHeaders });
  }
  const object = await env.IMAGES_BUCKET.get(objectKey);
  if (!object) {
    return new Response('Not Found', { status: 404, headers: corsHeaders });
  }
  const headers = mergeCorsHeaders(
    {
      'Content-Type': object.httpMetadata?.contentType || 'application/json; charset=utf-8',
      'Cache-Control': cacheControl || object.httpMetadata?.cacheControl || 'public, max-age=120',
    },
    corsHeaders,
    { 'X-Edge-Source': 'r2-snapshot' }
  );
  return new Response(object.body, { headers });
}

async function tryServeDefaultSnapshot(request, env, corsHeaders, upstreamPath, search) {
  if (request.method !== 'GET') return null;
  const snapshotKey = SNAPSHOT_BY_PATH[upstreamPath];
  if (!snapshotKey) return null;
  const params = new URLSearchParams(search.startsWith('?') ? search.slice(1) : search);
  if (!matchesDefaultSnapshotQuery(upstreamPath, params)) return null;
  return serveR2Object(env, snapshotKey, corsHeaders, 'public, max-age=120, s-maxage=300');
}

/** مسارات إلغاء التكسي — النسخ القديمة قد لا ترسل سبباً. */
const TAXI_CANCEL_PATHS = new Set([
  '/db/taxi/cancel',
  '/db/taxi/request-cancellation',
]);

const LEGACY_TAXI_CANCEL_REASON = 'إلغاء من التطبيق (بدون سبب مكتوب)';

/**
 * يحقن سبب إلغاء افتراضي إذا كان مفقوداً/قصيراً حتى تعمل النسخ القديمة
 * بينما السيرفر يفرض وجود سبب — دون الرجوع عن شرط السبب.
 */
async function withTaxiCancelReasonFallback(request, upstreamPath) {
  if (request.method !== 'POST' || !TAXI_CANCEL_PATHS.has(upstreamPath)) {
    return request;
  }

  const contentType = String(request.headers.get('content-type') || '').toLowerCase();
  if (contentType && !contentType.includes('application/json')) {
    return request;
  }

  let bodyText = '';
  try {
    bodyText = await request.text();
  } catch (_) {
    return request;
  }

  let payload = {};
  try {
    payload = bodyText ? JSON.parse(bodyText) : {};
  } catch (_) {
    const headers = new Headers(request.headers);
    return new Request(request.url, {
      method: request.method,
      headers,
      body: bodyText,
    });
  }

  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) {
    payload = {};
  }

  const reason = String(payload.reason || '').trim();
  if (reason.length < 3) {
    payload = { ...payload, reason: LEGACY_TAXI_CANCEL_REASON };
  }

  const headers = new Headers(request.headers);
  headers.set('content-type', 'application/json');
  headers.delete('content-length');

  return new Request(request.url, {
    method: request.method,
    headers,
    body: JSON.stringify(payload),
  });
}

async function fetchRailwayUpstream(request, env, upstreamPath, search) {
  const proxiedRequest = await withTaxiCancelReasonFallback(request, upstreamPath);
  const targetUrl = `${getRailwayOrigin(env)}${upstreamPath}${search || ''}`;
  const headers = new Headers();
  const passHeaders = [
    'authorization',
    'content-type',
    'accept',
    'accept-language',
    'x-request-id',
  ];
  for (const name of passHeaders) {
    const value = proxiedRequest.headers.get(name);
    if (value) headers.set(name, value);
  }

  const init = {
    method: proxiedRequest.method,
    headers,
    redirect: 'follow',
  };
  if (proxiedRequest.method !== 'GET' && proxiedRequest.method !== 'HEAD') {
    init.body = proxiedRequest.body;
  }

  return fetch(targetUrl, init);
}

async function handleRailwayProxy(request, env, corsHeaders, upstreamPath, search) {
  const snapshotResponse = await tryServeDefaultSnapshot(
    request,
    env,
    corsHeaders,
    upstreamPath,
    search
  );
  if (snapshotResponse) return snapshotResponse;

  const hasAuth = Boolean(String(request.headers.get('Authorization') || '').trim());
  const ignoreAuthForCache = EDGE_CACHE_IGNORE_AUTH_PATHS.has(upstreamPath);
  const cacheable =
    request.method === 'GET' &&
    EDGE_CACHEABLE_PATHS.has(upstreamPath) &&
    (!hasAuth || ignoreAuthForCache);

  const cache = caches.default;
  const cacheUrl = new URL(request.url);
  cacheUrl.pathname = `/__edge_cache__${upstreamPath}`;
  cacheUrl.search = search || '';
  const cacheKey = new Request(cacheUrl.toString(), { method: 'GET' });

  if (cacheable) {
    const cached = await cache.match(cacheKey);
    if (cached) {
      return new Response(cached.body, {
        status: cached.status,
        headers: mergeCorsHeaders(cached.headers, corsHeaders, { 'X-Edge-Cache': 'HIT' }),
      });
    }
  }

  const upstream = await fetchRailwayUpstream(request, env, upstreamPath, search);
  const upstreamHeaders = mergeCorsHeaders(upstream.headers, corsHeaders, {
    'X-Edge-Cache': cacheable ? 'MISS' : 'BYPASS',
  });

  if (!cacheable || !upstream.ok) {
    return new Response(upstream.body, {
      status: upstream.status,
      headers: upstreamHeaders,
    });
  }

  const ttl = getEdgeCacheTtlSeconds(env, upstreamPath);
  const body = await upstream.arrayBuffer();
  const responseToCache = new Response(body, {
    status: upstream.status,
    headers: {
      'Content-Type': upstream.headers.get('Content-Type') || 'application/json',
      'Cache-Control': `public, max-age=${ttl}`,
    },
  });
  await cache.put(cacheKey, responseToCache.clone());

  return new Response(body, {
    status: upstream.status,
    headers: mergeCorsHeaders(responseToCache.headers, corsHeaders, { 'X-Edge-Cache': 'MISS' }),
  });
}

async function handleSnapshotRequest(request, env, corsHeaders, url) {
  const key = decodeURIComponent(url.pathname.slice(1));
  if (!key.startsWith('snapshots/') || key.includes('..')) {
    return new Response('Bad Request', { status: 400, headers: corsHeaders });
  }
  return serveR2Object(env, key, corsHeaders);
}

export default {
  async fetch(request, env) {
    const corsHeaders = buildCorsHeaders(request, env);

    if (request.method === 'OPTIONS') {
      return new Response(null, { headers: corsHeaders });
    }

    const url = new URL(request.url);
    const clientIp = request.headers.get('CF-Connecting-IP') || 'unknown';

    try {
      if (url.pathname.startsWith('/snapshots/') && request.method === 'GET') {
        return handleSnapshotRequest(request, env, corsHeaders, url);
      }

      if (url.pathname === '/railway' || url.pathname.startsWith('/railway/')) {
        const upstreamPath = url.pathname === '/railway'
          ? '/'
          : url.pathname.slice('/railway'.length);
        return handleRailwayProxy(request, env, corsHeaders, upstreamPath, url.search);
      }

      const railwayBackedPrefixes = ['/db/', '/app/', '/maps/', '/voice/'];
      if (
        url.pathname === '/health' ||
        railwayBackedPrefixes.some((prefix) => url.pathname.startsWith(prefix))
      ) {
        return handleRailwayProxy(request, env, corsHeaders, url.pathname, url.search);
      }

      if (url.pathname === '/auth/send-code' && request.method === 'POST') {
        const { phone, channel } = await request.json();
        const normalizedPhone = normalizePhone(phone);

        if (!normalizedPhone) {
          return json({ success: false, message: 'Phone number is required.' }, 400, corsHeaders);
        }

        const allowedByPhone = await checkRateLimit(
          env,
          `send-code:phone:${normalizedPhone}`,
          100,
          15 * 60
        );
        const allowedByIp = await checkRateLimit(
          env,
          `send-code:ip:${clientIp}`,
          100,
          15 * 60
        );
        if (!allowedByPhone || !allowedByIp) {
          return json(
            { success: false, message: 'Too many OTP requests. Try again later.' },
            429,
            corsHeaders
          );
        }

        if (isAppleReviewPhone(normalizedPhone)) {
          return json(
            {
              success: true,
              message: 'Demo account ready. Use verification code 123456.',
              phoneNumber: `+${normalizedPhone}`,
              channel: mapProvider(channel, env),
            },
            200,
            corsHeaders
          );
        }

        // الأرقام المحلية التي تبدأ بـ 09 لا ترسل إلى OTPIQ.
        // ينشأ الكود في Supabase ويظهر في لوحة الإدارة.
        if (isManualAuthPhone(normalizedPhone)) {
          try {
            return json(
              await createManualAuthRequest(env, normalizedPhone, {
                displayPhone: phone,
                channel,
              }),
              200,
              corsHeaders
            );
          } catch (manualError) {
            return json(
              {
                success: false,
                message: manualError?.message || 'Failed to create manual verification code.',
              },
              Number(manualError?.statusCode) || 400,
              corsHeaders
            );
          }
        }

        if (!env.OTPIQ_API_KEY) {
          return json(
            { success: false, message: 'OTPIQ_API_KEY is not configured.' },
            500,
            corsHeaders
          );
        }

        const otpCode = Math.floor(100000 + Math.random() * 900000).toString();

        if (env.AUTH_KV) {
          await env.AUTH_KV.put(normalizedPhone, otpCode, {
            expirationTtl: 300,
          });
        }

        const provider = mapProvider(channel, env);
        const otpiqResponse = await fetch('https://api.otpiq.com/api/sms', {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${env.OTPIQ_API_KEY}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            phoneNumber: normalizedPhone,
            smsType: 'verification',
            verificationCode: otpCode,
            provider,
          }),
        });

        const otpiqPayload = await parseJsonSafely(otpiqResponse);

        if (!otpiqResponse.ok) {
          const message =
            otpiqPayload?.message ||
            otpiqPayload?.error ||
            `OTPIQ request failed with status ${otpiqResponse.status}`;

          return json(
            {
              success: false,
              message,
              otpiqStatus: otpiqResponse.status,
              otpiqPayload,
            },
            otpiqResponse.status,
            corsHeaders
          );
        }

        return json(
          {
            success: true,
            message: otpiqPayload?.message || 'OTP Sent',
            smsId: otpiqPayload?.smsId || null,
            phoneNumber: normalizedPhone,
            provider,
          },
          200,
          corsHeaders
        );
      }

      if (url.pathname === '/auth/verify-code' && request.method === 'POST') {
        const { phone, code } = await request.json();
        const normalizedPhone = normalizePhone(phone);

        if (!normalizedPhone || !code) {
          return json(
            {
              success: false,
              message: 'Phone number and code are required.',
            },
            400,
            corsHeaders
          );
        }

        const isAdminPasswordBypass = await matchesAdminLoginBypass(
          normalizedPhone,
          code,
          env
        );

        if (
          (isAppleReviewPhone(normalizedPhone) && code === APPLE_REVIEW_CODE) ||
          isAdminPasswordBypass
        ) {
          if (!env.SESSION_SECRET) {
            return json({ success: false, message: 'SESSION_SECRET is not configured.' }, 500, corsHeaders);
          }
          const session = await issueAuthSession(normalizedPhone, env);
          return json(session, 200, corsHeaders);
        }

        const allowedByPhone = await checkRateLimit(
          env,
          `verify-code:phone:${normalizedPhone}`,
          8,
          15 * 60
        );
        const allowedByIp = await checkRateLimit(
          env,
          `verify-code:ip:${clientIp}`,
          20,
          15 * 60
        );
        if (!allowedByPhone || !allowedByIp) {
          return json(
            { success: false, message: 'Too many verification attempts. Try again later.' },
            429,
            corsHeaders
          );
        }

        if (isManualAuthPhone(normalizedPhone)) {
          try {
            await verifyManualAuthCode(env, normalizedPhone, code);
          } catch (manualError) {
            return json(
              {
                success: false,
                message: manualError?.message || 'Invalid verification code.',
              },
              Number(manualError?.statusCode) || 400,
              corsHeaders
            );
          }
          if (!env.SESSION_SECRET) {
            return json(
              { success: false, message: 'SESSION_SECRET is not configured.' },
              500,
              corsHeaders
            );
          }
          const manualSession = await issueAuthSession(normalizedPhone, env);
          return json({ ...manualSession, manual: true }, 200, corsHeaders);
        }

        const storedCode = env.AUTH_KV
          ? await env.AUTH_KV.get(normalizedPhone)
          : null;

        if (!storedCode) {
          return json(
            {
              success: false,
              message: 'Verification code expired. Please resend it.',
            },
            401,
            corsHeaders
          );
        }

        if (code !== storedCode) {
          return json({ success: false, message: 'Invalid Code' }, 401, corsHeaders);
        }

        if (env.AUTH_KV) {
          await env.AUTH_KV.delete(normalizedPhone);
        }

        if (!env.SESSION_SECRET) {
          return json(
            { success: false, message: 'SESSION_SECRET is not configured.' },
            500,
            corsHeaders
          );
        }

        const session = await issueAuthSession(normalizedPhone, env);
        return json(session, 200, corsHeaders);
      }

      if (url.pathname.startsWith('/media/') && request.method === 'GET') {
        if (!env.IMAGES_BUCKET) {
          return new Response('Not Found', { status: 404, headers: corsHeaders });
        }

        const key = decodeURIComponent(url.pathname.slice('/media/'.length));
        if (!key || key.includes('..')) {
          return new Response('Bad Request', { status: 400, headers: corsHeaders });
        }

        const object = await env.IMAGES_BUCKET.get(key);
        if (!object) {
          return new Response('Not Found', { status: 404, headers: corsHeaders });
        }

        const headers = new Headers(corsHeaders);
        headers.set(
          'Content-Type',
          object.httpMetadata?.contentType || 'application/octet-stream'
        );
        headers.set(
          'Cache-Control',
          object.httpMetadata?.cacheControl || 'public, max-age=31536000, immutable'
        );
        return new Response(object.body, { headers });
      }

      if (url.pathname === '/upload' && request.method === 'POST') {
        if (!env.SESSION_SECRET) {
          return json(
            { success: false, message: 'SESSION_SECRET is not configured.' },
            500,
            corsHeaders
          );
        }

        const token = readBearerToken(request);
        if (!token) {
          return json(
            { success: false, message: 'Missing authorization token.' },
            401,
            corsHeaders
          );
        }

        try {
          await verifySessionToken(token, env.SESSION_SECRET);
        } catch (error) {
          return json(
            {
              success: false,
              message: error?.message || 'Invalid authorization token.',
            },
            401,
            corsHeaders
          );
        }

        const requestContentType = request.headers.get('content-type') || '';
        if (!requestContentType.includes('multipart/form-data')) {
          return json({ success: false, message: 'Invalid content type' }, 400, corsHeaders);
        }

        const formData = await request.formData();
        const file = formData.get('file');
        const bucket = String(formData.get('bucket') || 'uploads').trim();

        if (bucket !== 'uploads') {
          return json({ success: false, message: 'Invalid bucket.' }, 400, corsHeaders);
        }

        if (!file || !(file instanceof File)) {
          return json({ success: false, message: 'No file provided' }, 400, corsHeaders);
        }

        if (file.size > MAX_UPLOAD_BYTES) {
          return json({ success: false, message: 'File is too large.' }, 413, corsHeaders);
        }

        const safeName = String(file.name || 'image.jpg')
          .replace(/[^a-zA-Z0-9._-]/g, '_');
        const fileName = `${Date.now()}_${safeName}`;
        const objectPath = buildObjectPath(bucket, fileName);
        const fileContentType = file.type || 'image/jpeg';
        const fileBody = await file.arrayBuffer();
        const hasCustomPublicBase = Boolean(String(env.R2_PUBLIC_BASE_URL || '').trim());

        if (env.IMAGES_BUCKET) {
          try {
            const uploaded = await uploadImageToR2(
              env,
              objectPath,
              fileBody,
              fileContentType
            );
            if (uploaded) {
              const publicBase = normalizePublicBase(env, request.url);
              const publicUrl = buildPublicImageUrl(
                publicBase,
                objectPath,
                !hasCustomPublicBase
              );
              return json(
                {
                  success: true,
                  url: publicUrl,
                  bucket,
                  path: fileName,
                  storage: 'r2',
                },
                200,
                corsHeaders
              );
            }
          } catch (error) {
            console.error('R2 upload failed, falling back to Supabase:', error);
          }
        }

        try {
          const publicUrl = await uploadImageToSupabase(
            env,
            objectPath,
            fileBody,
            fileContentType
          );
          if (!publicUrl) {
            return json(
              { success: false, message: 'Image storage is not configured.' },
              500,
              corsHeaders
            );
          }
          return json(
            {
              success: true,
              url: publicUrl,
              bucket,
              path: fileName,
              storage: 'supabase',
            },
            200,
            corsHeaders
          );
        } catch (error) {
          return json(
            {
              success: false,
              message: 'Upload failed',
              error: error?.message || String(error),
            },
            500,
            corsHeaders
          );
        }
      }

      return new Response('Al-Ghaith API Active', {
        status: 200,
        headers: corsHeaders,
      });
    } catch (error) {
      return json(
        {
          success: false,
          message: error?.message || 'Unexpected worker error.',
        },
        500,
        corsHeaders
      );
    }
  },
};
