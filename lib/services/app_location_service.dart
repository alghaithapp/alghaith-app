import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class LocationAccessResult {
  final bool ok;
  final String messageAr;
  final bool needOpenSettings;
  final Position? position;

  const LocationAccessResult({
    required this.ok,
    required this.messageAr,
    this.needOpenSettings = false,
    this.position,
  });
}

/// يطلب إذن الموقع عند فتح التطبيق ويحتفظ بآخر إحداثيات معروفة
/// لاستخدامها في التكسي والمتاجر والتوصيل.
class AppLocationService {
  AppLocationService._();

  static final AppLocationService instance = AppLocationService._();

  bool _requestedThisSession = false;
  Position? _lastPosition;

  Position? get lastPosition => _lastPosition;
  double? get lastLatitude => _lastPosition?.latitude;
  double? get lastLongitude => _lastPosition?.longitude;
  bool get hasFix => _lastPosition != null;

  /// يُستدعى عند إقلاع التطبيق: يظهر حوار النظام إن لم يُمنح الإذن بعد.
  Future<void> requestAccessOnAppOpen({bool capturePosition = true}) async {
    if (kIsWeb || _requestedThisSession) return;
    _requestedThisSession = true;
    await ensureAccess(
      requestPermission: true,
      capturePosition: capturePosition,
    );
  }

  /// يتحقق من GPS + الصلاحية (ويطلبها عند الحاجة). مطلوب لاستخدام التطبيق.
  Future<LocationAccessResult> ensureAccess({
    bool requestPermission = true,
    bool capturePosition = true,
  }) async {
    if (kIsWeb) {
      return const LocationAccessResult(
        ok: true,
        messageAr: '',
      );
    }

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationAccessResult(
          ok: false,
          needOpenSettings: true,
          messageAr:
              'خدمات الموقع (GPS) مغلقة. فعّلها من إعدادات الجهاز ثم اضغط «تفعيل الموقع والمتابعة».',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && requestPermission) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const LocationAccessResult(
          ok: false,
          needOpenSettings: false,
          messageAr:
              'يجب السماح للتطبيق بالوصول إلى موقعك لاستخدام خدمات الغيث.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationAccessResult(
          ok: false,
          needOpenSettings: true,
          messageAr:
              'تم رفض صلاحية الموقع بشكل دائم. افتح إعدادات التطبيق وفعّل الموقع يدوياً.',
        );
      }

      if (!capturePosition) {
        return LocationAccessResult(
          ok: true,
          messageAr: '',
          position: _lastPosition,
        );
      }

      try {
        _lastPosition = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 12),
          ),
        );
      } catch (_) {
        _lastPosition ??= await Geolocator.getLastKnownPosition();
      }

      if (_lastPosition == null) {
        return const LocationAccessResult(
          ok: false,
          needOpenSettings: true,
          messageAr:
              'تعذّر تحديد موقعك. تأكد من تفعيل GPS وأنك في مكان بإشارة جيدة ثم أعد المحاولة.',
        );
      }

      return LocationAccessResult(
        ok: true,
        messageAr: '',
        position: _lastPosition,
      );
    } catch (error) {
      debugPrint('Location: ensureAccess failed: $error');
      return LocationAccessResult(
        ok: false,
        needOpenSettings: true,
        messageAr: 'تعذّر التحقق من الموقع. أعد المحاولة أو افتح إعدادات الموقع.',
      );
    }
  }

  /// تحديث صامت للموقع إن كان الإذن ممنوحاً مسبقاً.
  Future<Position?> refreshIfPermitted() async {
    if (kIsWeb) return _lastPosition;
    try {
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return _lastPosition;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        return _lastPosition;
      }
      _lastPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      return _lastPosition;
    } catch (error) {
      debugPrint('Location: refresh failed: $error');
      return _lastPosition;
    }
  }
}
