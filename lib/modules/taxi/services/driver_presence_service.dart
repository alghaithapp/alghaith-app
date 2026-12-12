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
  Timer? _tripHeartbeatTimer;
  DateTime? _lastTripLocationAt;
  DateTime? _lastIosIncomingFetchAt;
  String? _activePhone;
  TaxiProvider? _taxi;
  DriverProfileReader? _readProfile;
  DriverProfileWriter? _writeProfile;
  bool _tripOnly = false;
  bool _streamTracksTrip = false;
  int _streamVersion = 0;

  bool get isRunning => _activePhone != null && _activePhone!.isNotEmpty;

  /// الخدمة تعمل لهذا السائق (اتصال كامل وتتبع موقع حي): لا حاجة لإعادة التشغيل.
  /// يُعاد الإعلان كل 30 دقيقة حتى لا يُعتبر السائق الواقف متروكاً على الخادم.
  bool isActiveFor(String phone) {
    final at = _lastAnnouncedAt;
    return _activePhone == phone.trim() &&
        !_tripOnly &&
        _positionSub != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 30);
  }

  DateTime? _lastAnnouncedAt;

  /// يضمن أن السائق متصل على الخادم دون إعادة تشغيل التدفقات.
  /// يُستدعى عند استئناف التطبيق وكانت الخدمة تعمل مسبقاً.
  Future<void> ensureOnline() async {
    final taxi = _taxi;
    if (taxi == null || _tripOnly) return;
    if (!taxi.isOnline) {
      taxi.hydrateOnline(true);
    }
    await _setOnlineWithRetry(taxi);
  }

  bool _hasActiveTrip(TaxiProvider? taxi) {
    final trip = taxi?.currentRequest;
    return trip != null &&
        trip.id.isNotEmpty &&
        !trip.isCompleted &&
        !trip.isCancelled;
  }

  void _bindTaxi(TaxiProvider taxi) {
    if (_taxi == taxi) return;
    _taxi?.removeListener(_onTaxiChanged);
    _taxi = taxi;
    taxi.addListener(_onTaxiChanged);
  }

  void _onTaxiChanged() {
    final active = _hasActiveTrip(_taxi);
    if (_tripOnly && !active) {
      final taxi = _taxi;
      final phone = _activePhone;
      if (taxi != null && phone != null) {
        _tripOnly = false;
        unawaited(stop(phone: phone, taxiProvider: taxi));
      }
      return;
    }
    if (_activePhone == null || active == _streamTracksTrip) return;
    _streamTracksTrip = active;
    unawaited(_startLocationStream());
  }

  LocationSettings _locationSettings({bool activeTrip = false}) {
    if (!kIsWeb && Platform.isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: activeTrip ? 5 : 30,
        intervalDuration: activeTrip
            ? const Duration(seconds: 5)
            : const Duration(seconds: 20),
        foregroundNotificationConfig: activeTrip
            ? const ForegroundNotificationConfig(
                notificationTitle: 'رحلة تكسي نشطة',
                notificationText: 'موقعك يُحدَّث ليتمكن الزبون من تتبع الرحلة',
                notificationChannelName: 'تتبع رحلة التكسي',
                enableWakeLock: true,
                setOngoing: true,
              )
            : null,
      );
    }
    if (!kIsWeb && Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: activeTrip ? 5 : 30,
        showBackgroundLocationIndicator: false,
        allowBackgroundLocationUpdates: true,
        pauseLocationUpdatesAutomatically: false,
      );
    }
    return LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: activeTrip ? 5 : 30,
    );
  }

  Future<void> restoreIfNeeded({
    required String phone,
    required TaxiProvider taxiProvider,
    required DriverProfileReader readProfile,
    required DriverProfileWriter writeProfile,
  }) async {
    final wantsOnline = await DriverPresenceStore.getWantsOnline(phone);
    if (!wantsOnline) {
      await ensureTripTracking(phone: phone, taxiProvider: taxiProvider);
      return;
    }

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
    _tripOnly = false;
    _streamTracksTrip = _hasActiveTrip(taxiProvider);
    _bindTaxi(taxiProvider);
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

    await _startLocationStream();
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
    _tripOnly = false;
    _streamTracksTrip = _hasActiveTrip(taxiProvider);
    _bindTaxi(taxiProvider);
    _readProfile = readProfile;
    _writeProfile = writeProfile;

    await _startLocationStream();
  }

  Future<void> ensureTripTracking({
    required String phone,
    required TaxiProvider taxiProvider,
  }) async {
    if (!_hasActiveTrip(taxiProvider) || phone.trim().isEmpty) return;
    if (_activePhone == phone.trim() && !_tripOnly) {
      if (_positionSub == null) await _startLocationStream();
      return;
    }
    if (_activePhone == phone.trim() && _tripOnly && _positionSub != null) {
      return;
    }
    await _stopStreams();
    _activePhone = phone.trim();
    _tripOnly = true;
    _streamTracksTrip = true;
    _bindTaxi(taxiProvider);
    _readProfile = null;
    _writeProfile = null;
    await _startLocationStream();
  }

  Future<void> _startLocationStream() async {
    final version = ++_streamVersion;
    _tripHeartbeatTimer?.cancel();
    _tripHeartbeatTimer = null;
    await _positionSub?.cancel();
    _positionSub = null;
    if (_activePhone == null || _taxi == null || version != _streamVersion) {
      return;
    }
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever ||
          version != _streamVersion) {
        return;
      }
      _streamTracksTrip = _hasActiveTrip(_taxi);
      _positionSub = Geolocator.getPositionStream(
        locationSettings: _locationSettings(activeTrip: _streamTracksTrip),
      ).listen(
        (pos) => unawaited(_onPosition(pos)),
        onError: (error) {
          debugPrint('DriverPresence: position error: $error');
          if (version != _streamVersion) return;
          final failed = _positionSub;
          _positionSub = null;
          if (failed != null) unawaited(failed.cancel());
          Future<void>.delayed(const Duration(seconds: 5), () {
            if (version == _streamVersion && _activePhone != null &&
                (_streamTracksTrip || _taxi?.isOnline == true)) {
              unawaited(_startLocationStream());
            }
          });
        },
      );
      unawaited(_captureOnce());
      if (_streamTracksTrip) {
        _tripHeartbeatTimer = Timer.periodic(
          const Duration(seconds: 20),
          (_) {
            final lastAt = _lastTripLocationAt;
            if (_hasActiveTrip(_taxi) &&
                (lastAt == null ||
                    DateTime.now().difference(lastAt) >=
                        const Duration(seconds: 15))) {
              unawaited(_captureOnce());
            }
          },
        );
      }
    } catch (error) {
      debugPrint('DriverPresence: location stream failed: $error');
    }
  }

  Future<void> _setOnlineWithRetry(TaxiProvider taxiProvider) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await taxiProvider.setOnline(true, force: true);
        _lastAnnouncedAt = DateTime.now();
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
    final keepTrackingTrip = goOffline && _hasActiveTrip(taxiProvider);
    await _stopStreams();
    _taxi?.removeListener(_onTaxiChanged);
    _activePhone = null;
    _taxi = null;
    _readProfile = null;
    _writeProfile = null;
    _tripOnly = false;
    _streamTracksTrip = false;

    if (goOffline) {
      await DriverPresenceStore.setWantsOnline(normalized, false);
      try {
        await taxiProvider.setOnline(false);
      } catch (error) {
        debugPrint('DriverPresence: setOffline failed: $error');
      }
    }
    if (keepTrackingTrip) {
      await ensureTripTracking(phone: normalized, taxiProvider: taxiProvider);
    }
  }

  /// عند تسجيل الخروج — إيقاف التتبع وإلغاء «متصل» على الخادم.
  Future<void> releaseForLogout(String phone) async {
    final normalized = phone.trim();
    await _stopStreams();
    _taxi?.removeListener(_onTaxiChanged);
    _activePhone = null;
    _taxi = null;
    _readProfile = null;
    _writeProfile = null;
    _tripOnly = false;
    _streamTracksTrip = false;
    if (normalized.isEmpty) return;
    await DriverPresenceStore.setWantsOnline(normalized, false);
    try {
      await TaxiApiService.setDriverOnlineStatus(false, manual: true);
    } catch (error) {
      debugPrint('DriverPresence: logout offline failed: $error');
    }
  }

  Future<void> _stopStreams() async {
    _streamVersion++;
    _tripHeartbeatTimer?.cancel();
    _tripHeartbeatTimer = null;
    _lastTripLocationAt = null;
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
        locationSettings: _locationSettings(activeTrip: _streamTracksTrip),
      ).timeout(const Duration(seconds: 12));
      await _onPosition(pos);
    } catch (error) {
      debugPrint('DriverPresence: captureOnce failed: $error');
    }
  }

  Future<void> _onPosition(Position pos) async {
    final taxi = _taxi;
    final readProfile = _readProfile;
    if (taxi == null) return;

    final activeTrip = taxi.currentRequest;
    final hasActiveTrip = activeTrip != null &&
        activeTrip.id.isNotEmpty &&
        !activeTrip.isCompleted &&
        !activeTrip.isCancelled;

    if (hasActiveTrip) {
      _lastTripLocationAt = DateTime.now();
      try {
        await taxi.updateDriverTripLocation(
          requestId: activeTrip.id,
          lat: pos.latitude,
          lng: pos.longitude,
        );
      } catch (error) {
        debugPrint('DriverPresence: trip location failed: $error');
      }
    }

    final profile = Map<String, dynamic>.from(readProfile?.call() ?? {});
    final taxiType = profile['taxiType']?.toString();

    if (!hasActiveTrip && !_tripOnly && taxi.isOnline) {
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
