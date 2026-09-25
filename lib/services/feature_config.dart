import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/api_client.dart';

/// قراءة feature flags من الباكند — تُحدَّث من لوحة الأدmin بدون تحديث المتجر.
class FeatureConfig {
  FeatureConfig._();
  static final FeatureConfig _instance = FeatureConfig._();
  factory FeatureConfig() => _instance;

  static final ValueNotifier<int> revision = ValueNotifier(0);

  static const _cacheKey = 'feature_flags_cache_v2';
  static const _cacheTimeKey = 'feature_flags_cached_at_v2';
  static const _cacheTtl = Duration(minutes: 30);

  Map<String, dynamic> _flags = {};
  DateTime _lastFetched = DateTime(2000);

  // ── Product ───────────────────────────────────────────────────────
  bool get taxiCustomerEnabled => _flag('taxi_customer_enabled', true);
  bool get taxiDeliveryEnabled => _flag('taxi_delivery_enabled', true);
  bool get phoneTaxiEnabled => _flag('phone_taxi_enabled', true);
  bool get driverRegistrationEnabled => _flag('driver_registration_enabled', true);
  bool get merchantRegistrationEnabled => _flag('merchant_registration_enabled', true);
  bool get courierRegistrationEnabled => _flag('courier_registration_enabled', true);
  bool get customerRegistrationEnabled => _flag('customer_registration_enabled', true);

  // ── Chat ──────────────────────────────────────────────────────────
  bool get chatV2 => _flag('chat_v2', true);
  bool get chatTimestamps => _flag('chat_timestamps', true);
  bool get chatDateSeparators => _flag('chat_date_separators', true);

  // ── Taxi ops ──────────────────────────────────────────────────────
  bool get taxiCancelDirect => _flag('taxi_cancel_direct', true);
  bool get taxiShowBanner => _flag('taxi_show_banner', true);
  bool get expandingTaxiSearchEnabled =>
      _flag('expanding_taxi_search_enabled', false);

  // ── Calls ─────────────────────────────────────────────────────────
  bool get callCancelledNotify => _flag('call_cancelled_notify', true);

  // ── General ───────────────────────────────────────────────────────
  bool get useVpsSocket => _flag('use_vps_socket', true);
  bool get inboxFilter => _flag('inbox_filter', true);

  bool isSubCategoryEnabled(String subCategoryId) {
    switch (subCategoryId) {
      case 'taxi_request':
        return taxiCustomerEnabled;
      case 'taxi_delivery':
        return taxiDeliveryEnabled;
      case 'phone_taxi':
        return phoneTaxiEnabled;
      default:
        return true;
    }
  }

  bool _flag(String key, bool defaultValue) {
    final value = _flags[key];
    if (value is bool) return value;
    return defaultValue;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    final cachedJson = prefs.getString(_cacheKey);
    final cachedAtMs = prefs.getInt(_cacheTimeKey);
    if (cachedJson != null && cachedAtMs != null) {
      try {
        final decoded = jsonDecode(cachedJson);
        if (decoded is Map) {
          _flags = Map<String, dynamic>.from(decoded);
          _lastFetched = DateTime.fromMillisecondsSinceEpoch(cachedAtMs, isUtc: true);
          revision.value++;
        }
      } catch (_) {}
    }

    if (_flags.isEmpty ||
        DateTime.now().toUtc().difference(_lastFetched) > _cacheTtl) {
      await refresh();
    }
  }

  Future<void> refresh() async {
    try {
      final data = await ApiClient.instance.get('/app/features');
      if (data is! Map) return;
      final next = Map<String, dynamic>.from(data);
      next.remove('_meta');
      _flags = next;
      _lastFetched = DateTime.now().toUtc();
      revision.value++;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(_flags));
      await prefs.setInt(_cacheTimeKey, _lastFetched.millisecondsSinceEpoch);
    } catch (_) {}
  }
}
