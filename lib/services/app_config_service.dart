import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_config.dart';
import '../core/data/app_catalogs.dart';
import '../core/network/api_client.dart';

/// خدمة الإعدادات الديناميكية — تُقرأ من Backend وتُخزّن مؤقتاً.
class AppConfigService {
  AppConfigService._();
  static final AppConfigService instance = AppConfigService._();

  static const _phoneTaxiCacheKey = 'phone_taxi_config_cache_v1';

  Map<String, dynamic> _configs = {};
  bool _loaded = false;

  Future<void> init() async {
    try {
      _configs = {};
      // كاش محلي لأرقام الاتصال — يظهر حتى بدون إنترنت بعد أول تحميل ناجح.
      await _hydratePhoneTaxiFromCache();
      // أساسيات الإقلاع فقط — باقي الإعدادات في الخلفية لتقليل عاصفة الطلبات.
      await _mergeFetches(const [
        _ConfigFetch('home-categories', 'homeCategories'),
        _ConfigFetch('app-theme', 'appTheme'),
        _ConfigFetch('taxi-config', 'taxiConfig'),
        _ConfigFetch('phone-taxi', 'phoneTaxi'),
      ]);
      await _finalizePhoneTaxiCache();
      _loaded = true;
      unawaited(_loadDeferredConfigs());
    } catch (_) {
      await _hydratePhoneTaxiFromCache();
      _loaded = true;
      unawaited(_loadDeferredConfigs());
    }
  }

  Future<void> _loadDeferredConfigs() async {
    try {
      await _mergeFetches(const [
        _ConfigFetch('taxi-pricing', 'taxiPricing'),
        _ConfigFetch('taxi-delivery', 'taxiDelivery'),
        _ConfigFetch('map-defaults', 'mapDefaults'),
        _ConfigFetch('sub-categories', 'subCategories'),
        _ConfigFetch('neighborhoods', 'neighborhoods'),
        _ConfigFetch('iraq-admin-areas', 'iraqAdminAreas'),
        _ConfigFetch('notification-texts', 'notificationTexts'),
        _ConfigFetch('cart-config', 'cartConfig'),
        _ConfigFetch('category-config', 'categoryConfig'),
        _ConfigFetch('delivery-config', 'deliveryConfig'),
        _ConfigFetch('error-messages', 'errorMessages'),
        _ConfigFetch(
          'professional-categories',
          'professionalCategories',
          public: true,
        ),
      ]);
      await _finalizePhoneTaxiCache();
      AppCatalogs.applyRemoteConfigs(
        neighborhoods: _configs['neighborhoods'] as Map<String, dynamic>?,
        iraqAdminAreas: _configs['iraqAdminAreas'] as Map<String, dynamic>?,
      );
    } catch (_) {
      // الإعدادات المؤجلة اختيارية — التطبيق يعمل بالقيم الافتراضية/الكاش.
    }
  }

  Future<void> _mergeFetches(List<_ConfigFetch> fetches) async {
    final results = await Future.wait(
      fetches.map((f) => f.public ? _fetchPublic(f.path) : _fetch(f.path)),
    );
    for (var i = 0; i < results.length; i++) {
      if (results[i] != null) _configs[fetches[i].key] = results[i];
    }
  }

  Future<void> _finalizePhoneTaxiCache() async {
    if (_configs['phoneTaxi'] is Map) {
      await _persistPhoneTaxiCache(
        Map<String, dynamic>.from(_configs['phoneTaxi'] as Map),
      );
    } else {
      await _hydratePhoneTaxiFromCache();
    }
  }

  Future<Map<String, dynamic>?> _fetch(String path) async {
    try {
      final result = await ApiClient.instance.get('/app/config/$path');
      if (result is Map) return Map<String, dynamic>.from(result);
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _fetchPublic(String path) async {
    try {
      final result = await ApiClient.instance.get('/app/$path');
      if (result is Map) return Map<String, dynamic>.from(result);
      return null;
    } catch (_) {
      return null;
    }
  }

  bool get isLoaded => _loaded;

  static int _i(Map<String, dynamic>? m, String key, int fallback) {
    final v = m?[key];
    if (v is int) return v;
    if (v is double) return v.round();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  static double _d(Map<String, dynamic>? m, String key, double fallback) {
    final v = m?[key];
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  static String _s(Map<String, dynamic>? m, String key, String fallback) {
    final v = m?[key];
    if (v is String && v.isNotEmpty) return v;
    return fallback;
  }

  // ═══════════════ Taxi Pricing ═══════════════
  Map<String, dynamic> get taxiPricing => _configs['taxiPricing'] as Map<String, dynamic>? ?? {};
  double get includedKm => _d(taxiPricing, 'includedKm', 2.0);
  double get longDistanceThresholdKm =>
      _d(taxiPricing, 'longDistanceThresholdKm', 15.0);
  int get longDistanceExtraKm => _i(taxiPricing, 'longDistanceExtraKm', 400);
  int get fareRoundingStep => _i(taxiPricing, 'roundingStep', 250);
  int get interGovernorateKmRate => _i(taxiPricing, 'interGovernorateKmRate', 300);
  double get flatKmRateMinKm {
    final fromNew = _d(taxiPricing, 'flatKmRateMinKm', 0);
    if (fromNew > 0) return fromNew;
    return 15;
  }

  double get interGovernorateMinKm => flatKmRateMinKm;
  double get interGovernorateReturnRate =>
      _d(taxiPricing, 'interGovernorateReturnRate', 0.6);
  double get localRoundTripReturnRate =>
      _d(taxiPricing, 'localRoundTripReturnRate', 0.7);
  int get interGovernorateMinOneWayFare =>
      _i(taxiPricing, 'interGovernorateMinOneWayFare', 0);
  int get interGovernorateMinRoundTripFare =>
      _i(taxiPricing, 'interGovernorateMinRoundTripFare', 0);
  int get longTripWaitHourlyFee =>
      _i(taxiPricing, 'longTripWaitHourlyFee', 4000);
  double get longTripWaitMinKm => _d(taxiPricing, 'longTripWaitMinKm', 20);
  int get longTripWaitFreeHours => _i(taxiPricing, 'longTripWaitFreeHours', 4);
  Map<String, dynamic> pricingForType(String type) => taxiPricing[type] as Map<String, dynamic>? ?? {};

  // ═══════════════ Taxi Config ═══════════════
  Map<String, dynamic> get taxiConfig => _configs['taxiConfig'] as Map<String, dynamic>? ?? {};
  int get searchTimeoutSeconds => _i(taxiConfig, 'searchTimeoutSeconds', 300);
  int get maxStops => _i(taxiConfig, 'maxStops', 3);
  int get pollingIntervalSeconds => _i(taxiConfig, 'pollingIntervalSeconds', 8);
  int get pendingPollIntervalSeconds =>
      _i(taxiConfig, 'pendingPollIntervalSeconds', 3);
  int get activeTripPollIntervalSeconds =>
      _i(taxiConfig, 'activeTripPollIntervalSeconds', 5);
  int get driverIncomingPollIntervalSeconds =>
      _i(taxiConfig, 'driverIncomingPollIntervalSeconds', 15);

  // ═══════════════ Taxi Delivery (Bazaar) ═══════════════
  Map<String, dynamic> get taxiDeliveryConfig =>
      _configs['taxiDelivery'] as Map<String, dynamic>? ?? {};

  bool get taxiDeliveryEnabled => taxiDeliveryConfig['enabled'] != false;

  String get taxiDeliveryDestinationName => _s(
        taxiDeliveryConfig,
        'destinationNameAr',
        'بازار ومطاعم الغيث',
      );

  double get taxiDeliveryDestinationLat =>
      _d(taxiDeliveryConfig, 'destinationLat', 32.9488919);

  double get taxiDeliveryDestinationLng =>
      _d(taxiDeliveryConfig, 'destinationLng', 44.7766857);

  Future<void> refreshTaxiDelivery() async {
    final data = await _fetch('taxi-delivery');
    if (data != null) {
      _configs['taxiDelivery'] = data;
    }
  }

  // ═══════════════ Phone Taxi (تكسي تلفوني) ═══════════════
  Map<String, dynamic> get phoneTaxiConfig =>
      _configs['phoneTaxi'] as Map<String, dynamic>? ?? {};

  bool get phoneTaxiServiceEnabled => phoneTaxiConfig['enabled'] != false;

  String get phoneTaxiTitleAr =>
      _s(phoneTaxiConfig, 'titleAr', 'طلب سيارة هاتفياً');

  String get phoneTaxiSubtitleAr => _s(
        phoneTaxiConfig,
        'subtitleAr',
        'اتصل بأحد الأرقام لطلب سيارة عبر الهاتف',
      );

  List<Map<String, dynamic>> get phoneTaxiNumbers {
    final raw = phoneTaxiConfig['numbers'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  Future<void> refreshPhoneTaxi() async {
    if (phoneTaxiNumbers.isEmpty) {
      await _hydratePhoneTaxiFromCache();
    }
    final data = await _fetch('phone-taxi');
    if (data != null) {
      _configs['phoneTaxi'] = data;
      await _persistPhoneTaxiCache(data);
    }
  }

  Future<void> _persistPhoneTaxiCache(Map<String, dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_phoneTaxiCacheKey, jsonEncode(data));
    } catch (_) {}
  }

  Future<void> _hydratePhoneTaxiFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_phoneTaxiCacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _configs['phoneTaxi'] = Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
  }

  // ═══════════════ Map Defaults ═══════════════
  Map<String, dynamic> get mapDefaults => _configs['mapDefaults'] as Map<String, dynamic>? ?? {};
  double get defaultCenterLat => _d(mapDefaults, 'centerLat', 32.9256);
  double get defaultCenterLng => _d(mapDefaults, 'centerLng', 44.7766);

  // ═══════════════ Home Categories ═══════════════
  Map<String, dynamic> get homeCategories => _configs['homeCategories'] as Map<String, dynamic>? ?? {};
  List<String> get homeCategoryOrder => (homeCategories['order'] as List?)?.cast<String>() ?? [];
  Map<String, dynamic> get homeCategoryMap => (homeCategories['categories'] as Map<String, dynamic>?) ?? {};

  // ═══════════════ Sub Categories ═══════════════
  Map<String, dynamic> get subCategories => _configs['subCategories'] as Map<String, dynamic>? ?? {};

  // ═══════════════ Neighborhoods ═══════════════
  Map<String, dynamic> get neighborhoods => _configs['neighborhoods'] as Map<String, dynamic>? ?? {};
  Map<String, dynamic> get iraqAdminAreas => _configs['iraqAdminAreas'] as Map<String, dynamic>? ?? {};

  // ═══════════════ Notification Texts ═══════════════
  Map<String, dynamic> get notificationTexts => _configs['notificationTexts'] as Map<String, dynamic>? ?? {};

  // ═══════════════ App Theme ═══════════════
  Map<String, dynamic> get appTheme => _configs['appTheme'] as Map<String, dynamic>? ?? {};

  // ═══════════════ Cart Config ═══════════════
  int get cartMinAmount => _i(_configs['cartConfig'], 'minAmount', 1000);
  int get cartMaxAmount => _i(_configs['cartConfig'], 'maxAmount', 500000);
  List<String> get cartEnabledCategoryIds => (_configs['cartConfig']?['enabledCategoryIds'] as List?)?.cast<String>() ?? ['restaurant', 'product', 'bazar_ghaith'];

  // ═══════════════ Category Config ═══════════════
  List<String> get professionalExcludedCategoryIds => (_configs['categoryConfig']?['professionalExcludedIds'] as List?)?.cast<String>() ?? [];

  List<Map<String, dynamic>> get professionalCategoryItems {
    final raw = _configs['professionalCategories']?['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((entry) => Map<String, dynamic>.from(entry))
        .where((entry) => entry['enabled'] != false)
        .toList();
  }

  // ═══════════════ Delivery Config ═══════════════
  Map<String, dynamic> get deliveryConfig =>
      _configs['deliveryConfig'] as Map<String, dynamic>? ?? {};

  double get defaultDeliveryFee => _d(deliveryConfig, 'defaultFee', 3000);
  int get processingTimeoutMinutes =>
      _i(deliveryConfig, 'processingTimeoutMinutes', 30);

  int get deliveryFeeFirstIqd =>
      _i(deliveryConfig, 'firstFee', AppConfig.deliveryFeeFirstKmIqd);
  double get deliveryFeeIncludedKm =>
      _d(deliveryConfig, 'includedKm', AppConfig.deliveryFeeIncludedKm);
  int get deliveryFeeExtraKmIqd =>
      _i(deliveryConfig, 'extraKm', AppConfig.deliveryFeeExtraKmPriceIqd);
  int get deliveryFeeRoundingStepIqd =>
      _i(deliveryConfig, 'roundingStep', AppConfig.deliveryFeeRoundingStepIqd);
  int get deliveryFeeMinIqd =>
      _i(deliveryConfig, 'minFee', AppConfig.deliveryFeeMinIqd);
  int get deliveryFeeMinPerKmIqd =>
      _i(deliveryConfig, 'minPerKm', AppConfig.deliveryFeeMinPerKmIqd);
  int get deliveryFeeMaxPerKmIqd =>
      _i(deliveryConfig, 'maxPerKm', AppConfig.deliveryFeeMaxPerKmIqd);
  int get deliveryFeeDefaultRatePerKmIqd => _i(
        deliveryConfig,
        'defaultRatePerKm',
        AppConfig.deliveryFeeDefaultRatePerKmIqd,
      );
  int get fastDeliverySurchargeIqd =>
      _i(deliveryConfig, 'fastDeliverySurcharge', 2000);

  int resolveMerchantRatePerKm(int? merchantRatePerKm) {
    final minRate = deliveryFeeMinPerKmIqd;
    final maxRate = deliveryFeeMaxPerKmIqd;
    final fallback = deliveryFeeDefaultRatePerKmIqd;
    final raw = (merchantRatePerKm != null && merchantRatePerKm > 0)
        ? merchantRatePerKm
        : fallback;
    if (maxRate >= minRate) return raw.clamp(minRate, maxRate);
    return raw;
  }

  /// أجرة مندوب التوصيل للمتاجر/المطاعم (غير بازار الغيث).
  int calculateCourierDeliveryFee(
    double distanceKm, {
    int? ratePerKm,
  }) {
    return AppConfig.calculateMerchantRateDeliveryFee(
      distanceKm,
      ratePerKm: resolveMerchantRatePerKm(ratePerKm),
      minFee: deliveryFeeMinIqd,
      minPerKm: deliveryFeeMinPerKmIqd,
      maxPerKm: deliveryFeeMaxPerKmIqd,
    );
  }

  // ═══════════════ Error Messages ═══════════════
  String get networkErrorMessage => _s(_configs['errorMessages'], 'network', 'خطأ في الاتصال. تحقق من الإنترنت وحاول مجدداً.');
  String get serverErrorMessage => _s(_configs['errorMessages'], 'server', 'الخدمة غير متاحة حالياً. حاول لاحقاً.');
  String get genericErrorMessage => _s(_configs['errorMessages'], 'generic', 'تعذر إكمال الطلب حالياً. حاول مرة أخرى.');

  // ── Force refresh ──
  Future<void> refreshNeighborhoods() async {
    final results = await Future.wait([
      _fetch('neighborhoods'),
      _fetch('iraq-admin-areas'),
    ]);
    if (results[0] != null) _configs['neighborhoods'] = results[0];
    if (results[1] != null) _configs['iraqAdminAreas'] = results[1];
    AppCatalogs.applyRemoteConfigs(
      neighborhoods: results[0],
      iraqAdminAreas: results[1],
    );
  }

  Future<void> refresh() async {
    _loaded = false;
    _configs.clear();
    await init();
  }
}

class _ConfigFetch {
  final String path;
  final String key;
  final bool public;

  const _ConfigFetch(this.path, this.key, {this.public = false});
}
