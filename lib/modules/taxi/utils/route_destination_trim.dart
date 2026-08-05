import 'package:latlong2/latlong.dart';

import 'taxi_distance_calculator.dart';

/// عند الاقتراب من الوجهة على الجانب الآخر من الشارع قد يُطيل الموجّه المسار
/// لاستدارة قانونية. نقطع الذيل الطويل ونُنهي عند أقرب نقطة منطقية للوجهة.
const double routeNearDestinationTrimMeters = 350;

/// لا نقص إلا إذا وفّرنا على الأقل هذه المسافة من ذيل الاستدارة.
const double routeUTurnMinSavingsMeters = 150;

/// أقصى طول للوصلة المستقيمة بين نقطة القطع والوجهة — يمنع رسم خط يقطع الأبنية.
const double routeMaxStraightTailMeters = 60;

class RouteDestinationTrimResult {
  final List<LatLng> points;
  final double distanceMeters;
  final int? durationSeconds;
  final bool trimmed;

  const RouteDestinationTrimResult({
    required this.points,
    required this.distanceMeters,
    this.durationSeconds,
    this.trimmed = false,
  });
}

RouteDestinationTrimResult trimRouteNearDestination({
  required List<LatLng> points,
  required LatLng destination,
  double thresholdMeters = routeNearDestinationTrimMeters,
  double? distanceMeters,
  int? durationSeconds,
}) {
  if (points.length < 2) {
    final meters = distanceMeters ?? 0;
    return RouteDestinationTrimResult(
      points: points,
      distanceMeters: meters,
      durationSeconds: durationSeconds,
    );
  }

  final originalDistance = (distanceMeters != null && distanceMeters > 0)
      ? distanceMeters
      : _distanceAlongPolyline(points);

  final cut = _findBestCutNearDestination(
    points,
    destination,
    thresholdMeters,
  );
  if (cut == null) {
    return RouteDestinationTrimResult(
      points: points,
      distanceMeters: originalDistance,
      durationSeconds: durationSeconds,
    );
  }

  final savings = originalDistance - cut.trimmedDistance;
  if (savings < routeUTurnMinSavingsMeters) {
    return RouteDestinationTrimResult(
      points: points,
      distanceMeters: originalDistance,
      durationSeconds: durationSeconds,
    );
  }

  final trimmedPoints = <LatLng>[
    ...points.sublist(0, cut.cutIndex + 1),
    if (_distanceMeters(points[cut.cutIndex], cut.cutPoint) > 1) cut.cutPoint,
    destination,
  ];

  int? trimmedDuration = durationSeconds;
  if (durationSeconds != null && originalDistance > 0) {
    final ratio = (cut.trimmedDistance / originalDistance).clamp(0.0, 1.0);
    trimmedDuration =
        (durationSeconds * ratio).round().clamp(30, durationSeconds);
  }

  return RouteDestinationTrimResult(
    points: trimmedPoints,
    distanceMeters: cut.trimmedDistance,
    durationSeconds: trimmedDuration,
    trimmed: true,
  );
}

class _RouteCut {
  final LatLng cutPoint;
  final double trimmedDistance;
  final int cutIndex;

  const _RouteCut({
    required this.cutPoint,
    required this.trimmedDistance,
    required this.cutIndex,
  });
}

/// يختار نقطة القطع التي تُقلّل (المسافة على المسار + المسافة المباشرة للوجهة)
/// ضمن عتبة القرب — هذا يقطع حلقات الاستدارة الطويلة عند الوجهة.
_RouteCut? _findBestCutNearDestination(
  List<LatLng> points,
  LatLng destination,
  double thresholdMeters,
) {
  var accumulatedMeters = 0.0;
  _RouteCut? best;
  var bestCost = double.infinity;

  void consider(LatLng sample, int cutIndex, double alongMeters) {
    final toDest = _distanceMeters(sample, destination);
    if (toDest > thresholdMeters || toDest > routeMaxStraightTailMeters) return;
    final cost = alongMeters + toDest;
    if (cost >= bestCost) return;
    bestCost = cost;
    best = _RouteCut(
      cutPoint: sample,
      trimmedDistance: alongMeters + toDest,
      cutIndex: cutIndex,
    );
  }

  for (var i = 0; i < points.length; i++) {
    final point = points[i];
    consider(point, i, accumulatedMeters);

    if (i >= points.length - 1) continue;

    final next = points[i + 1];
    final segmentMeters = _distanceMeters(point, next);
    if (segmentMeters <= 0) continue;

    final steps = (segmentMeters / 8).ceil().clamp(12, 80);
    for (var step = 1; step <= steps; step++) {
      final t = step / steps;
      final sample = LatLng(
        point.latitude + (next.latitude - point.latitude) * t,
        point.longitude + (next.longitude - point.longitude) * t,
      );
      consider(sample, i, accumulatedMeters + segmentMeters * t);
    }

    accumulatedMeters += segmentMeters;
  }

  return best;
}

double _distanceAlongPolyline(List<LatLng> points) {
  if (points.length < 2) return 0;
  var total = 0.0;
  for (var i = 1; i < points.length; i++) {
    total += _distanceMeters(points[i - 1], points[i]);
  }
  return total;
}

double _distanceMeters(LatLng a, LatLng b) {
  return TaxiDistanceCalculator.calculateDistance(
        a.latitude,
        a.longitude,
        b.latitude,
        b.longitude,
      ) *
      1000;
}
