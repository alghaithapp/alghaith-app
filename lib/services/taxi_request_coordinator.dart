import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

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
  static bool _retryScheduled = false;

  /// تنبيه تلقائي بملء الشاشة للكابتن على أندرويد وiOS (طلبات معلّقة عند الفتح).
  static bool get shouldAutoPresent => !kIsWeb;

  static bool get isPresenting =>
      _visibleRequestId != null && _visibleRequestId!.isNotEmpty;

  static bool get hasPendingPresent =>
      _pendingPresent != null && (_pendingPresent!.id.trim().isNotEmpty);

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
    if (PushNotificationInbox.isDriverDeclined(id)) return;

    final nav = PushNotificationService.rootNavigatorKey?.currentState;
    if (nav == null || !nav.mounted) {
      _pendingPresent = request;
      _scheduleRetry(force: true, attempt: attempt);
      return;
    }

    _pendingPresent = null;
    _retryScheduled = false;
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

  /// إعادة محاولة سريعة عند جاهزية الإطار التالي بدل انتظار 120ms ثابتاً.
  static void _scheduleRetry({required bool force, required int attempt}) {
    if (attempt >= 60) {
      // يبقى الطلب معلّقاً لـ [flushPendingPresent] من DriverShell.
      _retryScheduled = false;
      return;
    }
    if (_retryScheduled) return;
    _retryScheduled = true;
    void run() {
      _retryScheduled = false;
      final pending = _pendingPresent;
      if (pending == null) return;
      unawaited(presentRequest(pending, force: force, attempt: attempt + 1));
    }

    // إطار UI التالي أولاً (أسرع من delay ثابت عند الإقلاع).
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      if (_pendingPresent == null) {
        _retryScheduled = false;
        return;
      }
      final nav = PushNotificationService.rootNavigatorKey?.currentState;
      if (nav != null && nav.mounted) {
        run();
        return;
      }
      // إن لم يجهز بعد: إعادة قصيرة جداً.
      Future<void>.delayed(const Duration(milliseconds: 40), run);
    });
    SchedulerBinding.instance.scheduleFrame();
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
