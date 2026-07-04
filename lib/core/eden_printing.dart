/// مطبعة جنة عدن — قسم خاص بصاحب التطبيق.
class EdenPrinting {
  EdenPrinting._();

  static const String categoryId = 'eden_printing';
  static const String storeName = 'مطبعة جنة عدن';

  /// الرقم الوحيد المسموح له بالنشر (نفس رقم واتساب المطبعة).
  static const String ownerPhone = '9647725053888';

  /// آخر 10 أرقام للمقارنة بين صيغ الهاتف المختلفة.
  static const String ownerPhoneCore = '7725053888';

  static String digitsOnly(String? phone) =>
      (phone ?? '').replaceAll(RegExp(r'\D'), '');

  static bool isOwnerPhone(String? phone) {
    final digits = digitsOnly(phone);
    if (digits.length < 10) return false;
    return digits.substring(digits.length - 10) == ownerPhoneCore;
  }

  static String whatsappMessageForSample({
    required String name,
    required String description,
  }) {
    final buffer = StringBuffer()
      ..writeln('السلام عليكم،')
      ..writeln('أريد الاستفسار عن نموذج عمل من مطبعة جنة عدن:')
      ..writeln('الاسم: $name');
    final desc = description.trim();
    if (desc.isNotEmpty) {
      buffer.writeln('الوصف: $desc');
    }
    buffer.write('أرجو تزويدي بالتفاصيل والسعر.');
    return buffer.toString();
  }
}
