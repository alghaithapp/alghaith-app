const { resolvePhoneKey, phonesOverlap } = require('../supabase_repo/common');

/** كابتن يستلم إشعارات الطلبات ويديرها. */
const COURIER_PHONE_DISPLAY = '07714520553';

/** صاحب الخدمة — للتواصل عبر واتساب فقط (لا يستلم إشعارات الطلبات). */
const OWNER_WHATSAPP_DISPLAY = '07807800707';

let _courierPhoneKeyPromise = null;

async function getSalaryCashoutHandlerPhoneKey() {
  if (!_courierPhoneKeyPromise) {
    _courierPhoneKeyPromise = resolvePhoneKey(COURIER_PHONE_DISPLAY);
  }
  return _courierPhoneKeyPromise;
}

async function isSalaryCashoutHandlerPhone(phone) {
  const candidate = String(phone || '').trim();
  if (!candidate) return false;
  const courierKey = await getSalaryCashoutHandlerPhoneKey();
  return phonesOverlap(candidate, courierKey);
}

function getSalaryCashoutPublicConfig() {
  return {
    contactPhone: OWNER_WHATSAPP_DISPLAY,
    contactPhoneDisplay: OWNER_WHATSAPP_DISPLAY,
    whatsappPhone: '9647807800707',
    courierPhone: COURIER_PHONE_DISPLAY,
  };
}

module.exports = {
  COURIER_PHONE_DISPLAY,
  OWNER_WHATSAPP_DISPLAY,
  HANDLER_PHONE_DISPLAY: COURIER_PHONE_DISPLAY,
  getSalaryCashoutHandlerPhoneKey,
  isSalaryCashoutHandlerPhone,
  getSalaryCashoutPublicConfig,
};
