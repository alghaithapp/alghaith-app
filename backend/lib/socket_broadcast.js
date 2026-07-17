const crypto = require('crypto');
const http = require('http');
const https = require('https');

const MIN_KEY_LENGTH = 24;
/** مفاتيح معروفة/قديمة — مرفوضة حتى لو طُبّقت يدوياً في البيئة */
const BLOCKED_KEYS = new Set([
  'alghaith-socket-broadcast-key',
]);

let _warnedMissingConfig = false;

function timingSafeEqualString(a, b) {
  const left = crypto.createHash('sha256').update(String(a ?? ''), 'utf8').digest();
  const right = crypto.createHash('sha256').update(String(b ?? ''), 'utf8').digest();
  return crypto.timingSafeEqual(left, right);
}

function getBroadcastConfig(env = process.env) {
  const key = String(env.SOCKET_BROADCAST_KEY || '').trim();
  const baseUrl = String(env.SOCKET_BROADCAST_URL || '').trim().replace(/\/+$/, '');

  if (!key || key.length < MIN_KEY_LENGTH) {
    return { ok: false, reason: 'SOCKET_BROADCAST_KEY missing or shorter than 24 chars' };
  }
  if (BLOCKED_KEYS.has(key)) {
    return { ok: false, reason: 'SOCKET_BROADCAST_KEY is a known/compromised default — rotate it' };
  }
  if (!baseUrl) {
    return { ok: false, reason: 'SOCKET_BROADCAST_URL missing' };
  }

  let url;
  try {
    url = new URL(baseUrl.includes('/api/') ? baseUrl : `${baseUrl}/api/broadcast`);
  } catch {
    return { ok: false, reason: 'SOCKET_BROADCAST_URL is not a valid URL' };
  }

  if (url.protocol !== 'https:') {
    return { ok: false, reason: 'SOCKET_BROADCAST_URL must use https://' };
  }

  return { ok: true, key, url };
}

/**
 * بث رسالة إلى غرفة Socket عبر HTTPS فقط.
 * بدون إعداد كامل في البيئة: لا يبث شيئاً (لا fallback لمفتاح/IP).
 */
function broadcastChatMessage(threadType, threadId, savedMessage, env = process.env) {
  const config = getBroadcastConfig(env);
  if (!config.ok) {
    if (!_warnedMissingConfig) {
      _warnedMissingConfig = true;
      console.warn(`[socket_broadcast] disabled: ${config.reason}`);
    }
    return false;
  }

  const body = JSON.stringify({
    key: config.key,
    room: `${threadType}:${threadId}`,
    event: 'message',
    payload: savedMessage,
  });

  const { url } = config;
  const transport = url.protocol === 'https:' ? https : http;
  const req = transport.request(
    {
      protocol: url.protocol,
      hostname: url.hostname,
      port: url.port || 443,
      path: `${url.pathname}${url.search}`,
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(body),
      },
      timeout: 4000,
    },
    (res) => {
      res.resume();
    },
  );
  req.on('timeout', () => {
    req.destroy();
  });
  req.on('error', (err) => {
    console.warn('[socket_broadcast] request failed:', err?.message || err);
  });
  req.write(body);
  req.end();
  return true;
}

module.exports = {
  MIN_KEY_LENGTH,
  timingSafeEqualString,
  getBroadcastConfig,
  broadcastChatMessage,
};
