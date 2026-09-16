import '../../../core/utils/phone_utils.dart';

/// إعدادات خدمة صرف الرواتب وشحن البطاقة.
class SalaryCashoutConstants {
  SalaryCashoutConstants._();

  /// الكابتن المستلم لإشعارات الطلبات (+9647714520553).
  static const String courierPhoneLocal = '07714520553';

  /// صاحب الخدمة — واتساب للتواصل مع الزبائن.
  static const String ownerWhatsAppLocal = '07807800707';
  static const String ownerWhatsApp = '9647807800707';

  static bool isHandlerPhone(String? phone) {
    final value = (phone ?? '').trim();
    if (value.isEmpty) return false;
    return PhoneUtils.overlap(value, courierPhoneLocal);
  }
}
