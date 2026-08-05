import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/phone_utils.dart';

/// يحفظ اختيار السائق: يبقى «متصل» حتى يُطفئه يدوياً (لا يُلغى عند إغلاق التطبيق).
abstract final class DriverPresenceStore {
  static String _key(String phone) =>
      'driver_wants_online_${PhoneUtils.normalize(phone)}';

  static Future<bool> getWantsOnline(String phone) async {
    final normalized = PhoneUtils.normalize(phone);
    if (normalized.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    // دعم المفتاح القديم غير الموحّد بعد التحديث.
    final modern = prefs.getBool(_key(phone));
    if (modern != null) return modern;
    final legacy = prefs.getBool('driver_wants_online_${phone.trim()}');
    if (legacy != null) {
      await prefs.setBool(_key(phone), legacy);
      return legacy;
    }
    return false;
  }

  static Future<void> setWantsOnline(String phone, bool wants) async {
    final normalized = PhoneUtils.normalize(phone);
    if (normalized.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(phone), wants);
  }
}
