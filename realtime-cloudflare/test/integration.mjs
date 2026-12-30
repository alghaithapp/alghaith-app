import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { io } from 'socket.io-client';

const base = 'http://127.0.0.1:8795';
const key = 'local-test-key-only-32-characters';
const alice = '+9647700000001';
const bob = '+9647700000002';
const sockets = [];

const backend = createServer(async (req, res) => {
  let text = '';
  for await (const chunk of req) text += chunk;
  const data = JSON.parse(text || '{}');
  const token = req.headers.authorization?.slice(7);
  const phone = token === 'alice-token' ? alice : token === 'bob-token' ? bob : null;
  const reply = (status, value) => { res.writeHead(status, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(value)); };
  if (!phone) return reply(401, { message: 'Unauthorized' });
  if (req.url === '/db/realtime/authorize') {
    if (data.room && ![ `customer:${phone}`, `store:${bob}`, `driver:${phone}` ].includes(data.room)) return reply(403, { message: 'Denied' });
    return reply(200, { ok: true, phone, room: data.room, expiresAt: Math.floor(Date.now()/1000) + 3600 });
  }
  if (req.url === '/db/taxi/accept') return reply(200, { id: data.requestId, statusKey: 'accepted' });
  reply(404, {});
});

function connect(token) {
  const socket = io(base, { transports: ['websocket'], auth: { token }, forceNew: true,
    reconnection: false, timeout: 5000 });
  sockets.push(socket);
  return new Promise((resolve, reject) => {
    socket.once('connect', () => resolve(socket));
    socket.once('connect_error', reject);
  });
}

async function broadcast(room, event, payload, authKey = key) {
  const response = await fetch(`${base}/api/broadcast`, { method: 'POST', headers: {'Content-Type':'application/json'},
    body: JSON.stringify({ key: authKey, room, event, payload }) });
  return { status: response.status, ...await response.json() };
}

async function nextEvent(socket, event) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`No ${event} received`)), 4000);
    socket.once(event, (data) => { clearTimeout(timer); resolve(data); });
  });
}

try {
  await new Promise(resolve => backend.listen(8796, '127.0.0.1', resolve));
  assert.equal((await fetch(`${base}/health`)).status, 200);
  await assert.rejects(connect('invalid-token'));
  const customer = await connect('alice-token');
  const merchant = await connect('bob-token');
  assert.deepEqual(await customer.timeout(3000).emitWithAck('join', `customer:${alice}`), { ok: true });
  assert.deepEqual(await merchant.timeout(3000).emitWithAck('join', `customer:${alice}`), { ok: false });
  assert.deepEqual(await merchant.timeout(3000).emitWithAck('join', `customer:${bob}`), { ok: true });
  let leaked = false;
  merchant.on('taxi:location', () => { leaked = true; });
  const received = nextEvent(customer, 'taxi:location');
  assert.equal((await broadcast(`customer:${alice}`, 'taxi:location', { lat: 32.1 })).delivered, 1);
  assert.deepEqual(await received, {lat:32.1});
  assert.equal(leaked, false);
  assert.equal((await broadcast(`customer:${alice}`, 'taxi:location', {}, 'wrong')).status, 403);
  // Latest validated tracking sample is retained at the edge for reconnection.
  const sample = { id: 'tracking-trip', driverLat: 32.1, driverLng: 44.7, updatedAt: new Date().toISOString(), liveEtaSeconds: 20 };
  await broadcast(`customer:${alice}`, 'taxi:location', sample);
  await new Promise(resolve => setTimeout(resolve, 100));
  const resumed = await connect('alice-token');
  const replay = nextEvent(resumed, 'taxi:location');
  const replayStart = performance.now();
  assert.deepEqual(await resumed.timeout(3000).emitWithAck('join', `customer:${alice}`), {ok:true});
  const replayed = await replay;
  assert.equal(replayed.id, sample.id);
  assert.equal(replayed.driverLat, sample.driverLat);
  assert.equal(replayed.driverLng, sample.driverLng);
  console.log(`Tracking replay: ${Math.round(performance.now() - replayStart)} ms`);
  await broadcast(`customer:${alice}`, 'taxi:location', {...sample, driverLat: 33, updatedAt: new Date(Date.now()-1000).toISOString()});
  await new Promise(resolve => setTimeout(resolve, 100));
  const again = await connect('alice-token');
  const latest = nextEvent(again, 'taxi:location');
  await again.timeout(3000).emitWithAck('join', `customer:${alice}`);
  assert.equal((await latest).driverLat, sample.driverLat);
  await broadcast(`customer:${alice}`, 'taxi:status', { id:sample.id, statusKey:'completed' });
  await new Promise(resolve => setTimeout(resolve, 100));
  await broadcast(`customer:${alice}`, 'taxi:location', {...sample, updatedAt: new Date().toISOString()});
  await new Promise(resolve => setTimeout(resolve, 100));
  const finished = await connect('alice-token');
  let staleReplay = false;
  finished.on('taxi:location', () => { staleReplay = true; });
  await finished.timeout(3000).emitWithAck('join', `customer:${alice}`);
  await new Promise(resolve => setTimeout(resolve, 150));
  assert.equal(staleReplay, false);
  resumed.disconnect(); again.disconnect(); finished.disconnect();

  assert.equal((await merchant.timeout(3000).emitWithAck('message', { room:`customer:${alice}` })).ok, false);
  assert.equal((await customer.timeout(3000).emitWithAck('taxi:driver-action', {token:'alice-token', requestId:'test-trip',statusKey:'accepted'})).ok, true);
  await customer.timeout(3000).emitWithAck('join', `store:${bob}`);
  await merchant.timeout(3000).emitWithAck('join', `store:${bob}`);
  const privateMessage = nextEvent(merchant, 'message');
  assert.equal((await broadcast(`store:${bob}`, 'message', {sender_phone: bob,receiver_phone:'+9647700000003',content:'private'})).delivered, 1);
  await privateMessage;
  assert.deepEqual(await customer.timeout(3000).emitWithAck('leave', `customer:${alice}`), { ok: true });
  assert.equal((await broadcast(`customer:${alice}`, 'taxi:location', {})).delivered, 0);
  await new Promise(resolve=>setTimeout(resolve, 30000));
  assert.equal(customer.connected, true, 'Engine.IO heartbeat should keep the connection alive');
  console.log('PASS: Socket.IO handshake, authenticated room isolation, broadcast, private chat filtering, driver action, leave and heartbeat');
} finally {
  sockets.forEach(socket=>socket.disconnect());
  backend.close();
}
