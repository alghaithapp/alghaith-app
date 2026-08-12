import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/taxi_request.dart';

/// تخزين الرحلة النشطة للسائق محلياً — يستعيدها فور فتح التطبيق
/// دون انتظار استجابة الخادم (الرحلة لا تضيع عند إغلاق التطبيق).
class TaxiActiveTripStore {
  TaxiActiveTripStore._();

  static final TaxiActiveTripStore instance = TaxiActiveTripStore._();

  static const String _key = 'taxi_active_trip_v1';

  Future<void> save(TaxiRequest request) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(request.toMap()));
    } catch (_) {}
  }

  Future<TaxiRequest?> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final request = TaxiRequest.fromMap(Map<String, dynamic>.from(decoded));
      return request.id.isNotEmpty ? request : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }
}
