import 'dart:math' as math;

/// حاسبة المسافة بين نقطتين (Haversine formula)
class TaxiDistanceCalculator {
  static const double earthRadiusKm = 6371.0;

  /// أقل مسافة مسموحة لرحلة بوجهة (100 متر).
  static const double minTripDistanceKm = 0.1;

  /// هل المسافة صالحة لطلب تكسي بوجهة؟
  static bool isValidTripDistance(double? distanceKm) {
    final km = distanceKm ?? 0;
    return km.isFinite && km >= minTripDistanceKm;
  }

  /// رسالة عند المسافة الصفرية أو القصيرة جداً.
  static String tooShortDistanceMessage({double? distanceKm}) {
    final km = distanceKm ?? 0;
    if (!km.isFinite || km <= 0) {
      return 'نقطة الوصول مطابقة لنقطة الانطلاق أو المسافة صفر. حدّد وجهة مختلفة.';
    }
    return 'المسافة قصيرة جداً (أقل من 100 متر). حدّد نقطة وصول أبعد.';
  }

  /// حساب المسافة بالكيلومتر بين إحداثيتين باستخدام Haversine formula
  static double calculateDistance(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    final dLat = _toRadians(lat2 - lat1);
    final dLng = _toRadians(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _toRadians(double degree) => degree * math.pi / 180;

  /// تقدير مدة القيادة عند غياب بيانات Directions (متوسط ~28 كم/س في المدينة).
  static int estimateDrivingDurationSeconds(double distanceKm) {
    if (!distanceKm.isFinite || distanceKm <= 0) return 60;
    const avgSpeedKmh = 28.0;
    return ((distanceKm / avgSpeedKmh) * 3600).ceil().clamp(60, 6 * 3600);
  }

  static String formatDrivingDurationAr(int totalSeconds) {
    final minutes = (totalSeconds / 60).ceil().clamp(1, 999);
    if (minutes == 1) return 'دقيقة واحدة';
    if (minutes == 2) return 'دقيقتان';
    if (minutes <= 10) return '$minutes دقائق';
    return '$minutes دقيقة';
  }

  /// مسافة الذهاب والعودة = ضعف مسار الذهاب. تُستخدم للعرض فقط.
  static double billedDistanceKm(double oneWayKm, {required bool isRoundTrip}) {
    if (!oneWayKm.isFinite || oneWayKm <= 0) return 0;
    return isRoundTrip ? oneWayKm * 2 : oneWayKm;
  }

  /// تنسيق المسافة بالعربية: منزلة واحدة تحت 10 كم، وبدون كسور فوقها.
  static String formatDistanceKm(double km) {
    if (!km.isFinite || km < 0) return '—';
    if (km < 10) return '${km.toStringAsFixed(1)} كم';
    return '${km.round()} كم';
  }

  /// مسافة الكابتن عن نقطة انطلاق الزبون (كم). null إن نقصت الإحداثيات.
  static double? driverToPickupKm({
    required double? driverLat,
    required double? driverLng,
    required double pickupLat,
    required double pickupLng,
  }) {
    if (driverLat == null || driverLng == null) return null;
    if (!driverLat.isFinite || !driverLng.isFinite) return null;
    if (driverLat == 0 && driverLng == 0) return null;
    if (!pickupLat.isFinite || !pickupLng.isFinite) return null;
    if (pickupLat == 0 && pickupLng == 0) return null;
    final km = calculateDistance(driverLat, driverLng, pickupLat, pickupLng);
    if (!km.isFinite || km < 0) return null;
    return km;
  }

  /// مسافة جوية فقط — للفلاتر الداخلية. لعرض الكابتن استخدم
  /// [TaxiDriverPickupRoadDistance.awayLabel] (مسافة طريق).
  static String? formatDriverToPickupAwayAr({
    required double? driverLat,
    required double? driverLng,
    required double pickupLat,
    required double pickupLng,
  }) {
    final km = driverToPickupKm(
      driverLat: driverLat,
      driverLng: driverLng,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
    );
    if (km == null) return null;
    if (km < 0.05) return 'الزبون بجانبك تقريباً';
    if (km < 1) {
      final meters = (km * 1000).round().clamp(50, 999);
      return 'يبعد عنك $meters م';
    }
    return 'يبعد عنك ${formatDistanceKm(km)}';
  }
}
