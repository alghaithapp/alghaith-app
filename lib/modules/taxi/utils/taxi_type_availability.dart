import '../models/taxi_request.dart';

/// توفر أنواع التكسي للزبون (بدون انتظار تحديث إعدادات السيرفر).
class TaxiTypeAvailability {
  TaxiTypeAvailability._();

  /// ستاركس 11 راكب — معروض «قريباً» ولا يُرسل طلب به حتى التفعيل.
  static const bool starx11ComingSoon = true;

  static bool isCustomerSelectable(TaxiType type) {
    if (starx11ComingSoon && type == TaxiType.starx11) return false;
    return type != TaxiType.tuktuk && type != TaxiType.wazz;
  }
}
