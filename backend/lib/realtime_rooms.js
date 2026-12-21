'use strict';

const { normalizePhoneToE164 } = require('./phone_e164');

const PERSONAL_ROOMS = new Set(['customer', 'merchant', 'driver', 'courier', 'user']);
const CHAT_ROOMS = new Set(['order', 'taxi', 'store', 'support']);

function canonicalRoom(raw) {
  const room = typeof raw === 'string' ? raw.trim() : '';
  if (room === 'couriers' || room === 'admin:ops') return room;
  const colon = room.indexOf(':');
  if (colon < 1 || room.length > 240) return '';
  const type = room.slice(0, colon);
  const id = room.slice(colon + 1);
  if (PERSONAL_ROOMS.has(type)) {
    const phone = normalizePhoneToE164(id);
    return phone ? `${type}:${phone}` : '';
  }
  if (type === 'drivers' && ['economic', 'six_seater', 'starx11'].includes(id)) return room;
  if ((type === 'trip' || CHAT_ROOMS.has(type)) && id.trim()) return room;
  return '';
}

module.exports = { canonicalRoom, PERSONAL_ROOMS, CHAT_ROOMS };
