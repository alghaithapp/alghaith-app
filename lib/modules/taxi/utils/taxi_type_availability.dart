import '../models/taxi_request.dart';

/// توفر أنواع التكسي للزبون (بدون انتظار تحديث إعدادات السيرفر).
class TaxiTypeAvailability {
  TaxiTypeAvailability._();

  /// ستاركس 11 راكب — مفعّلة للزبائن.
  static const bool starx11ComingSoon = false;

  static bool isCustomerSelectable(TaxiType type) {
    if (starx11ComingSoon && type == TaxiType.starx11) return false;
    return type != TaxiType.tuktuk && type != TaxiType.wazz;
  }

  /// سيارة 7 مقاعد متاحة للاختيار من الزبون والسائق والأدمن.
  static const bool sevenSeaterAvailable = true;
}
