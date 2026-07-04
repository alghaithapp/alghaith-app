const { phonesOverlap, getPhoneVariants } = require('../supabase_repo/common');

/** مطبعة جنة عدن — قسم خاص بصاحب التطبيق. */
const EDEN_PRINTING_CATEGORY = 'eden_printing';
const EDEN_PRINTING_STORE_NAME = 'مطبعة جنة عدن';
/** الرقم الوحيد المسموح له بالنشر (نفس رقم واتساب المطبعة). */
const EDEN_PRINTING_OWNER_PHONE = '9647725053888';

function isEdenPrintingCategory(category) {
  return String(category || '').trim() === EDEN_PRINTING_CATEGORY;
}

function isEdenPrintingOwnerPhone(phone) {
  return phonesOverlap(phone, EDEN_PRINTING_OWNER_PHONE);
}

function profileHasEdenPrintingService(profile) {
  if (!profile || typeof profile !== 'object') return false;
  const primary = String(profile.primary_service_id || '').trim();
  if (primary === EDEN_PRINTING_CATEGORY) return true;
  const serviceIds = profile.service_ids ?? profile.serviceIds;
  if (Array.isArray(serviceIds)) {
    return serviceIds
      .map((item) => String(item || '').trim())
      .includes(EDEN_PRINTING_CATEGORY);
  }
  const store = profile.store_data ?? profile.storeData;
  if (store && typeof store === 'object') {
    const storeIds = store.service_ids ?? store.serviceIds;
    if (Array.isArray(storeIds)) {
      return storeIds
        .map((item) => String(item || '').trim())
        .includes(EDEN_PRINTING_CATEGORY);
    }
  }
  return false;
}

function assertCanPublishEdenPrinting(phone, category, merchantProfile = null) {
  if (!isEdenPrintingCategory(category)) return;
  if (isEdenPrintingOwnerPhone(phone)) return;
  if (profileHasEdenPrintingService(merchantProfile)) return;
  const err = new Error('غير مصرح بالنشر في قسم المطابع والإعلانات.');
  err.code = 'EDEN_PRINTING_FORBIDDEN';
  throw err;
}

module.exports = {
  EDEN_PRINTING_CATEGORY,
  EDEN_PRINTING_STORE_NAME,
  EDEN_PRINTING_OWNER_PHONE,
  isEdenPrintingCategory,
  isEdenPrintingOwnerPhone,
  assertCanPublishEdenPrinting,
  getPhoneVariants,
};
