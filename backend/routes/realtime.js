'use strict';

const express = require('express');
const { normalizePhoneToE164 } = require('../lib/phone_e164');
const { normalizeTaxiType } = require('../services/taxi_pricing_service');
const { phonesOverlap, selectSingle } = require('../supabase_repo/common');
const { requireOptionalAuthorizedPhone } = require('./_middleware');

const { canonicalRoom, PERSONAL_ROOMS, CHAT_ROOMS } = require('../lib/realtime_rooms');

const approved = (profile) => profile?.isApproved === true && profile?.isSuspended !== true;

async function authorizeRoom(phone, room, staff, deps = {}) {
  const operators = deps.operators || require('../supabase_repo/operator_profiles');
  const chat = deps.chat || require('../supabase_repo/chat');
  const admin = deps.admin || require('../supabase_repo/users');
  const find = deps.selectSingle || selectSingle;
  const canonical = canonicalRoom(room);
  if (!canonical) return null;
  if (staff) {
    // POS staff sessions belong to the store, not to its other app roles.
    return canonical.startsWith('merchant:') && phonesOverlap(phone, canonical.slice(9)) ? canonical : null;
  }
  if (canonical === 'admin:ops') {
    await admin.assertAdminAccess(phone);
    return canonical;
  }
  if (canonical === 'couriers') return approved(await operators.getCourierProfile(phone)) ? canonical : null;
  const colon = canonical.indexOf(':');
  const type = canonical.slice(0, colon), id = canonical.slice(colon + 1);
  if (PERSONAL_ROOMS.has(type)) {
    if (!phonesOverlap(phone, id)) return null;
    if (type === 'driver' && !approved(await operators.getDriverProfile(phone))) return null;
    if (type === 'courier' && !approved(await operators.getCourierProfile(phone))) return null;
    return canonical;
  }
  if (type === 'drivers') {
    const profile = await operators.getDriverProfile(phone);
    return approved(profile) && profile?.services?.taxi !== false &&
      normalizeTaxiType(profile.taxiType || profile.taxi_type || 'economic') === id ? canonical : null;
  }
  if (type === 'trip') {
    // Live location is delivered to the trip's customer. Captains receive their own driver-room events.
    const trip = await find('taxi_requests', 'id', id);
    return trip && phonesOverlap(phone, trip.phone || trip.request_payload?.customerPhone) ? canonical : null;
  }
  if (CHAT_ROOMS.has(type)) {
    await chat.assertCanAccessThread(type, id, phone);
    return canonical;
  }
  return null;
}

const router = express.Router();
router.post('/authorize', async (req, res) => {
  const phone = requireOptionalAuthorizedPhone(req, res);
  if (!phone) return;
  try {
    const staff = req.kashierStaff;
    if (staff) {
      const market = require('../supabase_repo/kashier_market');
      await market.assertStaffTokenValid({ staffId: staff.staffId, iat: staff.iat, merchantPhone: phone });
    }
    const room = req.body?.room;
    const canonical = room === undefined ? null : await authorizeRoom(phone, room, staff);
    if (room !== undefined && !canonical) return res.status(403).json({ message: 'Room access denied.' });
    return res.json({ ok: true, phone: normalizePhoneToE164(phone), expiresAt: req.authSessionExpiresAt, room: canonical });
  } catch {
    return res.status(403).json({ message: 'Realtime authorization denied.' });
  }
});

module.exports = { router, canonicalRoom, authorizeRoom };
