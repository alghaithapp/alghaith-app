import 'package:shared_preferences/shared_preferences.dart';

/// يخزّن إغلاق شريط دعوة تسجيل الدخول لليوم الحالي فقط.
class GuestLoginNudgeStore {
  GuestLoginNudgeStore._();

  static final GuestLoginNudgeStore instance = GuestLoginNudgeStore._();

  static const _dismissedOnKey = 'guest_login_nudge_dismissed_on';

  static String todayKey([DateTime? now]) {
    final n = now ?? DateTime.now();
    final y = n.year.toString().padLeft(4, '0');
    final m = n.month.toString().padLeft(2, '0');
    final d = n.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<bool> isDismissedToday() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_dismissedOnKey) == todayKey();
  }

  Future<void> dismissToday() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dismissedOnKey, todayKey());
  }
}
