import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// يطلب إعفاء تحسين البطارية على أندرويد مرة واحدة لكل تثبيت — حتى تبقى
/// خدمة تتبع الموقع الأمامية حية بعد الخروج (مثل أوبر/بلي).
class BatteryOptimizationService {
  BatteryOptimizationService._();

  static final BatteryOptimizationService instance = BatteryOptimizationService._();

  static const MethodChannel _channel = MethodChannel('com.alghaith.battery_optimization');
  static const String _requestedKey = 'battery_exemption_requested_v1';

  Future<void> requestExemptionOnce() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_requestedKey) == true) return;
      final exempt = await _channel.invokeMethod<bool>('isExempt');
      if (exempt == true) {
        await prefs.setBool(_requestedKey, true);
        return;
      }
      await _channel.invokeMethod('requestExemption');
      await prefs.setBool(_requestedKey, true);
    } catch (_) {
      // best-effort
    }
  }
}
