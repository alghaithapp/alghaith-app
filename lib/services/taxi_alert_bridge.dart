import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'taxi_request_coordinator.dart';

/// جسر أندرويد: استقبال تنبيه طلب تكسي من MainActivity / FCM.
class TaxiAlertBridge {
  TaxiAlertBridge._();

  static const _channel = MethodChannel('com.alghaith.taxi_alert');
  static bool _wired = false;

  static Future<void> ensureInitialized() async {
    if (!Platform.isAndroid || _wired) return;
    _wired = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'onTaxiIncomingAlert') return null;
      final raw = call.arguments?.toString() ?? '';
      if (raw.isEmpty) return null;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final data = Map<String, dynamic>.from(decoded);
          TaxiRequestCoordinator.presentFromMap(data);
        }
      } catch (error) {
        debugPrint('TaxiAlertBridge: decode failed — $error');
      }
      return null;
    });

    try {
      final pending = await _channel.invokeMethod<String>('consumePendingTaxiAlert');
      if (pending == null || pending.isEmpty) return;
      final decoded = jsonDecode(pending);
      if (decoded is Map) {
        TaxiRequestCoordinator.presentFromMap(Map<String, dynamic>.from(decoded));
      }
    } catch (error) {
      debugPrint('TaxiAlertBridge: pending consume failed — $error');
    }
  }
}
