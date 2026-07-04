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

function assertCanPublishEdenPrinting(phone, category) {
  if (!isEdenPrintingCategory(category)) return;
  if (isEdenPrintingOwnerPhone(phone)) return;
  const err = new Error('غير مصرح بالنشر في مطبعة جنة عدن.');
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
