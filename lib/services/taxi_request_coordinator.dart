import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../modules/notifications/services/push_notification_inbox.dart';
import '../modules/notifications/services/push_notification_service.dart';
import '../modules/taxi/models/taxi_request.dart';
import '../modules/taxi/screens/driver/driver_incoming_request_screen.dart';
import '../modules/taxi/screens/driver/driver_trip_screen.dart';
import 'taxi_request_alert_sound.dart';

/// عرض طلب تكسي بملء الشاشة للكابتن (أندرويد أولاً).
class TaxiRequestCoordinator {
  TaxiRequestCoordinator._();

  static String? _visibleRequestId;

  /// تفعيل التنبيه بملء الشاشة — أندرويد للتجربة؛ iOS لاحقاً.
  static bool get shouldAutoPresent =>
      !kIsWeb && Platform.isAndroid;

  static bool get isPresenting =>
      _visibleRequestId != null && _visibleRequestId!.isNotEmpty;

  static Future<void> stopAlertSound() => TaxiRequestAlertSound.instance.stop();

  static void presentFromMap(Map<String, dynamic> data) {
    final request = TaxiRequest.fromMap(data);
    if (request.id.isEmpty) return;
    unawaited(presentRequest(request));
  }

  static Future<void> presentRequest(TaxiRequest request) async {
    if (!shouldAutoPresent) return;
    final id = request.id.trim();
    if (id.isEmpty) return;
    if (_visibleRequestId == id) return;

    final nav = PushNotificationService.rootNavigatorKey?.currentState;
    if (nav == null || !nav.mounted) return;

    _visibleRequestId = id;
    var accepted = false;
    try {
      await TaxiRequestAlertSound.instance.start();
      accepted = await nav.push<bool>(
            PageRouteBuilder<bool>(
              opaque: true,
              fullscreenDialog: true,
              pageBuilder: (_, __, ___) =>
                  DriverIncomingRequestScreen(request: request),
              transitionsBuilder: (_, animation, __, child) {
                return FadeTransition(opacity: animation, child: child);
              },
            ),
          ) ??
          false;
    } finally {
      if (_visibleRequestId == id) {
        _visibleRequestId = null;
      }
      await TaxiRequestAlertSound.instance.stop();
      PushNotificationInbox.cancelTaxiRequestNotification(id);
    }
    // بعد إغلاق نافذة التنبيه فقط — وإلا كانت شاشة الرحلة تُغلق بـ pop الخاطئ.
    if (accepted && nav.mounted) {
      unawaited(
        nav.push(
          MaterialPageRoute(builder: (_) => const DriverTripScreen()),
        ),
      );
    }
  }

  static void dismissIfShowing(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty || _visibleRequestId != id) return;
    unawaited(stopAlertSound());
    final nav = PushNotificationService.rootNavigatorKey?.currentState;
    if (nav == null || !nav.mounted) return;
    nav.pop(false);
  }
}
