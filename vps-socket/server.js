/**
 * Socket.io server — يُشغَّل على VPS لتوفير الاتصال الفوري (WebSocket).
 *
 * متغيرات البيئة:
 *   BROADCAST_KEY  — إلزامي (≥ 24 حرفاً، بدون افتراضي؛ المفتاح القديم المرفوض)
 *   PORT           — افتراضي 3001 (يستمع على 127.0.0.1 فقط خلف nginx TLS)
 *   REDIS_URL      — افتراضي redis://127.0.0.1:6379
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

  io.on('connection', (socket) => {
    console.log(`Client connected: ${socket.id}`);

    socket.on('join', (room) => {
      if (typeof room === 'string' && room.trim()) {
        socket.join(room.trim());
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
