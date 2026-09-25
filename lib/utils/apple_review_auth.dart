import '../core/utils/phone_utils.dart';

/// حساب تجريبي لمراجعي App Store — لا يُرسل OTP حقيقي.
class AppleReviewAuth {
  const AppleReviewAuth._();

  static const String demoCode = '123456';

  static const Set<String> _demoDigits = {
    '000000000',
    '07000000000',
    '96400000000',
    '9647000000000',
    '7000000000',
  };

  static String digitsOnly(String phone) => PhoneUtils.digitsOnly(phone);

  static bool isDemoPhone(String phone) {
    final digits = digitsOnly(phone);
    if (digits.isEmpty) return false;
    if (_demoDigits.contains(digits)) return true;
    if (digits.endsWith('000000000') && digits.replaceAll('0', '').length <= 2) {
      return true;
    }
    return false;
  }

  /// يحوّل 000000000 إلى 07000000000 ليتوافق مع التحقق العراقي.
  static String canonicalizeInput(String phone) {
    final digits = digitsOnly(phone);
    if (digits == '000000000') return '07000000000';
    return phone.trim();
  }

  /// يحوّل الرقم إلى صيغة E.164 الصحيحة دون افتراض دولة واحدة.
  static String toE164(String phone) => PhoneUtils.normalize(phone);
}
