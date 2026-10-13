import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../notifications/services/push_notification_service.dart';
import '../../../services/battery_optimization_service.dart';
import '../providers/taxi_provider.dart';
import 'taxi_api_service.dart';
import 'driver_presence_store.dart';
import 'taxi_driver_background_sync.dart';

typedef DriverProfileReader = Map<String, dynamic>? Function();
typedef DriverProfileWriter = Future<void> Function(Map<String, dynamic> profile);

/// يُبقي السائق «متصل» ويحدّث موقعه عند الإمكان.
///
/// ملاحظة: السائق يبقى متصلاً على الخادم بمجرد الضغط على "اتصال" حتى لو أغلق التطبيق.
/// يتم قطع الاتصال فقط عندما يضغط السائق "غير متصل" يدوياً، أو بعد 24 ساعة من الخمول
/// (عبر آلية expireStaleOnlineDrivers في الخادم).
/// لا نعرض إشعار نظام دائماً أثناء الاتصال.
class DriverPresenceService {
  DriverPresenceService._();
  static final DriverPresenceService instance = DriverPresenceService._();

  StreamSubscription<Position>? _positionSub;
  Timer? _pushRebindTimer;
  DateTime? _lastIosIncomingFetchAt;
  String? _activePhone;
  TaxiProvider? _taxi;
  DriverProfileReader? _readProfile;
  DriverProfileWriter? _writeProfile;

  bool get isRunning => _activePhone != null && _activePhone!.isNotEmpty;

  /// يضمن أن السائق متصل على الخادم دون إعادة تشغيل التدفقات.
  /// يُستدعى عند استئناف التطبيق وكانت الخدمة تعمل مسبقاً.
  Future<void> ensureOnline() async {
    final taxi = _taxi;
    if (taxi == null) return;
    if (!taxi.isOnline) {
      taxi.hydrateOnline(true);
    }
    await _setOnlineWithRetry(taxi);
  }

  LocationSettings _locationSettings() {
    if (!kIsWeb && Platform.isAndroid) {
      // بدون ForegroundNotificationConfig: لا يظهر إشعار «أنت متصل» في شريط النظام.
      // الاتصال على الخادم يبقى عبر زر «متصل»؛ التتبع يعمل أثناء فتح التطبيق وفي الخلفية
      // قدر ما يسمح نظام التشغيل بدون خدمة أمامية دائمة.
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 30,
        intervalDuration: const Duration(seconds: 20),
      );
    }
    if (!kIsWeb && Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: 30,
        showBackgroundLocationIndicator: false,
        allowBackgroundLocationUpdates: true,
        pauseLocationUpdatesAutomatically: false,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 30,
    );
  }

  Future<void> restoreIfNeeded({
    required String phone,
    required TaxiProvider taxiProvider,
    required DriverProfileReader readProfile,
    required DriverProfileWriter writeProfile,
  }) async {
    final wantsOnline = await DriverPresenceStore.getWantsOnline(phone);
    if (!wantsOnline) return;

    // السائق متصل فعلاً على الخادم، فقط أعد تشغيل تتبع الموقع
    if (taxiProvider.isOnline) {
      await _startLocationTracking(phone, taxiProvider, readProfile, writeProfile);
      return;
    }

    await start(
      phone: phone,
      taxiProvider: taxiProvider,
      readProfile: readProfile,
      writeProfile: writeProfile,
      announceOnline: true,
    );
  }

  Future<void> start({
    required String phone,
    required TaxiProvider taxiProvider,
    required DriverProfileReader readProfile,
    required DriverProfileWriter writeProfile,
    bool announceOnline = true,
  }) async {
    final normalized = phone.trim();
    if (normalized.isEmpty) return;

    await DriverPresenceStore.setWantsOnline(normalized, true);
    await _stopStreams();
    _activePhone = normalized;
    _taxi = taxiProvider;
    _readProfile = readProfile;
    _writeProfile = writeProfile;

    // أندرويد: اطلب إعفاء تحسين البطارية مرة واحدة لتبقى الخدمة الأمامية
    // (تتبع الموقع) حية بعد الخروج — مثل سلوك أوبر/بلي.
    if (!kIsWeb && Platform.isAndroid) {
      unawaited(BatteryOptimizationService.instance.requestExemptionOnce());
    }

    // Optimistic: اعرض «متصل» فوراً قبل أي شبكة — لا نجعل واجهة الكابتن
    // تنتظر ربط توكن FCM (الذي قد يبطئ على iOS أول ثوانٍ).
    if (announceOnline) {
      taxiProvider.hydrateOnline(true);
    }

    // أعد ربط توكن FCM عند الاتصال حتى تصل إشعارات الطلبات الجديدة.
    try {
      await PushNotificationService.instance.ensureUserBinding(normalized);
    } catch (error) {
      debugPrint('DriverPresence: push bind failed: $error');
    }
    _startPushRebindLoop(normalized);

    if (announceOnline) {
      await _setOnlineWithRetry(taxiProvider);
    }

    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return;
    }

    _positionSub = Geolocator.getPositionStream(
      locationSettings: _locationSettings(),
    ).listen(
      (pos) => unawaited(_onPosition(pos)),
      onError: (error) => debugPrint('DriverPresence: position error: $error'),
    );

    unawaited(_captureOnce());
  }

  /// يبدأ فقط تتبع الموقع بدون إرسال heartbeat أو إعلان online.
  /// يُستعمل عندما يكون السائق متصلاً فعلاً على الخادم ونحتاج إعادة تشغيل tracking.
  Future<void> _startLocationTracking(
    String phone,
    TaxiProvider taxiProvider,
    DriverProfileReader readProfile,
    DriverProfileWriter writeProfile,
  ) async {
    await _stopStreams();
    _activePhone = phone.trim();
    _taxi = taxiProvider;
    _readProfile = readProfile;
    _writeProfile = writeProfile;

    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return;
    }

    _positionSub = Geolocator.getPositionStream(
      locationSettings: _locationSettings(),
    ).listen(
      (pos) => unawaited(_onPosition(pos)),
      onError: (error) => debugPrint('DriverPresence: position error: $error'),
    );

    unawaited(_captureOnce());
  }

  Future<void> _setOnlineWithRetry(TaxiProvider taxiProvider) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await taxiProvider.setOnline(true, force: true);
        return;
      } catch (error) {
        debugPrint('DriverPresence: setOnline attempt ${attempt + 1} failed: $error');
        if (attempt < 2) {
          await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
        }
      }
    }
  }

  Future<void> stop({
    required String phone,
    required TaxiProvider taxiProvider,
    bool goOffline = false,
  }) async {
    final normalized = phone.trim();
    await _stopStreams();
    _activePhone = null;
    _taxi = null;
    _readProfile = null;
    _writeProfile = null;

    if (goOffline) {
      await DriverPresenceStore.setWantsOnline(normalized, false);
      try {
        await taxiProvider.setOnline(false);
      } catch (error) {
        debugPrint('DriverPresence: setOffline failed: $error');
      }
    }
  }

  /// عند تسجيل الخروج — إيقاف التتبع وإلغاء «متصل» على الخادم.
  Future<void> releaseForLogout(String phone) async {
    final normalized = phone.trim();
    await _stopStreams();
    _activePhone = null;
    _taxi = null;
    _readProfile = null;
    _writeProfile = null;
    if (normalized.isEmpty) return;
    await DriverPresenceStore.setWantsOnline(normalized, false);
    try {
      await TaxiApiService.setDriverOnlineStatus(false, manual: true);
    } catch (error) {
      debugPrint('DriverPresence: logout offline failed: $error');
    }
  }

  Future<void> _stopStreams() async {
    await _positionSub?.cancel();
    _positionSub = null;
    _pushRebindTimer?.cancel();
    _pushRebindTimer = null;
  }

  /// إعادة تسجيل توكن FCM دورياً أثناء الاتصال — يغطي فشل التسجيل الأول وتجديد التوكن.
  void _startPushRebindLoop(String phone) {
    _pushRebindTimer?.cancel();
    _pushRebindTimer = Timer.periodic(const Duration(minutes: 3), (_) async {
      final active = _activePhone;
      if (active == null || active.isEmpty) return;
      try {
        final ok =
            await PushNotificationService.instance.ensureUserBinding(active);
        debugPrint('DriverPresence: periodic push rebind ok=$ok phone=$active');
      } catch (error) {
        debugPrint('DriverPresence: periodic push rebind failed: $error');
      }
    });
  }

  /// ردّ على طلب الموقع الحي من الخادم (رادار الطلبات الجديدة):
  /// التقاط GPS فوري وإرساله ليقرأ الرادار إحداثيات حقيقية.
  Future<void> reportNow() async {
    if (isRunning) {
      await _captureOnce();
      return;
    }
    await TaxiDriverBackgroundSync.reportLiveLocation();
  }

  Future<void> _captureOnce() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: _locationSettings(),
      ).timeout(const Duration(seconds: 12));
      await _onPosition(pos);
    } catch (error) {
      debugPrint('DriverPresence: captureOnce failed: $error');
    }
  }

  Future<void> _onPosition(Position pos) async {
    final taxi = _taxi;
    final readProfile = _readProfile;
    if (taxi == null || readProfile == null) return;

    final activeTrip = taxi.currentRequest;
    final hasActiveTrip = activeTrip != null &&
        activeTrip.id.isNotEmpty &&
        !activeTrip.isCompleted &&
        !activeTrip.isCancelled;

    if (hasActiveTrip) {
      try {
        await taxi.updateDriverTripLocation(
          requestId: activeTrip.id,
          lat: pos.latitude,
          lng: pos.longitude,
        );
      } catch (_) {}
    }

    final profile = Map<String, dynamic>.from(readProfile() ?? {});
    final taxiType = profile['taxiType']?.toString();

    try {
      await TaxiApiService.updateDriverPresenceLocation(
        lat: pos.latitude,
        lng: pos.longitude,
        taxiType: taxiType,
        available: !hasActiveTrip,
      );
    } catch (error) {
      debugPrint('DriverPresence: presence location failed: $error');
    }

    profile['latitude'] = pos.latitude;
    profile['longitude'] = pos.longitude;
    profile['lat'] = pos.latitude;
    profile['lng'] = pos.longitude;
    profile['locationUpdatedAt'] = DateTime.now().toIso8601String();

    taxi.updateIncomingPollLocation(
      lat: pos.latitude,
      lng: pos.longitude,
    );

    unawaited(
      TaxiDriverBackgroundSync.persistDriverLocation(pos.latitude, pos.longitude),
    );

    // iOS: كل تحديث موقع في الخلفية = فحص سريع للطلبات (بديل الـ Socket المقطوع).
    if (!kIsWeb &&
        Platform.isIOS &&
        taxi.isOnline &&
        !hasActiveTrip) {
      final now = DateTime.now();
      if (_lastIosIncomingFetchAt == null ||
          now.difference(_lastIosIncomingFetchAt!) >=
              const Duration(seconds: 12)) {
        _lastIosIncomingFetchAt = now;
        unawaited(taxi.fetchIncomingRequests());
      }
    }
  }
}
