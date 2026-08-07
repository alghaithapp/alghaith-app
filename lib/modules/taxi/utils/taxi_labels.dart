/// نصوص واجهة التكسي — مصطلح «كابتن» للسائق، ومسميات واضحة لشاشاته.
class TaxiLabels {
  TaxiLabels._();

  static const captain = 'كابتن';
  static const theCaptain = 'الكابتن';

  /// مكان استلام الزبون (بدل «نقطة الانطلاق»).
  static const driverPickupLabel = 'مكان الزبون';

  /// مكان توصيل الزبون (بدل «نقطة الوصول / الوجهة»).
  static const driverDropoffLabel = 'مكان التوصيل';

  /// زر فتح تطبيق الخرائط للتوجيه.
  static const driverOpenMapsLabel = 'افتح الخريطة للتوجيه';

  /// نص مختصر لزر التوجيه بجانب زر التقدّم.
  static const driverOpenMapsShortLabel = 'التوجيه';

  /// تحويل الرحلة لكابتن آخر.
  static const driverTransferTripLabel = 'تحويل لكابتن آخر';

  /// زر الاتصال بالزبون (يفتح اختيار داخلي/خارجي).
  static const driverCallLabel = 'اتصال بالزبون';

  /// خيار الاتصال داخل التطبيق.
  static const driverCallInternalTitle = 'اتصال داخل التطبيق';
  static const driverCallInternalSubtitle = 'مكالمة صوتية عبر الغيث';

  /// خيار الاتصال برقم الجوال.
  static const driverCallExternalTitle = 'اتصال خارجي على الجوال';
  static const driverCallExternalSubtitle = 'يفتح تطبيق الهاتف مباشرة';

  /// عنوان اختيار هدف التوجيه.
  static const driverNavSheetTitle = 'وين تريد التوجيه؟';

  /// عند تعذّر فتح الخريطة لنقص الإحداثيات.
  static const driverNavCoordsMissing = 'موقع الرحلة غير متوفر على الخريطة';

  static String captainName(String? name) {
    final value = name?.trim() ?? '';
    return value.isNotEmpty ? value : theCaptain;
  }

  /// عنوان محادثة/اتصال: «كابتن أحمد» أو «كابتن» إن لم يتوفر الاسم.
  static String captainTitle(String? name) {
    var value = (name ?? '').trim();
    if (value.isEmpty ||
        value == captain ||
        value == theCaptain ||
        value == 'سائق' ||
        value == 'السائق') {
      return captain;
    }
    value = value
        .replaceFirst(RegExp(r'^(الكابتن|كابتن|السائق|سائق)\s*'), '')
        .trim();
    if (value.isEmpty) return captain;
    return '$captain $value';
  }
}
