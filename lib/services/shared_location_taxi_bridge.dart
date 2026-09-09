import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../modules/auth/providers/auth_provider_context.dart';
import '../modules/notifications/services/push_notification_service.dart';
import '../modules/taxi/models/taxi_favorite_place.dart';
import '../modules/taxi/models/taxi_saved_place_use.dart';
import '../modules/taxi/providers/taxi_provider.dart';
import '../modules/taxi/screens/customer/taxi_customer_shell.dart';
import '../services/feature_config.dart';
import '../utils/guest_gate.dart';
import '../utils/shared_location_uri_parser.dart';

/// يستقبل موقع مشترك (واتساب/خرائط) ويفتح طلب تكسي كنقطة وصول.
class SharedLocationTaxiBridge {
  SharedLocationTaxiBridge._();

  static const _channel = MethodChannel('com.alghaith.shared_location');
  static bool _wired = false;
  static bool _opening = false;
  static String? _pendingUri;

  static Future<void> ensureInitialized() async {
    if (_wired) return;
    _wired = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method != 'onSharedLocation') return null;
      final uri = call.arguments?.toString() ?? '';
      if (uri.trim().isEmpty) return null;
      unawaited(handleIncomingUri(uri));
      return null;
    });

    try {
      final pending =
          await _channel.invokeMethod<String>('consumePendingSharedLocation');
      if (pending != null && pending.trim().isNotEmpty) {
        unawaited(handleIncomingUri(pending));
      }
    } catch (error) {
      debugPrint('SharedLocationTaxiBridge: pending consume failed — $error');
    }
  }

  /// يُستدعى من أندرويد/iOS أو من اختبارات Dart.
  static Future<void> handleIncomingUri(String rawUri) async {
    final parsed = SharedLocationUriParser.parse(rawUri);
    if (parsed == null) {
      debugPrint('SharedLocationTaxiBridge: could not parse $rawUri');
      return;
    }
    _pendingUri = rawUri;
    await _openTaxiWithDestination(parsed);
  }

  /// إعادة المحاولة بعد جاهزية الواجهة/تسجيل الدخول.
  static Future<void> retryPendingIfAny() async {
    final uri = _pendingUri;
    if (uri == null || uri.isEmpty) return;
    final parsed = SharedLocationUriParser.parse(uri);
    if (parsed == null) return;
    await _openTaxiWithDestination(parsed);
  }

  static Future<void> _openTaxiWithDestination(
    SharedLocationParseResult parsed,
  ) async {
    if (_opening) return;
    if (!FeatureConfig().taxiCustomerEnabled) return;

    for (var attempt = 0; attempt < 40; attempt++) {
      final nav = PushNotificationService.rootNavigatorKey?.currentState;
      if (nav == null || !nav.mounted) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        continue;
      }
      final context = nav.context;

      final auth = context.authProvider;
      if (!auth.hasPhoneSession) {
        _stashDestination(context, parsed);
        if (attempt == 0) {
          GuestGate.requireAccount(
            context,
            message: 'سجّل دخولك لطلب تكسي إلى الموقع المرسل.',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
        continue;
      }

      _opening = true;
      try {
        _stashDestination(context, parsed);
        _pendingUri = null;
        await TaxiCustomerShell.open(context);
      } finally {
        _opening = false;
      }
      return;
    }
  }

  static void _stashDestination(
    BuildContext context,
    SharedLocationParseResult parsed,
  ) {
    final label = (parsed.label ?? '').trim().isNotEmpty
        ? parsed.label!.trim()
        : 'موقع من واتساب';
    final place = TaxiFavoritePlace(
      id:
          'shared_${parsed.lat.toStringAsFixed(5)}_${parsed.lng.toStringAsFixed(5)}',
      label: label,
      address: label,
      lat: parsed.lat,
      lng: parsed.lng,
    );
    context.read<TaxiProvider>().setPendingSavedPlace(
          place,
          TaxiSavedPlaceField.dropoff,
        );
  }
}
