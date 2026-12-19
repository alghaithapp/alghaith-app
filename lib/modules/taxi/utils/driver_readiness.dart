import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../notifications/services/push_notification_service.dart';
import '../../driver/services/driver_service.dart';
import '../../../utils/driver_profile_fields.dart';
import '../providers/taxi_provider.dart';
import '../services/driver_presence_service.dart';
import '../services/driver_presence_store.dart';

enum DriverReadinessIssue {
  notificationsDenied,
  pushTokenMissing,
  locationDenied,
  locationMissing,
  taxiTypeMissing,
  taxiServiceDisabled,
}

class DriverReadinessStatus {
  final bool notificationsOk;
  final bool pushTokenOk;
  final bool locationPermissionOk;
  final bool locationSaved;
  final bool taxiTypeOk;
  final bool taxiServiceOk;

  const DriverReadinessStatus({
    required this.notificationsOk,
    required this.pushTokenOk,
    required this.locationPermissionOk,
    required this.locationSaved,
    required this.taxiTypeOk,
    required this.taxiServiceOk,
  });

  bool get isReady =>
      notificationsOk &&
      pushTokenOk &&
      locationPermissionOk &&
      locationSaved &&
      taxiTypeOk &&
      taxiServiceOk;

  List<DriverReadinessIssue> get issues {
    final result = <DriverReadinessIssue>[];
    if (!notificationsOk) result.add(DriverReadinessIssue.notificationsDenied);
    if (!pushTokenOk) {
      result.add(DriverReadinessIssue.pushTokenMissing);
    }
    if (!locationPermissionOk) result.add(DriverReadinessIssue.locationDenied);
    if (locationPermissionOk && !locationSaved) {
      result.add(DriverReadinessIssue.locationMissing);
    }
    if (!taxiTypeOk) result.add(DriverReadinessIssue.taxiTypeMissing);
    if (!taxiServiceOk) result.add(DriverReadinessIssue.taxiServiceDisabled);
    return result;
  }
}

abstract final class DriverReadiness {
  static bool _taxiServiceEnabled(Map<String, dynamic>? profile) {
    final services = profile?['services'];
    if (services is Map) {
      final value = services['taxi'];
      if (value is bool) return value;
    }
    return true;
  }

  static bool _hasSavedLocation(Map<String, dynamic>? profile) {
    final lat = (profile?['latitude'] ?? profile?['lat']) as num?;
    final lng = (profile?['longitude'] ?? profile?['lng']) as num?;
    return lat != null && lng != null && lat != 0 && lng != 0;
  }

  static DriverReadinessStatus fromProfile({
    required Map<String, dynamic>? profile,
    required bool notificationsOk,
    required bool pushTokenOk,
    required bool locationPermissionOk,
  }) {
    return DriverReadinessStatus(
      notificationsOk: notificationsOk,
      pushTokenOk: pushTokenOk,
      locationPermissionOk: locationPermissionOk,
      locationSaved: _hasSavedLocation(profile),
      taxiTypeOk: DriverProfileFields.taxiType(profile).isNotEmpty,
      taxiServiceOk: _taxiServiceEnabled(profile),
    );
  }

  /// تقييم الجاهزية مع محاولات إصلاح شائعة (توكن الإشعارات + الموقع).
  static Future<DriverReadinessStatus> evaluateReadiness({
    required DriverService driver,
    required String phone,
    bool captureLocationIfMissing = true,
    bool retryPushToken = true,
  }) async {
    // الفحوصات المستقلة بالتوازي — لا ننتظرها تسلسلياً (يسرّع "غير متصل → متصل").
    final checks = await Future.wait<Object>([
      checkNotificationsAuthorized(),
      _resolvePushBinding(phone, retryPushToken),
      Geolocator.checkPermission(),
    ]);
    final notificationsOk = checks[0] as bool;
    final pushTokenOk = checks[1] as bool;
    final permission = checks[2] as LocationPermission;
    final locationPermissionOk = permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;

    var profile = Map<String, dynamic>.from(driver.driverProfile ?? {});
    if (captureLocationIfMissing &&
        locationPermissionOk &&
        !_hasSavedLocation(profile)) {
      final pos = await captureCurrentPosition();
      if (pos != null) {
        profile['latitude'] = pos.latitude;
        profile['longitude'] = pos.longitude;
        profile['lat'] = pos.latitude;
        profile['lng'] = pos.longitude;
        try {
          await driver.setDriverProfile(profile);
        } catch (error) {
          debugPrint('DriverReadiness: location save failed: $error');
        }
      }
    }

    return fromProfile(
      profile: driver.driverProfile ?? profile,
      notificationsOk: notificationsOk,
      pushTokenOk: pushTokenOk,
      locationPermissionOk: locationPermissionOk,
    );
  }

  static Future<bool> _resolvePushBinding(String phone, bool retryPushToken) async {
    try {
      final push = PushNotificationService.instance;
      if (push.hasToken && phone.isEmpty) return true;
      if (phone.isNotEmpty) return await push.ensureUserBinding(phone);
      return false;
    } catch (_) {
      return false;
    }
  }

  /// مصدر واحد لمزامنة «متصل / غير متصل» مع الخادم حسب الجاهزية الفعلية.
  /// الإشعارات + توكن FCM شرط إلزامي للاتصال — لا يُتجاهل.
  static Future<DriverReadinessStatus> syncDriverOnlineFromReadiness({
    required DriverService driver,
    required TaxiProvider taxiProvider,
    required String phone,
    bool captureLocationIfMissing = true,
  }) async {
    var status = await evaluateReadiness(
      driver: driver,
      phone: phone,
      captureLocationIfMissing: captureLocationIfMissing,
    );
    taxiProvider.setReadinessStatus(status);

    final profile = driver.driverProfile;
    final lat = (profile?['latitude'] ?? profile?['lat']) as num?;
    final lng = (profile?['longitude'] ?? profile?['lng']) as num?;
    if (lat != null && lng != null && lat != 0 && lng != 0) {
      taxiProvider.updateIncomingPollLocation(
        lat: lat.toDouble(),
        lng: lng.toDouble(),
      );
    }

    var wantsOnline = await DriverPresenceStore.getWantsOnline(phone);
    final serverAvailable = profile?['available'] == true;

    // بعد تحديث التطبيق/مسح البيانات: prefs تُصفَّر بينما الخادم ما زال «متصل».
    // استعد نية الاتصال من الخادم بدل فصل صامت بدون سبب ظاهر.
    if (!wantsOnline && serverAvailable) {
      wantsOnline = true;
      await DriverPresenceStore.setWantsOnline(phone, true);
    }

    // Optimistic: اعرض «متصل» فوراً قبل فحوصات الجاهزية الشبكية البطيئة
    // (توكن FCM على iOS يتأخر أحياناً) — إن فشلت تُعكس الحالة وتظهر لافتة الإصلاح.
    if (wantsOnline && !taxiProvider.isOnline) {
      taxiProvider.hydrateOnline(true);
    }

    // إعادة الربط القوية (تحذف التوكن) فقط إن لم يوجد توكن أصلاً. توكن لم يؤكد
    // الخادم حفظه لا يُحذف: ensureUserBinding يعيد رفعه في كل فحص.
    final needsRebind =
        !status.pushTokenOk && !PushNotificationService.instance.hasToken;
    if ((wantsOnline || taxiProvider.isOnline) &&
        (!status.notificationsOk || needsRebind) &&
        phone.isNotEmpty) {
      if (!status.notificationsOk) {
        await requestNotifications();
      }
      if (needsRebind) {
        await PushNotificationService.instance.forceRebindForUser(phone);
      }
      status = await evaluateReadiness(
        driver: driver,
        phone: phone,
        captureLocationIfMissing: false,
        retryPushToken: true,
      );
      taxiProvider.setReadinessStatus(status);
    }

    // اتصال واستقبال الطلبات عبر Socket/HTTP حتى لو تأخر توكن FCM أو إذن الإشعارات
    // (الشريط يبقى للتذكير). الموقع + نوع المركبة ما زالا إلزاميين.
    final coreReady = status.locationPermissionOk &&
        status.locationSaved &&
        status.taxiTypeOk &&
        status.taxiServiceOk;

    if (wantsOnline && coreReady) {
      // الفحص الدوري (كل 30 ثانية): السائق متصل والخدمة تعمل — لا نعيد
      // الاتصال وربط التوكن وتتبع الموقع في كل مرة.
      if (taxiProvider.isOnline &&
          DriverPresenceService.instance.isActiveFor(phone)) {
        return status;
      }
      await DriverPresenceService.instance.start(
        phone: phone,
        taxiProvider: taxiProvider,
        readProfile: () => driver.driverProfile,
        writeProfile: driver.setDriverProfile,
        announceOnline: true,
      );
      return status;
    }

    if (!coreReady &&
        (taxiProvider.isOnline || wantsOnline || serverAvailable)) {
      await DriverPresenceService.instance.stop(
        phone: phone,
        taxiProvider: taxiProvider,
        goOffline: true,
      );
      // أبقِ نية الاتصال إن كان الخادم/المستخدم يريد الاتصال —
      // حتى يظهر الشريط ويستطيع الضغط «إصلاح» ثم يعود للاتصال.
      if (wantsOnline || serverAvailable) {
        await DriverPresenceStore.setWantsOnline(phone, true);
      }
      taxiProvider.hydrateOnline(false);
      return status;
    }

    if (!wantsOnline && taxiProvider.isOnline) {
      await DriverPresenceService.instance.stop(
        phone: phone,
        taxiProvider: taxiProvider,
        goOffline: true,
      );
    }

    if (!wantsOnline) {
      taxiProvider.hydrateOnline(false);
    }

    return status;
  }

  /// محاولة اتصال يدوية — تفشل برسالة واضحة إن لم تكتمل الإشعارات.
  static Future<({bool ok, String messageAr})> requestGoOnline({
    required DriverService driver,
    required TaxiProvider taxiProvider,
    required String phone,
  }) async {
    await requestNotifications();
    final bind =
        await PushNotificationService.instance.forceRebindForUser(phone);
    // تأجيل الحفظ على الخادم عطل مؤقت (يُعاد الرفع تلقائياً) — لا يمنع الاتصال،
    // ويبقى الشريط ظاهراً حتى يتأكد الربط.
    if (!bind.ok && !bind.deferred) {
      return (ok: false, messageAr: bind.messageAr);
    }

    await DriverPresenceStore.setWantsOnline(phone, true);
    final status = await syncDriverOnlineFromReadiness(
      driver: driver,
      taxiProvider: taxiProvider,
      phone: phone,
    );

    final blocking = status.issues.where((issue) =>
        !(bind.deferred && issue == DriverReadinessIssue.pushTokenMissing));
    if (blocking.isNotEmpty) {
      final hint = issueTitle(blocking.first);
      return (
        ok: false,
        messageAr:
            'لا يمكن الاتصال: $hint. أكمل الإعداد من الشريط أعلاه ثم حاول مجدداً.',
      );
    }
    if (!taxiProvider.isOnline) {
      return (
        ok: false,
        messageAr:
            'تعذر تفعيل الاتصال على الخادم. تحقق من الإنترنت وحاول مجدداً.',
      );
    }
    return (
      ok: true,
      messageAr: bind.deferred
          ? bind.messageAr
          : 'أنت متصل الآن وستصلك إشعارات الطلبات.',
    );
  }

  static String offlineHint(DriverReadinessStatus status) {
    final issues = status.issues;
    if (issues.isEmpty) return 'غير متصل';
    return issueTitle(issues.first);
  }

  static Future<bool> checkNotificationsAuthorized() async {
    final push = PushNotificationService.instance;
    if (!push.isFirebaseConfigured) return false;
    if (await push.areNotificationsAuthorized()) return true;

    if (await Permission.notification.isGranted) return true;
    return false;
  }

  static Future<bool> requestNotifications() async {
    final push = PushNotificationService.instance;
    if (!push.isFirebaseConfigured) return false;

    var granted = await push.requestNotificationsPermission();
    if (!granted) {
      // يرمي إن كان طلب إذن آخر جارياً — لا نقطع تجهيز الكابتن.
      try {
        final status = await Permission.notification.request();
        granted = status.isGranted;
      } catch (error) {
        debugPrint('DriverReadiness: notification permission failed: $error');
      }
    }
    return granted || await checkNotificationsAuthorized();
  }

  static Future<LocationPermission> ensureLocationPermission() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission;
  }

  static Future<Position?> captureCurrentPosition() async {
    final permission = await ensureLocationPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    ).timeout(const Duration(seconds: 10));
  }

  static ({Map<String, dynamic> profile, bool changed}) ensureProfileDefaults(
    Map<String, dynamic>? profile,
  ) {
    final next = Map<String, dynamic>.from(profile ?? {});
    var changed = false;

    if (DriverProfileFields.taxiType(next).isEmpty) {
      next['taxiType'] = 'economic';
      changed = true;
    }

    final services = Map<String, dynamic>.from(
      next['services'] is Map ? next['services'] as Map : {},
    );
    if (services['taxi'] != true) {
      services['taxi'] = true;
      next['services'] = services;
      changed = true;
    }

    if (next['available'] != true) {
      next['available'] = true;
      changed = true;
    }

    return (profile: next, changed: changed);
  }

  static String issueTitle(DriverReadinessIssue issue) {
    switch (issue) {
      case DriverReadinessIssue.notificationsDenied:
        return 'فعّل الإشعارات';
      case DriverReadinessIssue.pushTokenMissing:
        return 'اربط جهازك بالإشعارات';
      case DriverReadinessIssue.locationDenied:
        return 'اسمح بالوصول للموقع';
      case DriverReadinessIssue.locationMissing:
        return 'حدّث موقعك الحالي';
      case DriverReadinessIssue.taxiTypeMissing:
        return 'حدد نوع مركبتك';
      case DriverReadinessIssue.taxiServiceDisabled:
        return 'فعّل خدمة التكسي';
    }
  }

  static String issueDescription(DriverReadinessIssue issue) {
    switch (issue) {
      case DriverReadinessIssue.notificationsDenied:
        return 'لن تصلك طلبات الرحلات على الهاتف بدون إذن الإشعارات.';
      case DriverReadinessIssue.pushTokenMissing:
        return 'الجهاز غير مربوط بالخادم. اضغط إصلاح، اسمح بالإشعارات، وتأكد من الإنترنت وخدمات Google.';
      case DriverReadinessIssue.locationDenied:
        return 'النظام يحتاج موقعك لإرسال الطلبات القريبة منك فقط.';
      case DriverReadinessIssue.locationMissing:
        return 'لم يُحفظ موقعك بعد. اضغط لتحديث الموقع الآن.';
      case DriverReadinessIssue.taxiTypeMissing:
        return 'اختر نوع التكسي (اقتصادي / سيارة 11 راكب) ليتطابق مع طلبات الزبائن.';
      case DriverReadinessIssue.taxiServiceDisabled:
        return 'خدمة التكسي معطّلة في حسابك. فعّلها لاستقبال الطلبات.';
    }
  }
}
