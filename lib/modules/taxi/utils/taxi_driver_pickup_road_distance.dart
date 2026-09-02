import 'package:latlong2/latlong.dart';

import '../services/taxi_places_service.dart';
import 'taxi_distance_calculator.dart';

/// مسافة الطريق (Directions) بين موقع الكابتن ونقطة انطلاق الزبون.
/// لا تستخدم المسافة الجوية — إن تعذّر المسار تُعاد null.
class TaxiDriverPickupRoadDistance {
  TaxiDriverPickupRoadDistance._();

  static final Map<String, Future<String?>> _labelFutures = {};

  static String _cacheKey({
    required double driverLat,
    required double driverLng,
    required double pickupLat,
    required double pickupLng,
  }) {
    // تقريب خفيف لتقليل استدعاءات Directions عند اهتزاز GPS.
    String r(double v) => v.toStringAsFixed(4);
    return '${r(driverLat)},${r(driverLng)}>${r(pickupLat)},${r(pickupLng)}';
  }

  /// نص عربي لمسافة الطريق، أو null إن نقصت الإحداثيات / فشل التوجيه.
  static Future<String?> awayLabel({
    required double? driverLat,
    required double? driverLng,
    required double pickupLat,
    required double pickupLng,
  }) {
    if (driverLat == null ||
        driverLng == null ||
        !driverLat.isFinite ||
        !driverLng.isFinite ||
        (driverLat == 0 && driverLng == 0) ||
        !pickupLat.isFinite ||
        !pickupLng.isFinite ||
        (pickupLat == 0 && pickupLng == 0)) {
      return Future<String?>.value(null);
    }

    final key = _cacheKey(
      driverLat: driverLat,
      driverLng: driverLng,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
    );
    return _labelFutures.putIfAbsent(
      key,
      () => _resolveAwayLabel(
        driverLat: driverLat,
        driverLng: driverLng,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
      ),
    );
  }

  static Future<String?> _resolveAwayLabel({
    required double driverLat,
    required double driverLng,
    required double pickupLat,
    required double pickupLng,
  }) async {
    try {
      final route = await TaxiPlacesService.fetchDrivingRoute(
        LatLng(driverLat, driverLng),
        LatLng(pickupLat, pickupLng),
      );
      // خط مستقيم احتياطي — لا نعرضه كمسافة طريق.
      if (route.isApproximate) return null;
      final km = route.distanceKm;
      if (km == null || !km.isFinite || km < 0) return null;
      return formatAwayFromRoadKm(km);
    } catch (_) {
      return null;
    }
  }

  static String formatAwayFromRoadKm(double km) {
    if (!km.isFinite || km < 0) return '—';
    if (km < 0.05) return 'الزبون بجانبك تقريباً';
    if (km < 1) {
      final meters = (km * 1000).round().clamp(50, 999);
      return 'يبعد عنك $meters م (طريق)';
    }
    return 'يبعد عنك ${TaxiDistanceCalculator.formatDistanceKm(km)} (طريق)';
  }
}
