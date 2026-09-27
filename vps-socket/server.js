/**
 * Socket.io server — يُشغَّل على VPS لتوفير الاتصال الفوري (WebSocket).
 *
 * متغيرات البيئة:
 *   BROADCAST_KEY       — إلزامي (≥ 24 حرفاً). يطابق SOCKET_BROADCAST_KEY على Railway.
 *   PORT                — افتراضي 3001 (يستمع على 127.0.0.1 فقط خلف nginx TLS)
 *   REDIS_URL           — افتراضي redis://127.0.0.1:6379
 *   SUPABASE_URL        — (اختياري) لمراقبة طلبات التكسي لحظياً
 *   SUPABASE_SERVICE_ROLE_KEY — (اختياري) — يُفعّل بث الطلبات من قاعدة البيانات مباشرة
 */

const crypto = require('crypto');
const http = require('http');
const { Server } = require('socket.io');
const redis = require('redis');

const PORT = Number.parseInt(process.env.PORT || '3001', 10);
const REDIS_URL = process.env.REDIS_URL || 'redis://127.0.0.1:6379';
const MIN_KEY_LENGTH = 24;
const BLOCKED_KEYS = new Set(['alghaith-socket-broadcast-key']);
const BROADCAST_KEY = String(process.env.BROADCAST_KEY || '').trim();
// عنوان الباكند (Railway) — يُستخدم لتمرير أوامر الكابتن المرسلة عبر السوكيت.
const BACKEND_URL = String(
  process.env.BACKEND_URL || 'https://alghaith-app-production.up.railway.app'
).replace(/\/+$/, '');

if (!BROADCAST_KEY || BROADCAST_KEY.length < MIN_KEY_LENGTH) {
  console.error(
    '[alghaith-socket] BROADCAST_KEY is required (min 24 chars). ' +
      'Set it in the VPS .env — no default key is allowed.',
  );
  process.exit(1);
}
if (BLOCKED_KEYS.has(BROADCAST_KEY)) {
  console.error(
    '[alghaith-socket] BROADCAST_KEY matches a known compromised default. ' +
      'Generate a new secret (openssl rand -hex 32) and update Railway SOCKET_BROADCAST_KEY.',
  );
  process.exit(1);
}

function timingSafeEqualString(a, b) {
  const left = crypto.createHash('sha256').update(String(a ?? ''), 'utf8').digest();
  const right = crypto.createHash('sha256').update(String(b ?? ''), 'utf8').digest();
  return crypto.timingSafeEqual(left, right);
}

/** تطبيع الرقم إلى صيغة غرف موحدة: +964XXXXXXXXXX */
function normalizeRoomPhone(value) {
  const digits = String(value || '').replace(/\D/g, '');
  if (!digits) return '';
  const core = digits.startsWith('964') ? digits : `964${digits}`;
  return `+${core}`;
}

const PRIORITY_EXCLUSIVE_MS = 15 * 1000;
const DEFAULT_PRIORITY_PHONE = '+9647714520553';
/** معطّل مؤقتاً — الطلب يصل لجميع الكباتن من البداية. */
const PRIORITY_CAPTAIN_ENABLED = false;

function getPriorityCaptainPhone() {
  return (
    String(process.env.PRIORITY_TAXI_CAPTAIN_PHONE || '').trim() ||
    DEFAULT_PRIORITY_PHONE
  );
}

function driverPersonalRoom(phone) {
  const normalized = normalizeRoomPhone(phone);
  return normalized ? `driver:${normalized}` : '';
}

/**
 * يمنع تكرار `live:ops` لنفس الطلب في لوحة الإدارة.
 *
 * watcher هنا يعمل على Supabase Realtime، والباكند يبثّ الحدث نفسه أيضاً
 * (backend/domains/taxi/repository/taxi.js عند إنشاء الطلب). إرسال الحدث مرتين
 * كان يُظهر الطلب مرتين في جرس اللوحة.
 *
 * طبقتان:
 *  1) ذاكرة محلية (Map) — تغطي تكرار الحدث من الـ Realtime نفسه.
 *  2) استعلام admin_notifications — يكتشف أن الباكند هو من بَثّ، فنُسكت البث
 *     الاحتياطي. إن فشل الاستعلام نُسكت البث أيضاً (الأمان ضد التكرار أهم من
 *     فائدة البث الاحتياطي هنا، لأن الباكند هو المصدر الأساسي).
 */
const ADMIN_OPS_EMITTED = new Map();
const ADMIN_OPS_TTL_MS = 5 * 60 * 1000;
const ADMIN_OPS_MAX_ENTRIES = 500;

function pruneAdminOpsCache(now) {
  for (const [key, at] of ADMIN_OPS_EMITTED) {
    if (now - at > ADMIN_OPS_TTL_MS) ADMIN_OPS_EMITTED.delete(key);
  }
  // حماية من النمو اللامحدود لو تدفقت طلبات كثيرة خلال نافذة الـ TTL.
  if (ADMIN_OPS_EMITTED.size > ADMIN_OPS_MAX_ENTRIES) {
    const excess = ADMIN_OPS_EMITTED.size - ADMIN_OPS_MAX_ENTRIES;
    let removed = 0;
    for (const key of ADMIN_OPS_EMITTED.keys()) {
      ADMIN_OPS_EMITTED.delete(key);
      removed += 1;
      if (removed >= excess) break;
    }
  }
}

async function shouldEmitAdminTaxiOps(requestId, supabaseClient) {
  const id = String(requestId || '').trim();
  if (!id) return false;

  const now = Date.now();
  pruneAdminOpsCache(now);
  if (ADMIN_OPS_EMITTED.has(id)) return false;

  try {
    if (supabaseClient) {
      const { data, error } = await supabaseClient
        .from('admin_notifications')
        .select('id')
        .eq('type', 'taxi_request')
        .eq('data->>id', id)
        .limit(1);
      if (!error && Array.isArray(data) && data.length > 0) {
        // الباكند أدخل الجرس مسبقاً → لا داعي لبثّ احتياطي.
        ADMIN_OPS_EMITTED.set(id, now);
        return false;
      }
    }
  } catch (error) {
    console.warn(
      '[alghaith-socket] admin taxi notif lookup failed:',
      error?.message || error,
    );
    return false;
  }

  ADMIN_OPS_EMITTED.set(id, now);
  return true;
}

/** نافذة حصرية لأولوية التكسي الاقتصادي (نفس منطق الباكند). */
function isEconomicPriorityExclusive(row) {
  if (!PRIORITY_CAPTAIN_ENABLED) return false;
  const taxiType = String(row.taxi_type || 'economic')
    .trim()
    .toLowerCase()
    .replace(/[\s_-]+/g, '');
  if (taxiType !== 'economic') return false;
  const payload =
    row.request_payload && typeof row.request_payload === 'object'
      ? row.request_payload
      : {};
  if (String(payload.serviceKind || '').trim() === 'taxi_delivery') return false;
  if (payload.priorityRadarOpened === true) return false;
  const start = Date.parse(row.created_at || payload.createdAt);
  if (!Number.isFinite(start)) return true;
  return Date.now() - start < PRIORITY_EXCLUSIVE_MS;
}

/**
 * مراقبة طلبات التكسي من Supabase (Realtime) — تُبث للعملاء المتصلين فوراً.
 * لا يعتمد على Railway للبث، فالخادم يرى تغييرات قاعدة البيانات بنفسه.
 */
async function watchTaxiRequests(io) {
  let supabase;
  try {
    const { createClient } = require('@supabase/supabase-js');
    supabase = createClient(
      String(process.env.SUPABASE_URL || ''),
      String(process.env.SUPABASE_SERVICE_ROLE_KEY || ''),
      { auth: { persistSession: false, autoRefreshToken: false } }
    );
  } catch (error) {
    console.warn('[alghaith-socket] Supabase watcher disabled:', error?.message || error);
    return null;
  }
  if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
    console.warn('[alghaith-socket] SUPABASE_URL/SERVICE_ROLE_KEY not set — taxi watcher disabled.');
    return null;
  }

  const channel = supabase
    .channel('taxi-requests-realtime')
    .on(
      'postgres_changes',
      { event: 'INSERT', schema: 'public', table: 'taxi_requests' },
      async (payload) => {
        const row = payload?.new || {};
        if (!row.id) return;
        const taxiType = String(row.taxi_type || 'economic').trim() || 'economic';
        const reqPayload =
          row.request_payload && typeof row.request_payload === 'object'
            ? row.request_payload
            : {};
        const createdAt = row.created_at || reqPayload.createdAt;
        const exclusive = isEconomicPriorityExclusive(row);
        const payloadOut = formatPoolPayload(row);
        if (exclusive) {
          // أول 15 ثانية: كابتن الأولوية فقط — لا بث لغرفة النوع.
          const room = driverPersonalRoom(getPriorityCaptainPhone());
          if (room) {
            io.to(room).emit('taxi:pool_new', payloadOut);
          }
        } else {
          // لا تبث لغرفة drivers:<type> — تصل للكباتن المشغولين برحلة.
          // البث للكباتن الأحرار يتم من الباكند (غرف شخصية بعد فلتر الانشغال).
        }
        const customerPhone = normalizeRoomPhone(row.phone);
        if (customerPhone) {
          io.to(`customer:${customerPhone}`).emit('taxi:pool_new', payloadOut);
        }
        // تنبيه لوحة الإدارة (احتياطي إن فشل بث الباكند).
        //
        // الباكند يبثّ `live:ops` لنفس الطلب أيضاً (taxi.js عند الإنشاء)، فالبث
        // هنا كان يضاعف إشعار اللوحة. لذلك نتحقق أولاً: إن كان الطلب مُسجّلاً
        // في admin_notifications فالباكند تولّى الأمر، ونكتفي بتذكّره محلياً
        // لتفادي إعادة البث عند تكرار الحدث من الـ Realtime.
        if (await shouldEmitAdminTaxiOps(row.id, supabase)) {
          io.to('admin:ops').emit('live:ops', {
            type: 'taxi_request',
            orderId: row.id,
            requestNumber:
              reqPayload.requestNumber ||
              reqPayload.request_number ||
              row.id,
            taxiType,
            pickupAddress:
              reqPayload.pickupAddress || reqPayload.pickup_address || '',
            dropoffAddress:
              reqPayload.dropoffAddress || reqPayload.dropoff_address || '',
            fare: reqPayload.fare ?? row.fare,
            distanceKm: reqPayload.distanceKm ?? reqPayload.distance_km,
          });
        }
      }
    )
    .on(
      'postgres_changes',
      { event: 'UPDATE', schema: 'public', table: 'taxi_requests' },
      (payload) => {
        const row = payload?.new || {};
        if (!row.id) return;
        const payloadOut = {
          id: row.id,
          requestId: row.id,
          statusKey: row.status_key || '',
          taxiType: String(row.taxi_type || 'economic').trim(),
        };
        const customerPhone = normalizeRoomPhone(row.phone);
        if (customerPhone) {
          io.to(`customer:${customerPhone}`).emit('taxi:status', payloadOut);
        }
        io.to(`trip:${row.id}`).emit('taxi:status', payloadOut);
      }
    )
    .subscribe();

  console.log('[alghaith-socket] Taxi realtime watcher subscribed');
  channel.on('error', (e) => console.warn('[alghaith-socket] realtime error:', e?.message || e));
  return supabase;
}

function formatPoolPayload(row) {
  const reqPayload =
    row.request_payload && typeof row.request_payload === 'object'
      ? row.request_payload
      : {};
  const taxiType = String(row.taxi_type || 'economic').trim() || 'economic';
  const createdAt = row.created_at || reqPayload.createdAt;
  return {
    id: row.id,
    requestId: row.id,
    statusKey: row.status_key || 'pending',
    statusAr: row.status_ar || reqPayload.statusAr || 'قيد الانتظار',
    taxiType,
    phone: row.phone || reqPayload.phone,
    customerName: reqPayload.customerName || reqPayload.customer_name,
    pickupAddress: reqPayload.pickupAddress || reqPayload.pickup_address,
    dropoffAddress: reqPayload.dropoffAddress || reqPayload.dropoff_address,
    pickupLat: reqPayload.pickupLat ?? reqPayload.pickup_lat,
    pickupLng: reqPayload.pickupLng ?? reqPayload.pickup_lng,
    dropoffLat: reqPayload.dropoffLat ?? reqPayload.dropoff_lat,
    dropoffLng: reqPayload.dropoffLng ?? reqPayload.dropoff_lng,
    distanceKm: reqPayload.distanceKm ?? reqPayload.distance_km,
    fare: reqPayload.fare ?? row.fare,
    fareEconomic: reqPayload.fareEconomic,
    fareSuper: reqPayload.fareSuper,
    noteAr: reqPayload.noteAr || reqPayload.note_ar,
    isAdminCustomer: reqPayload.isAdminCustomer === true,
    serviceKind: reqPayload.serviceKind || undefined,
    createdAt: createdAt || undefined,
    priorityCaptainPhone:
      reqPayload.priorityCaptainPhone || getPriorityCaptainPhone(),
    priorityExclusiveUntil:
      reqPayload.priorityExclusiveUntil ||
      (createdAt
        ? new Date(Date.parse(createdAt) + PRIORITY_EXCLUSIVE_MS).toISOString()
        : undefined),
    priorityRadarOpened: reqPayload.priorityRadarOpened === true,
  };
}

/**
 * عند انضمام الكابتن لغرفة النوع/غرفنه الشخصية: أعد بث الطلبات المعلقة فوراً.
 */
async function emitPendingCatchup(socket, supabase, room) {
  if (!supabase || !socket || typeof room !== 'string') return;
  const trimmed = room.trim();
  let taxiTypeFilter = '';
  let personalPhone = '';
  if (trimmed.startsWith('drivers:')) {
    taxiTypeFilter = trimmed.slice('drivers:'.length).trim() || 'economic';
  } else if (trimmed.startsWith('driver:')) {
    personalPhone = trimmed.slice('driver:'.length).trim();
  } else {
    return;
  }

  try {
    const { data, error } = await supabase
      .from('taxi_requests')
      .select(
        'id, phone, status_key, status_ar, taxi_type, fare, created_at, request_payload',
      )
      .eq('status_key', 'pending')
      .order('created_at', { ascending: false })
      .limit(40);
    if (error) {
      console.warn('[alghaith-socket] catchup query error:', error.message || error);
      return;
    }
    const priorityNorm = normalizeRoomPhone(getPriorityCaptainPhone());
    const personalNorm = personalPhone ? normalizeRoomPhone(personalPhone) : '';
    let emitted = 0;
    for (const row of data || []) {
      const type = String(row.taxi_type || 'economic').trim() || 'economic';
      const exclusive = isEconomicPriorityExclusive(row);

      if (taxiTypeFilter) {
        if (type !== taxiTypeFilter) continue;
        if (exclusive) continue; // الحصري يذهب للغرفة الشخصية فقط
        // لا catch-up جماعي لغرفة النوع — يُعاد ملء القائمة عبر HTTP بعد فلتر الانشغال.
        continue;
      } else if (personalNorm) {
        if (exclusive) {
          if (personalNorm !== priorityNorm) continue;
        } else {
          continue;
        }
      }

      socket.emit('taxi:pool_new', formatPoolPayload(row));
      emitted += 1;
    }
    if (emitted > 0) {
      console.log(
        `[alghaith-socket] catchup emitted=${emitted} room=${trimmed}`,
      );
    }
  } catch (error) {
    console.warn('[alghaith-socket] catchup error:', error?.message || error);
  }
}

async function main() {
  const subscriber = redis.createClient({ url: REDIS_URL });
  const publisher = redis.createClient({ url: REDIS_URL });
  await subscriber.connect();
  await publisher.connect();
  console.log('Redis connected');

  let io = null;

  const server = http.createServer((req, res) => {
    const url = new URL(req.url, `http://${req.headers.host}`);
    const path = url.pathname;

    if (req.method === 'POST' && path === '/api/broadcast') {
      let body = '';
      req.on('data', (chunk) => {
        body += chunk;
      });
      req.on('end', () => {
        try {
          const data = JSON.parse(body);
          if (!timingSafeEqualString(data.key, BROADCAST_KEY)) {
            res.writeHead(403, { 'Content-Type': 'application/json' });
            res.end(JSON.stringify({ error: 'Invalid key' }));
            return;
          }
          const { room, event, payload } = data;
          if (room && event) {
            if (io) {
              io.to(String(room)).emit(event, payload);
            }
            publisher
              .publish(`alghaith:${room}`, JSON.stringify({ event, payload }))
              .catch(() => {});
            res.writeHead(200, { 'Content-Type': 'application/json' });
            res.end(JSON.stringify({ ok: true }));
          } else {
            res.writeHead(400, { 'Content-Type': 'application/json' });
            res.end(JSON.stringify({ error: 'Missing room or event' }));
          }
        } catch (e) {
          res.writeHead(400, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({ error: 'Invalid JSON' }));
        }
      });
      return;
    }

    if (path === '/health') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ok: true, service: 'alghaith-socket' }));
      return;
    }

    res.writeHead(404);
    res.end('Not found');
  });

  io = new Server(server, {
    cors: { origin: '*', methods: ['GET', 'POST'] },
    pingInterval: 10000,
    pingTimeout: 5000,
  });

  // بث طلبات التكسي لحظياً من قاعدة البيانات مباشرة.
  const supabase = await watchTaxiRequests(io);

  io.on('connection', (socket) => {
    console.log(`Client connected: ${socket.id}`);

    socket.on('join', (room) => {
      if (typeof room === 'string' && room.trim()) {
        const trimmed = room.trim();
        socket.join(trimmed);
        // Catch-up: أعد بث الطلبات المفتوحة فور دخول غرفة الكابتن.
        void emitPendingCatchup(socket, supabase, trimmed);
      }
    });

    socket.on('taxi:request-catchup', (payload) => {
      try {
        const data =
          typeof payload === 'string' ? JSON.parse(payload) : payload || {};
        const taxiType = String(data.taxiType || 'economic').trim() || 'economic';
        const phone = String(data.phone || '').trim();
        void emitPendingCatchup(socket, supabase, `drivers:${taxiType}`);
        if (phone) {
          const room = driverPersonalRoom(phone);
          if (room) void emitPendingCatchup(socket, supabase, room);
        }
      } catch (error) {
        console.warn(
          '[alghaith-socket] request-catchup error:',
          error?.message || error,
        );
      }
    });

    socket.on('leave', (room) => {
      if (typeof room === 'string') socket.leave(room.trim());
    });

    socket.on('message', (data) => {
      try {
        const parsed = typeof data === 'string' ? JSON.parse(data) : data;
        if (parsed.room && parsed.event) {
          io.to(String(parsed.room)).emit(parsed.event, parsed.payload);
          publisher
            .publish(
              `alghaith:${parsed.room}`,
              JSON.stringify({ event: parsed.event, payload: parsed.payload }),
            )
            .catch(() => {});
        }
      } catch (_) {}
    });

    // ── إرسال أوامر الكابتن عبر السوكيت (قبول/استلام/إكمال...) ──
    // التطبيق يرسل taxi:driver-action، والخادم يمرّره للباكند الموثّق
    // (بالتوكن نفسه) ثم يعيد النتيجة عبر ack حتى يُعلم التطبيق بالنجاح/الفشل.
    socket.on('taxi:driver-action', async (payload, ack) => {
      try {
        const data =
          typeof payload === 'string' ? JSON.parse(payload) : payload || {};
        const token = String(data.token || '').trim();
        const requestId = String(data.requestId || '').trim();
        const statusKey = String(data.statusKey || '').trim();
        if (!token || !requestId || !statusKey) {
          if (typeof ack === 'function') {
            ack({ ok: false, message: 'Missing token/requestId/statusKey' });
          }
          return;
        }
        // القبول له مسار مخصص (/accept) — لا يعمل عبر /status من pending.
        const isAccept = statusKey === 'accepted';
        const endpoint = isAccept
          ? `${BACKEND_URL}/db/taxi/accept`
          : `${BACKEND_URL}/db/taxi/status`;
        const bodyPayload = isAccept
          ? {
              requestId,
              driverName: data.driverName || undefined,
              vehicleModel: data.vehicleModel || undefined,
              plateNumber: data.plateNumber || undefined,
              driverPhoto: data.driverPhoto || undefined,
              carImage: data.carImage || undefined,
            }
          : {
              requestId,
              statusKey,
              statusAr: data.statusAr || undefined,
              statusEn: data.statusEn || undefined,
              collectedFare: data.collectedFare ?? data.fare ?? undefined,
            };
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 15000);
        const res = await fetch(endpoint, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${token}`,
          },
          body: JSON.stringify(bodyPayload),
          signal: controller.signal,
        });
        clearTimeout(timer);
        const body = await res.text();
        let parsed = null;
        try {
          parsed = JSON.parse(body);
        } catch (_) {}
        if (typeof ack === 'function') {
          ack({ ok: res.ok, status: res.status, data: parsed });
        }
      } catch (error) {
        if (typeof ack === 'function') {
          ack({ ok: false, message: String(error?.message || error) });
        }
      }
    });

    socket.on('disconnect', (reason) => {
      console.log(`Client disconnected: ${socket.id} (${reason})`);
    });
  });

  // نمط القنوات لعدة نسخ من الخادم خلف نفس Redis
  if (typeof subscriber.pSubscribe === 'function') {
    await subscriber.pSubscribe('alghaith:*', (message, channel) => {
      const room = String(channel || '').replace(/^alghaith:/, '');
      try {
        const parsed = JSON.parse(message);
        io.to(room).emit(parsed.event, parsed.payload);
      } catch (e) {
        io.to(room).emit('message', message);
      }
    });
  } else {
    await subscriber.subscribe('alghaith:*', (message, channel) => {
      const room = String(channel || '').replace(/^alghaith:/, '');
      try {
        const parsed = JSON.parse(message);
        io.to(room).emit(parsed.event, parsed.payload);
      } catch (e) {
        io.to(room).emit('message', message);
      }
    });
  }

  // localhost فقط — الوصول العام عبر nginx + HTTPS
  server.listen(PORT, '127.0.0.1', () => {
    console.log(`Socket.io server running on 127.0.0.1:${PORT} (TLS via nginx)`);
  });
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
