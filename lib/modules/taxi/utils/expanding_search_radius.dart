import '../utils/taxi_distance_calculator.dart';
import '../models/taxi_request.dart';

/// بحث متوسّع: 1 كم أول 30 ثانية ثم +1 كم كل 30 ثانية.
class ExpandingSearchRadius {
  ExpandingSearchRadius._();

  static const int waveMs = 30000;
  static const double startKm = 1;
  static const double stepKm = 1;
  static const double epsilonKm = 0.05;

  static bool appliesToTaxiType(TaxiType type) {
    return type == TaxiType.economic || type == TaxiType.starx11;
  }

  static int waveIndex(DateTime? createdAt, {DateTime? now}) {
    final origin = createdAt ?? (now ?? DateTime.now());
    final elapsed = (now ?? DateTime.now()).difference(origin).inMilliseconds;
    if (elapsed <= 0) return 0;
    return elapsed ~/ waveMs;
  }

  static double radiusKm(DateTime? createdAt, {DateTime? now}) {
    return startKm + waveIndex(createdAt, now: now) * stepKm;
  }

  static bool isDriverWithinRadius({
    required double driverLat,
    required double driverLng,
    required double pickupLat,
    required double pickupLng,
    DateTime? createdAt,
    double? snapshotRadiusKm,
    DateTime? now,
  }) {
    if (pickupLat.abs() < 0.0001 || pickupLng.abs() < 0.0001) {
      return true;
    }
    if (driverLat.abs() < 0.0001 || driverLng.abs() < 0.0001) {
      return false;
    }
    final limit = (snapshotRadiusKm != null && snapshotRadiusKm > 0)
        ? snapshotRadiusKm
        : radiusKm(createdAt, now: now);
    final distance = TaxiDistanceCalculator.calculateDistance(
      driverLat,
      driverLng,
      pickupLat,
      pickupLng,
    );
    return distance <= limit + epsilonKm;
  }
}
