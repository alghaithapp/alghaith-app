/**
 * تطبيع أرقام الهاتف دون افتراض دولة واحدة.
 *
 * - الصيغ الدولية الصريحة (+ / 00) تُحفظ كما هي.
 * - `07…` يبقى رقماً عراقياً محلياً بصيغة `964…`.
 * - `09…` يبقى رقماً محلياً بصيغة `98…` (بدون قائمة اختيار دول).
 * - أي صيغة دولية أخرى تُحفظ بدون تغيير.
 *
 * كما يوجد إصلاح توافق للنسخ القديمة من التطبيق التي كانت
 * تحقن رمز `964` قبل رقم محلي يبدأ بـ `09`.
 */

/** بادئات محلية مدعومة -> رمز الدولة. */
const LOCAL_PREFIX_CALLING_CODES = Object.freeze({
  '07': '964',
  '09': '98',
});

function digitsOnly(value) {
  return String(value == null ? '' : value).replace(/\D/g, '');
}

/**
 * يرجع الأرقام بصيغة E.164 بدون علامة `+`، أو نص فارغ إذا كان الرقم غير صالح.
 * @param {unknown} phone
 * @returns {string}
 */
function normalizePhoneToE164Digits(phone) {
  const raw = String(phone == null ? '' : phone).trim();
  if (!raw) return '';

  let digits = digitsOnly(raw);
  if (!digits) return '';

  // رقم مراجع التطبيق.
  if (digits === '000000000') return '9647000000000';

  // 00 هي صيغة دولية مستخدمة شائعة.
  if (digits.startsWith('00')) digits = digits.slice(2);
  if (!digits) return '';

  // إصلاح توافق مع بناء التطبيق السابق:
  // 964 + رقم محلي يبدأ بـ 09 كان يصبح 9649… وهو غير صالح.
  if (/^9649\d{9}$/.test(digits)) {
    digits = `98${digits.slice(3)}`;
  }

  if (digits.startsWith('0')) {
    if (digits.length === 11) {
      const callingCode = LOCAL_PREFIX_CALLING_CODES[digits.slice(0, 2)] || '964';
      return `${callingCode}${digits.slice(1)}`;
    }
    // رقم محلي بطول غير معروف: لا نخمّن الدولة.
    return '';
  }

  // رقم عراقي بدون الصفر الأول.
  if (digits.length === 10 && digits.startsWith('7')) {
    return `964${digits}`;
  }

  if (digits.length < 8 || digits.length > 15) return '';
  return digits;
}

/** الصيغة الدولية المستخدمة للتخزين والعرض. */
function normalizePhoneToE164(phone) {
  const digits = normalizePhoneToE164Digits(phone);
  return digits ? `+${digits}` : '';
}

/**
 * صيغ بديلة موثوقة لنفس الرقم (تُستخدم في البحث في Supabase).
 * @param {unknown} phone
 * @returns {string[]}
 */
function getCanonicalPhoneVariants(phone) {
  const canonical = normalizePhoneToE164(phone);
  if (!canonical) {
    const trimmed = String(phone == null ? '' : phone).trim();
    return trimmed ? [trimmed] : [];
  }

  const digits = canonical.slice(1);
  const variants = new Set([canonical, digits]);

  if (digits.startsWith('964') && digits.length === 13) {
    const national = digits.slice(3);
    variants.add(`0${national}`);
    variants.add(national);
  }

  if (digits.startsWith('98') && digits.length === 12) {
    const national = digits.slice(2);
    variants.add(`0${national}`);
    variants.add(national);
  }

  return [...variants];
}

module.exports = {
  LOCAL_PREFIX_CALLING_CODES,
  digitsOnly,
  normalizePhoneToE164,
  normalizePhoneToE164Digits,
  getCanonicalPhoneVariants,
};
