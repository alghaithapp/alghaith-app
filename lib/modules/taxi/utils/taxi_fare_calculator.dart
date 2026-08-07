import '../../../services/app_config_service.dart';
import '../models/taxi_request.dart';

/// نتيجة حساب الأجرة
class FareResult {
  final int fareEconomic;
  final int fareSuper;
  final int fare;

  const FareResult({
    required this.fareEconomic,
    required this.fareSuper,
    required this.fare,
  });
}

/// حاسبة أجرة التنقل
///
/// الأسعار تُقرأ من AppConfigService (قابلة للتعديل بدون تحديث).
/// القيم الافتراضية:
///   تكتك: حتى 2 كم = 1,000 د.ع، ثم +250 لكل كم إضافي
///   واز: حتى 2 كم = 1,500 د.ع، ثم +300 لكل كم إضافي
///   تكسي اقتصادي: حتى 1.5 كم = 2,000 د.ع، ثم +500 لكل كم حتى 15 كم،
///   وبعد 15 كم تصبح الزيادة +400 لكل كم. لا يوجد سقف أعلى للأجرة.
class TaxiFareCalculator {
  static const double economicOnlyThresholdKm = 10.0;

  static bool isEconomicOnlyDistance(double distanceKm) =>
      distanceKm.isFinite && distanceKm > economicOnlyThresholdKm;

  static int _getInt(Map<String, dynamic> pricing, String key, int fallback) {
    final v = pricing[key];
    if (v is int) return v;
    if (v is double) return v.round();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  static double _getDouble(Map<String, dynamic> pricing, String key, double fallback) {
    final v = pricing[key];
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  static Map<String, dynamic> _pricingForType(TaxiType type) {
    final config = AppConfigService.instance.taxiPricing;
    final key = type == TaxiType.tuktuk ? 'tuktuk' : type == TaxiType.wazz ? 'wazz' : 'economic';
    return (config[key] as Map<String, dynamic>?) ?? {};
  }

  static double get includedKm => _getDouble(AppConfigService.instance.taxiPricing, 'includedKm', 2.0);
  static double get longDistanceThresholdKm =>
      _getDouble(AppConfigService.instance.taxiPricing, 'longDistanceThresholdKm', 15.0);
  static int get longDistanceExtraKm =>
      _getInt(AppConfigService.instance.taxiPricing, 'longDistanceExtraKm', 400);
  static int get fareRoundingStep => _getInt(AppConfigService.instance.taxiPricing, 'roundingStep', 250);

  static int get tuktukBase => _getInt(_pricingForType(TaxiType.tuktuk), 'base', 1000);
  static int get tuktukExtraKm => _getInt(_pricingForType(TaxiType.tuktuk), 'extraKm', 250);
  static int get tuktukMin => _getInt(_pricingForType(TaxiType.tuktuk), 'min', 1000);

  static int get wazzBase => _getInt(_pricingForType(TaxiType.wazz), 'base', 1500);
  static int get wazzExtraKm => _getInt(_pricingForType(TaxiType.wazz), 'extraKm', 300);
  static int get wazzMin => _getInt(_pricingForType(TaxiType.wazz), 'min', 1500);

  static int get economicBase => _getInt(_pricingForType(TaxiType.economic), 'base', 2000);
  static int get economicExtraKm => _getInt(_pricingForType(TaxiType.economic), 'extraKm', 500);
  static int get economicMin => _getInt(_pricingForType(TaxiType.economic), 'min', 2000);
  static double get economicIncludedKm =>
      _getDouble(_pricingForType(TaxiType.economic), 'includedKm', 1.5);

  static int roundFareToNearestStep(int raw) {
    final safe = raw < 0 ? 0 : raw;
    final step = fareRoundingStep;
    if (safe <= 0) return step;
    return ((safe / step).round()) * step;
  }

  static FareResult calculateFare(double distanceKm, {TaxiType? taxiType, bool isRoundTrip = false}) {
    final type = taxiType ?? TaxiType.economic;
    final effectiveDistance = isRoundTrip ? distanceKm * 2 : distanceKm;
    final fare = fareForType(effectiveDistance, type);
    final economicFare = fareForType(effectiveDistance, TaxiType.economic);
    return FareResult(fareEconomic: economicFare, fareSuper: fare, fare: fare);
  }

  /// أجرة تكسي توصيل البازار = أجرة تكسي اقتصادي عادية (الذهاب فقط؛ العودة مجانية).
  static int bazaarDeliveryFare(double distanceKm) {
    return calculateFare(distanceKm, taxiType: TaxiType.economic).fare;
  }

  @Deprecated('Use bazaarDeliveryFare — no discount anymore')
  static int bazaarDeliveryDiscountedFare(double distanceKm) =>
      bazaarDeliveryFare(distanceKm);

  /// نفس أجرة الذهاب العادية.
  static int bazaarDeliveryFullFare(double distanceKm) =>
      bazaarDeliveryFare(distanceKm);

  static int fareForTypeWithRoundTrip(double distanceKm, TaxiType type, bool isRoundTrip) {
    final effectiveDistance = isRoundTrip ? distanceKm * 2 : distanceKm;
    return fareForType(effectiveDistance, type);
  }

  static int fareForType(double distanceKm, TaxiType type) {
    final safeDistance = distanceKm.isFinite && distanceKm > 0 ? distanceKm : 0.0;

    late final int raw;
    late final int minFare;
    late final int extraKmPrice;
    late final double typeIncludedKm;

    switch (type) {
      case TaxiType.tuktuk:
        extraKmPrice = tuktukExtraKm;
        typeIncludedKm = includedKm;
        raw = _rawTieredFare(
          safeDistance,
          tuktukBase,
          extraKmPrice,
          typeIncludedKm,
        );
        minFare = tuktukMin;
      case TaxiType.wazz:
        extraKmPrice = wazzExtraKm;
        typeIncludedKm = includedKm;
        raw = _rawTieredFare(
          safeDistance,
          wazzBase,
          extraKmPrice,
          typeIncludedKm,
        );
        minFare = wazzMin;
      case TaxiType.economic:
        extraKmPrice = economicExtraKm;
        typeIncludedKm = economicIncludedKm;
        raw = _rawTieredFare(
          safeDistance,
          economicBase,
          extraKmPrice,
          typeIncludedKm,
        );
        minFare = economicMin;
    }

    final bounded = raw < minFare ? minFare : raw;
    return roundFareToNearestStep(bounded);
  }

  static int _rawTieredFare(
    double distanceKm,
    int base,
    int regularExtraKm,
    double included,
  ) {
    if (distanceKm <= included) return base;

    final threshold = longDistanceThresholdKm < included
        ? included
        : longDistanceThresholdKm;
    final regularDistance =
        (distanceKm < threshold ? distanceKm : threshold) - included;
    final longDistance =
        distanceKm > threshold ? distanceKm - threshold : 0.0;

    return base +
        (regularDistance * regularExtraKm).round() +
        (longDistance * longDistanceExtraKm).round();
  }
}
