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
///   تكسي اقتصادي (يومية حتى 15 كم): حتى 1.5 كم = 2,000 د.ع، ثم +500 لكل كم.
///   ذهاب وعودة ≤ 15 كم: الذهاب + 70٪ عودة.
///   فوق 15 كم: 300 د.ع لكل كم من أول كيلومتر، والعودة = 60٪ من سعر الذهاب.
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
    final key = switch (type) {
      TaxiType.tuktuk => 'tuktuk',
      TaxiType.wazz => 'wazz',
      TaxiType.sevenSeater => 'seven_seater',
      TaxiType.starx11 => 'starx11',
      TaxiType.economic => 'economic',
    };
    return (config[key] as Map<String, dynamic>?) ?? {};
  }

  static double get includedKm => _getDouble(AppConfigService.instance.taxiPricing, 'includedKm', 2.0);
  static double get longDistanceThresholdKm =>
      _getDouble(AppConfigService.instance.taxiPricing, 'longDistanceThresholdKm', 15.0);
  static int get longDistanceExtraKm =>
      _getInt(AppConfigService.instance.taxiPricing, 'longDistanceExtraKm', 400);
  static int get fareRoundingStep => _getInt(AppConfigService.instance.taxiPricing, 'roundingStep', 250);
  static int get interGovernorateKmRate =>
      _getInt(AppConfigService.instance.taxiPricing, 'interGovernorateKmRate', 300);
  static double get flatKmRateMinKm {
    final fromNew = _getDouble(AppConfigService.instance.taxiPricing, 'flatKmRateMinKm', 0);
    if (fromNew > 0) return fromNew;
    return 15;
  }

  static double get interGovernorateMinKm => flatKmRateMinKm;
  static double get interGovernorateReturnRate =>
      _getDouble(AppConfigService.instance.taxiPricing, 'interGovernorateReturnRate', 0.6);
  /// نسبة أجرة العودة لرحلات ذهاب وعودة داخل المدينة (≤ حد 15 كم).
  static double get localRoundTripReturnRate =>
      _getDouble(AppConfigService.instance.taxiPricing, 'localRoundTripReturnRate', 0.7);
  static int get interGovernorateMinOneWayFare =>
      _getInt(AppConfigService.instance.taxiPricing, 'interGovernorateMinOneWayFare', 0);
  static int get interGovernorateMinRoundTripFare =>
      _getInt(AppConfigService.instance.taxiPricing, 'interGovernorateMinRoundTripFare', 0);

  static int get tuktukBase => _getInt(_pricingForType(TaxiType.tuktuk), 'base', 1000);
  static int get tuktukExtraKm => _getInt(_pricingForType(TaxiType.tuktuk), 'extraKm', 250);
  static int get tuktukMin => _getInt(_pricingForType(TaxiType.tuktuk), 'min', 1000);

  static int get wazzBase => _getInt(_pricingForType(TaxiType.wazz), 'base', 1500);
  static int get wazzExtraKm => _getInt(_pricingForType(TaxiType.wazz), 'extraKm', 300);
  static int get wazzMin => _getInt(_pricingForType(TaxiType.wazz), 'min', 1500);

  static int get sevenSeaterBase => _getInt(_pricingForType(TaxiType.sevenSeater), 'base', 3500);
  static int get sevenSeaterExtraKm => _getInt(_pricingForType(TaxiType.sevenSeater), 'extraKm', 500);
  static int get sevenSeaterMin => _getInt(_pricingForType(TaxiType.sevenSeater), 'min', 3500);
  static double get sevenSeaterIncludedKm =>
      _getDouble(_pricingForType(TaxiType.sevenSeater), 'includedKm', 1.5);

  static int get economicBase => _getInt(_pricingForType(TaxiType.economic), 'base', 2000);
  static int get economicExtraKm => _getInt(_pricingForType(TaxiType.economic), 'extraKm', 500);
  static int get economicMin => _getInt(_pricingForType(TaxiType.economic), 'min', 2000);
  static double get economicIncludedKm =>
      _getDouble(_pricingForType(TaxiType.economic), 'includedKm', 1.5);

  /// نسبة الزيادة على أجرة الاقتصادي لستاركس — من app_configs بدون تحديث المتجر.
  static double get starx11MarkupPercent =>
      _getDouble(AppConfigService.instance.taxiPricing, 'starx11MarkupPercent', 50);

  static int applyStarx11Markup(int economicFare) {
    final markup = starx11MarkupPercent;
    final factor = 1 + (markup.isFinite ? markup : 50) / 100;
    return roundFareToNearestStep((economicFare * factor).round());
  }

  /// الأنواع المسموحة للمسافات الطويلة (فوق عتبة التكتك/الواز).
  static bool isAllowedOnLongDistance(TaxiType type) =>
      type == TaxiType.economic || type == TaxiType.starx11;

  static int roundFareToNearestStep(int raw) {
    final safe = raw < 0 ? 0 : raw;
    final step = fareRoundingStep;
    if (safe <= 0) return step;
    return ((safe / step).round()) * step;
  }

  static bool isInterGovernorateTrip({
    required double oneWayDistanceKm,
    String pickupAddress = '',
    String dropoffAddress = '',
    double? pickupLat,
    double? pickupLng,
    double? dropoffLat,
    double? dropoffLng,
  }) {
    return oneWayDistanceKm.isFinite && oneWayDistanceKm > flatKmRateMinKm;
  }

  static int applyInterGovernorateRoundTrip(int oneWayFare) {
    final total = (oneWayFare * (1 + interGovernorateReturnRate)).round();
    return roundFareToNearestStep(total);
  }

  static int applyLocalRoundTrip(int oneWayFare) {
    final total = (oneWayFare * (1 + localRoundTripReturnRate)).round();
    return roundFareToNearestStep(total);
  }

  static FareResult calculateFare(
    double distanceKm, {
    TaxiType? taxiType,
    bool isRoundTrip = false,
    bool interGovernorate = false,
  }) {
    final type = taxiType ?? TaxiType.economic;
    if (interGovernorate && isRoundTrip) {
      final oneWay = fareForType(distanceKm, type, interGovernorate: true);
      final oneWayEconomic = fareForType(
        distanceKm,
        TaxiType.economic,
        interGovernorate: true,
      );
      final fare = applyInterGovernorateRoundTrip(oneWay);
      return FareResult(
        fareEconomic: applyInterGovernorateRoundTrip(oneWayEconomic),
        fareSuper: fare,
        fare: fare,
      );
    }
    if (isRoundTrip) {
      final oneWay = fareForType(distanceKm, type, interGovernorate: interGovernorate);
      final oneWayEconomic = fareForType(
        distanceKm,
        TaxiType.economic,
        interGovernorate: interGovernorate,
      );
      final fare = applyLocalRoundTrip(oneWay);
      return FareResult(
        fareEconomic: applyLocalRoundTrip(oneWayEconomic),
        fareSuper: fare,
        fare: fare,
      );
    }
    final fare = fareForType(distanceKm, type, interGovernorate: interGovernorate);
    final economicFare = fareForType(
      distanceKm,
      TaxiType.economic,
      interGovernorate: interGovernorate,
    );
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

  static int fareForTypeWithRoundTrip(
    double distanceKm,
    TaxiType type,
    bool isRoundTrip, {
    bool interGovernorate = false,
  }) {
    if (interGovernorate &&
        isRoundTrip &&
        (type == TaxiType.economic || type == TaxiType.starx11)) {
      final oneWay = fareForType(distanceKm, type, interGovernorate: true);
      return applyInterGovernorateRoundTrip(oneWay);
    }
    if (isRoundTrip) {
      final oneWay = fareForType(distanceKm, type, interGovernorate: interGovernorate);
      return applyLocalRoundTrip(oneWay);
    }
    return fareForType(distanceKm, type, interGovernorate: interGovernorate);
  }

  static int fareForType(
    double distanceKm,
    TaxiType type, {
    bool interGovernorate = false,
  }) {
    final safeDistance = distanceKm.isFinite && distanceKm > 0 ? distanceKm : 0.0;

    if (type == TaxiType.starx11) {
      final economic = fareForType(
        distanceKm,
        TaxiType.economic,
        interGovernorate: interGovernorate,
      );
      return applyStarx11Markup(economic);
    }

    if (interGovernorate && type == TaxiType.economic) {
      final raw = (safeDistance * interGovernorateKmRate).round();
      return roundFareToNearestStep(raw);
    }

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
      case TaxiType.sevenSeater:
        extraKmPrice = sevenSeaterExtraKm;
        typeIncludedKm = sevenSeaterIncludedKm;
        raw = _rawTieredFare(
          safeDistance,
          sevenSeaterBase,
          extraKmPrice,
          typeIncludedKm,
        );
        minFare = sevenSeaterMin;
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
      case TaxiType.starx11:
        // يُعالَج أعلاه عبر markup على الاقتصادي.
        return 0;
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
