import { DurableObject } from 'cloudflare:workers';

const PING_INTERVAL = 25000;
const PING_TIMEOUT = 20000;
const AUTH_TIMEOUT = 10000;
const MAX_PAYLOAD = 512 * 1024;
const MAX_CONNECTIONS = 1000;
const MAX_ROOMS = 24;
const LOCATION_TTL_MS = 90_000;
const LOCATION_PREFIX = 'taxi-location:';
const TERMINAL_TRIP_STATES = new Set(['completed', 'cancelled', 'canceled', 'rejected', 'expired']);

function locationSnapshot(payload) {
  const id = typeof payload?.id === 'string' ? payload.id.trim() : '';
  const driverLat = payload?.driverLat;
  const driverLng = payload?.driverLng;
  const at = Date.parse(payload?.updatedAt || '');
  const now = Date.now();
  if (!id || id.length > 128 || !Number.isFinite(driverLat) || !Number.isFinite(driverLng) ||
      !driverLat || !driverLng || Math.abs(driverLat) > 90 || Math.abs(driverLng) > 180 ||
      !Number.isFinite(at) || at < now - LOCATION_TTL_MS || at > now + 10_000) return null;
  return { id, driverLat, driverLng, updatedAt: new Date(at).toISOString(),
    liveEtaSeconds: Number.isFinite(payload.liveEtaSeconds) ? payload.liveEtaSeconds : null,
    liveEtaDistanceKm: Number.isFinite(payload.liveEtaDistanceKm) ? payload.liveEtaDistanceKm : null };
}

function json(body, status = 200) {
  return Response.json(body, { status });
}

async function validKey(candidate, expected) {
  if (typeof candidate !== 'string' || typeof expected !== 'string' || expected.length < 24) return false;
  const encode = (value) => crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  const [left, right] = await Promise.all([encode(candidate), encode(expected)]);
  let difference = 0;
  const a = new Uint8Array(left), b = new Uint8Array(right);
  for (let i = 0; i < a.length; i++) difference |= a[i] ^ b[i];
  return difference === 0;
}

function send(socket, data) {
  try { socket.send(data); } catch { try { socket.close(1011, 'send failed'); } catch {} }
}

function eventPacket(event, data) {
  return '42' + JSON.stringify([event, data]);
}

function ack(socket, id, value) {
  if (id) send(socket, '43' + id + JSON.stringify([value]));
}

function phoneKey(value) {
  let digits = String(value || '').replace(/\D/g, '');
  if (digits.startsWith('00')) digits = digits.slice(2);
  if (/^07\d{9}$/.test(digits)) return '964' + digits.slice(1);
  if (/^09\d{9}$/.test(digits)) return '98' + digits.slice(1);
  if (/^7\d{9}$/.test(digits)) return '964' + digits;
  return digits;
}

// Store conversations share a merchant thread ID across shoppers. Each private
// event must be limited to its actual parties (including the merchant).
function canReceive(room, event, payload, phone) {
  if (!room.startsWith('store:')) return true;
  const merchant = phoneKey(room.slice(6).split('|')[0]);
  const actor = phoneKey(phone);
  if (!actor) return false;
  if (merchant === actor) return true;
  const parties = [payload?.sender_phone, payload?.receiver_phone, payload?.senderPhone,
    payload?.receiverPhone, payload?.readerPhone, payload?.otherPartyPhone, payload?.phone];
  return parties.some((party) => phoneKey(party) === actor);
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method === 'GET' && url.pathname === '/health') {
      return json({ ok: true, service: 'alghaith-realtime', transport: 'socket.io-websocket' });
    }
    const hub = env.REALTIME.get(env.REALTIME.idFromName('alghaith-v1'));
    if (request.method === 'POST' && url.pathname === '/api/broadcast') {
      if (Number(request.headers.get('content-length') || 0) > MAX_PAYLOAD) return json({ error: 'Payload too large' }, 413);
      try {
        const text = await request.text();
        if (text.length > MAX_PAYLOAD) return json({ error: 'Payload too large' }, 413);
        const { key, room, event, payload } = JSON.parse(text);
        if (!await validKey(key, env.BROADCAST_KEY)) return json({ error: 'Forbidden' }, 403);
        if (typeof room !== 'string' || !room.trim() || room.length > 240 ||
            typeof event !== 'string' || !event.trim() || event.length > 100) return json({ error: 'Invalid room or event' }, 400);
        return hub.fetch('https://realtime.internal/broadcast', {
          method: 'POST', body: JSON.stringify({ room: room.trim(), event: event.trim(), payload: payload ?? {} }),
        });
      } catch { return json({ error: 'Invalid request' }, 400); }
    }
    if (request.method === 'GET' && /^\/socket\.io\/?$/.test(url.pathname)) {
      if (request.headers.get('Upgrade')?.toLowerCase() !== 'websocket' ||
          url.searchParams.get('EIO') !== '4' || url.searchParams.get('transport') !== 'websocket') {
        return json({ error: 'WebSocket transport required' }, 400);
      }
      return hub.fetch(request);
    }
    return json({ error: 'Not found' }, 404);
  },
};

export class RealtimeHub extends DurableObject {
  constructor(ctx, env) { super(ctx, env); }

  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname === '/broadcast' && request.method === 'POST') {
      const { room, event, payload } = await request.json();
      // Only server-authenticated broadcasts may populate the tracking snapshot.
      // A storage failure must never delay the live event or its existing fallback.
      const packet = eventPacket(event, payload);
      let delivered = 0;
      for (const socket of this.ctx.getWebSockets()) {
        const state = socket.deserializeAttachment();
        if (state?.phone && state.expiresAt > Date.now() && state.rooms.includes(room) &&
            canReceive(room, event, payload, state.phone)) {
          send(socket, packet);
          delivered++;
        }
      }
      if (room.startsWith('customer:') && (event === 'taxi:location' || event === 'taxi:status')) {
        this.ctx.waitUntil(this.rememberTripLocation(room, event, payload).catch(() => {}));
      }
      return json({ ok: true, delivered });
    }
    if (request.headers.get('Upgrade')?.toLowerCase() !== 'websocket') return json({ error: 'Not found' }, 404);
    if (this.ctx.getWebSockets().length >= MAX_CONNECTIONS) return json({ error: 'Capacity reached' }, 503);
    const [client, server] = Object.values(new WebSocketPair());
    const id = crypto.randomUUID();
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ id, phone: null, token: null, rooms: [], aliases: {}, expiresAt: 0,
      authDeadline: Date.now() + AUTH_TIMEOUT, nextPing: Date.now() + PING_INTERVAL, pongDeadline: 0 });
    send(server, '0' + JSON.stringify({ sid: id, upgrades: [], pingInterval: PING_INTERVAL,
      pingTimeout: PING_TIMEOUT, maxPayload: MAX_PAYLOAD }));
    await this.scheduleAlarm();
    return new Response(null, { status: 101, webSocket: client });
  }

  async authorize(token, room) {
    const response = await fetch(`${this.env.BACKEND_URL}/db/realtime/authorize`, {
      method: 'POST', headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(room ? { room } : {}), signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) return null;
    const result = await response.json();
    return result?.ok && result.phone ? result : null;
  }

  async webSocketMessage(socket, message) {
    const state = socket.deserializeAttachment();
    if (!state || typeof message !== 'string' || message.length > MAX_PAYLOAD) {
      socket.close(1009, 'Invalid message'); return;
    }
    if (message === '3') {
      socket.serializeAttachment({ ...state, pongDeadline: 0 }); return;
    }
    if (message === '1' || message === '41') { socket.close(1000, 'Disconnected'); return; }
    if (message.startsWith('40') && !state.phone) {
      let token = '';
      try { token = String(JSON.parse(message.slice(2) || '{}').token || '').trim(); } catch {}
      try {
        if (!token || token.length > 4096 || state.authDeadline <= Date.now()) throw new Error('Unauthorized');
        const identity = await this.authorize(token);
        if (!identity) throw new Error('Unauthorized');
        const expiresAt = Math.min(Number(identity.expiresAt) * 1000, Date.now() + 30 * 60000);
        if (!Number.isFinite(expiresAt) || expiresAt <= Date.now()) throw new Error('Expired session');
        const latest = socket.deserializeAttachment();
        if (!latest || latest.phone) return;
        socket.serializeAttachment({ ...latest, phone: identity.phone, token, expiresAt });
        send(socket, '40' + JSON.stringify({ sid: state.id }));
        await this.scheduleAlarm();
      } catch {
        send(socket, '44' + JSON.stringify({ message: 'Unauthorized' }));
        socket.close(1008, 'Unauthorized');
      }
      return;
    }
    if (!state.phone || state.expiresAt <= Date.now()) { socket.close(1008, 'Unauthorized'); return; }
    // Socket.IO event packet and optional acknowledgement ID (default namespace).
    const match = /^42(\d*)(\[.*\])$/s.exec(message);
    if (!match) return;
    const [, ackId, encoded] = match;
    let event, payload;
    try { [event, payload] = JSON.parse(encoded); } catch { return; }
    if (event === 'leave') {
      if (typeof payload !== 'string') return;
      const aliases = { ...state.aliases };
      const requested = payload.trim();
      const room = aliases[requested];
      delete aliases[requested];
      const rooms = room && !Object.values(aliases).includes(room)
        ? state.rooms.filter((item) => item !== room) : state.rooms;
      socket.serializeAttachment({ ...state, rooms, aliases });
      ack(socket, ackId, { ok: true });
      return;
    }
    if (event === 'join') {
      if (typeof payload !== 'string' || !payload.trim() || payload.length > 240) return;
      try {
        const auth = await this.authorize(state.token, payload);
        if (!auth?.room) { ack(socket, ackId, { ok: false }); return; }
        const latest = socket.deserializeAttachment();
        if (!latest || latest.token !== state.token || latest.expiresAt <= Date.now()) return;
        const rooms = new Set(latest.rooms);
        const aliases = { ...latest.aliases };
        if (rooms.size >= MAX_ROOMS && !rooms.has(auth.room) ||
            Object.keys(aliases).length >= MAX_ROOMS && !Object.hasOwn(aliases, payload.trim())) {
          ack(socket, ackId, { ok: false }); return;
        }
        rooms.add(auth.room);
        aliases[payload.trim()] = auth.room;
        socket.serializeAttachment({ ...latest, rooms: [...rooms], aliases });
        ack(socket, ackId, { ok: true });
        if (auth.room.startsWith('customer:')) {
          this.ctx.waitUntil(this.replayTripLocation(socket, auth.room).catch(() => {}));
        }
      } catch { ack(socket, ackId, { ok: false }); }
      return;
    }
    // Current clients refresh the pending trip list through the authenticated HTTP API on reconnect.
    if (event === 'taxi:request-catchup') { ack(socket, ackId, { ok: true }); return; }
    if (event === 'taxi:driver-action' && ackId) {
      await this.driverAction(socket, ackId, state, payload); return;
    }
    // Client-provided arbitrary broadcast events are never trusted.
    ack(socket, ackId, { ok: false, message: 'Event not allowed' });
  }

  async rememberTripLocation(room, event, payload) {
    const key = LOCATION_PREFIX + room;
    const snapshot = event === 'taxi:location' ? locationSnapshot(payload) : null;
    const terminal = event === 'taxi:status' && TERMINAL_TRIP_STATES.has(payload?.statusKey);
    if (!snapshot && !terminal) return;
    const id = snapshot?.id ?? String(payload?.id || '').trim();
    if (!id) return;
    const at = snapshot ? Date.parse(snapshot.updatedAt) : Date.now();
    const expiresAt = at + LOCATION_TTL_MS;
    await this.ctx.storage.transaction(async transaction => {
      const previous = await transaction.get(key);
      if (terminal && previous && previous.id !== id) return;
      if (snapshot && previous?.id === id && previous.terminal && previous.expiresAt > Date.now()) return;
      if (snapshot && previous && previous.at > at) return;
      await transaction.put(key, { id, at, expiresAt, terminal, snapshot });
    });
    const alarm = await this.ctx.storage.getAlarm();
    if (alarm === null || expiresAt < alarm) await this.ctx.storage.setAlarm(Math.max(Date.now() + 1, expiresAt));
  }

  async replayTripLocation(socket, room) {
    const stored = await this.ctx.storage.get(LOCATION_PREFIX + room);
    if (!stored?.snapshot || stored.terminal || stored.expiresAt <= Date.now()) return;
    const current = socket.deserializeAttachment();
    if (current?.phone && current.expiresAt > Date.now() && current.rooms.includes(room)) {
      send(socket, eventPacket('taxi:location', stored.snapshot));
    }
  }

  async expireTripLocations(now) {
    let next = Infinity;
    let startAfter;
    do {
      const rows = await this.ctx.storage.list({ prefix: LOCATION_PREFIX, limit: 128, ...(startAfter ? { startAfter } : {}) });
      if (!rows.size) break;
      for (const [key, value] of rows) {
        startAfter = key;
        if (value.expiresAt <= now) {
          await this.ctx.storage.transaction(async transaction => {
            const current = await transaction.get(key);
            if (current?.expiresAt <= now) await transaction.delete(key);
          });
        } else next = Math.min(next, value.expiresAt);
      }
      if (rows.size < 128) break;
    } while (true);
    return next;
  }

  async driverAction(socket, ackId, state, payload) {
    try {
      const data = typeof payload === 'string' ? JSON.parse(payload) : payload || {};
      if (!data.requestId || !data.statusKey) throw new Error('Invalid action');
      let token = state.token;
      if (data.token && data.token !== token) {
        const identity = await this.authorize(data.token);
        if (identity?.phone !== state.phone) throw new Error('Invalid action token');
        token = data.token;
      }
      const accept = data.statusKey === 'accepted';
      const body = accept
        ? { requestId: data.requestId, driverName: data.driverName, vehicleModel: data.vehicleModel,
            plateNumber: data.plateNumber, driverPhoto: data.driverPhoto, carImage: data.carImage }
        : { requestId: data.requestId, statusKey: data.statusKey, statusAr: data.statusAr,
            statusEn: data.statusEn, collectedFare: data.collectedFare ?? data.fare };
      const response = await fetch(`${this.env.BACKEND_URL}/db/taxi/${accept ? 'accept' : 'status'}`, {
        method: 'POST', headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(body), signal: AbortSignal.timeout(9000),
      });
      ack(socket, ackId, { ok: response.ok, status: response.status, data: await response.json().catch(() => null) });
    } catch { ack(socket, ackId, { ok: false, message: 'Unable to process action' }); }
  }

  async scheduleAlarm() {
    let next = Infinity;
    for (const socket of this.ctx.getWebSockets()) {
      const state = socket.deserializeAttachment();
      if (!state) continue;
      next = Math.min(next, state.phone ? state.expiresAt : state.authDeadline,
        state.pongDeadline || state.nextPing);
    }
    if (Number.isFinite(next)) {
      const current = await this.ctx.storage.getAlarm();
      if (current === null || next < current) await this.ctx.storage.setAlarm(Math.max(Date.now() + 1, next));
    }
  }

  async alarm() {
    const now = Date.now();
    for (const socket of this.ctx.getWebSockets()) {
      const state = socket.deserializeAttachment();
      if (!state || (!state.phone && state.authDeadline <= now) ||
          (state.phone && state.expiresAt <= now) || (state.pongDeadline && state.pongDeadline <= now)) {
        try { socket.close(4001, 'Session expired'); } catch {}
        continue;
      }
      if (!state.pongDeadline && state.nextPing <= now) {
        send(socket, '2');
        socket.serializeAttachment({ ...state, nextPing: now + PING_INTERVAL, pongDeadline: now + PING_TIMEOUT });
      }
    }
    // Alarms are one-shot; schedule the next heartbeat only if connections remain.
    await this.ctx.storage.deleteAlarm();
    await this.scheduleAlarm();
    const nextLocation = await this.expireTripLocations(now);
    const scheduled = await this.ctx.storage.getAlarm();
    if (Number.isFinite(nextLocation) && (scheduled === null || nextLocation < scheduled)) {
      await this.ctx.storage.setAlarm(Math.max(Date.now() + 1, nextLocation));
    }
  }

  webSocketClose(socket) { try { socket.close(); } catch {} }
  webSocketError(socket) { try { socket.close(1011, 'WebSocket error'); } catch {} }
}
