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

  static bool isPinnedStore(Map<String, dynamic>? profile) {
    if (profile == null) return false;
    if (profile['__eden_printing_pinned__'] == true) return true;
    return isOwnerPhone(
      profile['phone']?.toString() ??
          profile['merchant_phone']?.toString() ??
          profile['merchantPhone']?.toString(),
    );
  }

  /// بطاقة ثابتة لمطبعة جنة عدن — تظهر أولاً في قائمة المطابع.
  static Map<String, dynamic> pinnedStoreBundle() {
    return {
      'profile': <String, dynamic>{
        '__eden_printing_pinned__': true,
        'phone': ownerPhone,
        'store_name': storeName,
        'name': storeName,
        'primary_service_id': categoryId,
        'is_open': true,
        'cover_image_url': 'assets/images/cat_eden_printing.png',
        'description': 'معرض نماذج أعمال — طباعة وإعلانات',
      },
      'products': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': '__eden_printing_pinned__',
          'category': categoryId,
          'is_available': true,
        },
      ],
    };
  }

  static List<Map<String, dynamic>> pinStoreFirst(
    List<Map<String, dynamic>> stores,
  ) {
    Map<String, dynamic>? pinned;
    final rest = <Map<String, dynamic>>[];
    for (final store in stores) {
      final profile = store['profile'];
      if (profile is Map && isPinnedStore(Map<String, dynamic>.from(profile))) {
        pinned ??= Map<String, dynamic>.from(store);
        continue;
      }
      rest.add(store);
    }
    pinned ??= pinnedStoreBundle();
    return [pinned, ...rest];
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
