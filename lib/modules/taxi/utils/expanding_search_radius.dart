import '../../../../services/feature_config.dart';
import '../utils/taxi_distance_calculator.dart';
import '../models/taxi_request.dart';

/// بحث متوسّع: 2 كم أول 15 ثانية ثم +2 كم كل 15 ثانية — حتى 10 كم.
class ExpandingSearchRadius {
  ExpandingSearchRadius._();

  static bool get enabled => FeatureConfig().expandingTaxiSearchEnabled;

  static const int waveMs = 15000;
  static const int maxWaves = 10;
  static const double startKm = 2;
  static const double stepKm = 2;
  static const double maxRadiusKm = 10;
  static const double epsilonKm = 0.05;

  static bool appliesToTaxiType(TaxiType type) {
    if (!enabled) return false;
    return type == TaxiType.economic ||
        type == TaxiType.sixSeater ||
        type == TaxiType.starx11;
  }

  static int waveIndex(DateTime? createdAt, {DateTime? now}) {
    final origin = createdAt ?? (now ?? DateTime.now());
    final elapsed = (now ?? DateTime.now()).difference(origin).inMilliseconds;
    if (elapsed <= 0) return 0;
    final raw = elapsed ~/ waveMs;
    if (raw >= maxWaves) return maxWaves - 1;
    return raw;
  }

  static double radiusKm(DateTime? createdAt, {DateTime? now}) {
    final radius = startKm + waveIndex(createdAt, now: now) * stepKm;
    return radius > maxRadiusKm ? maxRadiusKm : radius;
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
