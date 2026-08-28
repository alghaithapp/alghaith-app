import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// تخزين محلي لإعدادات التطبيق الديناميكية (أماكن التكسي، التقسيم الإداري…).
class RemoteConfigCache {
  RemoteConfigCache._();

  static const String _neighborhoodsKey = 'remote_config_neighborhoods_v1';
  static const String _adminAreasKey = 'remote_config_iraq_admin_areas_v1';

  static Future<Map<String, dynamic>?> readNeighborhoods() async {
    return _read(_neighborhoodsKey);
  }

  static Future<void> writeNeighborhoods(Map<String, dynamic> payload) async {
    await _write(_neighborhoodsKey, payload);
  }

  static Future<Map<String, dynamic>?> readIraqAdminAreas() async {
    return _read(_adminAreasKey);
  }

  static Future<void> writeIraqAdminAreas(Map<String, dynamic> payload) async {
    await _write(_adminAreasKey, payload);
  }

  static Future<Map<String, dynamic>?> _read(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _write(String key, Map<String, dynamic> payload) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(payload));
    } catch (_) {
      // اختياري
    }
  }
}
