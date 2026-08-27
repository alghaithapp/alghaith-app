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

/// عرض طلب تكسي بملء الشاشة للكابتن.
class TaxiRequestCoordinator {
  TaxiRequestCoordinator._();

  static String? _visibleRequestId;
  static TaxiRequest? _pendingPresent;

  /// تنبيه تلقائي بملء الشاشة على أندرويد؛ على iOS يُعرض عند الفتح من الإشعار عبر [force].
  static bool get shouldAutoPresent => !kIsWeb && Platform.isAndroid;

  static bool get isPresenting =>
      _visibleRequestId != null && _visibleRequestId!.isNotEmpty;

  static Future<void> stopAlertSound() => TaxiRequestAlertSound.instance.stop();

  static void presentFromMap(
    Map<String, dynamic> data, {
    bool force = false,
  }) {
    final request = TaxiRequest.fromMap(data);
    if (request.id.isEmpty) return;
    unawaited(presentRequest(request, force: force));
  }

  static Future<void> presentRequest(
    TaxiRequest request, {
    bool force = false,
    int attempt = 0,
  }) async {
    if (!force && !shouldAutoPresent) return;
    final id = request.id.trim();
    if (id.isEmpty) return;
    if (_visibleRequestId == id) return;

    final nav = PushNotificationService.rootNavigatorKey?.currentState;
    if (nav == null || !nav.mounted) {
      _pendingPresent = request;
      if (attempt >= 30) return;
      await Future<void>.delayed(const Duration(milliseconds: 120));
      // إن وصل طلب أحدث، نعرضه بدل القديم
      final pending = _pendingPresent;
      if (pending == null) return;
      return presentRequest(pending, force: true, attempt: attempt + 1);
    }

    _pendingPresent = null;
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

  /// يُستدعى من DriverShell بعد جاهزية الواجهة لعرض أي طلب معلّق من الإشعار.
  static void flushPendingPresent({bool force = true}) {
    final pending = _pendingPresent;
    if (pending == null) return;
    unawaited(presentRequest(pending, force: force));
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
