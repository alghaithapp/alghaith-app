import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../driver/services/driver_service.dart';
import '../providers/taxi_provider.dart';

/// موقع الكابتن الحالي للعرض (استطلاع / ملف السائق).
(double?, double?) resolveDriverMapLatLng(BuildContext context) {
  final taxi = context.watch<TaxiProvider>();
  var lat = taxi.incomingPollLat;
  var lng = taxi.incomingPollLng;
  if (lat != null &&
      lng != null &&
      lat != 0 &&
      lng != 0 &&
      lat.isFinite &&
      lng.isFinite) {
    return (lat, lng);
  }

  final profile = context.watch<DriverService>().driverProfile;
  lat = ((profile?['latitude'] ?? profile?['lat']) as num?)?.toDouble();
  lng = ((profile?['longitude'] ?? profile?['lng']) as num?)?.toDouble();
  if (lat != null &&
      lng != null &&
      lat != 0 &&
      lng != 0 &&
      lat.isFinite &&
      lng.isFinite) {
    return (lat, lng);
  }
  return (null, null);
}

// قراءة GPS طازجة مشتركة — تُدمج النداءات المتزامنة (عدة بطاقات طلبات
// على الشاشة) وتُخزَّن النتيجة لثوانٍ حتى لا تتكرر طلبات GPS.
Future<(double?, double?)>? _freshFixInFlight;
(double, double)? _freshFix;
DateTime? _freshFixAt;

Future<(double?, double?)> _captureFreshDriverLatLng(Duration timeout) async {
  try {
    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return (null, null);
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    ).timeout(timeout);
    final lat = pos.latitude;
    final lng = pos.longitude;
    if (!lat.isFinite ||
        !lng.isFinite ||
        (lat == 0 && lng == 0) ||
        pos.accuracy > 400) {
      return (null, null);
    }
    _freshFix = (lat, lng);
    _freshFixAt = DateTime.now();
    return (lat, lng);
  } catch (_) {
    return (null, null);
  }
}

/// قراءة GPS طازجة للكابتن (لا تطلب الإذن — يُفترض أن إذن الموقع مُنح
/// للسائق المتصل). تعيد (null, null) عند رفض الإذن أو انتهاء المهلة أو
/// ضعف دقة القراءة.
Future<(double?, double?)> resolveFreshDriverLatLng({
  Duration timeout = const Duration(seconds: 5),
  Duration maxAge = const Duration(seconds: 20),
}) {
  final fix = _freshFix;
  final at = _freshFixAt;
  if (fix != null && at != null && DateTime.now().difference(at) < maxAge) {
    return Future<(double?, double?)>.value((fix.$1, fix.$2));
  }
  return _freshFixInFlight ??=
      _captureFreshDriverLatLng(timeout).whenComplete(() {
    _freshFixInFlight = null;
  });
}

/// أفضل موقع متاح للكابتن لحساب المسافة:
/// قراءة GPS طازجة أولاً (تحدّث موقع الاستطلاع حتى تتسق باقي الواجهات)،
/// وإلا آخر موقع معروف من الاستطلاع/الملف.
Future<(double?, double?)> resolveBestDriverLatLng(
  BuildContext context,
) async {
  final (freshLat, freshLng) = await resolveFreshDriverLatLng();
  if (freshLat != null && freshLng != null) {
    try {
      context.read<TaxiProvider>().updateIncomingPollLocation(
            lat: freshLat,
            lng: freshLng,
          );
    } catch (_) {}
    return (freshLat, freshLng);
  }
  try {
    final taxi = context.read<TaxiProvider>();
    final lat = taxi.incomingPollLat;
    final lng = taxi.incomingPollLng;
    if (lat != null &&
        lng != null &&
        lat != 0 &&
        lng != 0 &&
        lat.isFinite &&
        lng.isFinite) {
      return (lat, lng);
    }
    final profile = context.read<DriverService>().driverProfile;
    final pLat =
        ((profile?['latitude'] ?? profile?['lat']) as num?)?.toDouble();
    final pLng =
        ((profile?['longitude'] ?? profile?['lng']) as num?)?.toDouble();
    if (pLat != null &&
        pLng != null &&
        pLat != 0 &&
        pLng != 0 &&
        pLat.isFinite &&
        pLng.isFinite) {
      return (pLat, pLng);
    }
  } catch (_) {}
  return (null, null);
}
