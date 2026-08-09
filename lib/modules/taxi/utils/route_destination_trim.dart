import 'package:latlong2/latlong.dart';

import 'taxi_distance_calculator.dart';

/// عند الاقتراب من الوجهة/الانطلاق على الجانب الآخر من الشارع قد يُطيل الموجّه
/// المسار لاستدارة قانونية بعيدة. نقصّ الذيل الطويل ونُنهي عند أقرب نقطة منطقية.
const double routeNearEndpointTrimMeters = 450;

/// لا نقص إلا إذا وفّرنا على الأقل هذه المسافة من ذيل الاستدارة.
const double routeUTurnMinSavingsMeters = 120;

/// أقصى طول للوصلة المستقيمة بين نقطة القطع والنقطة الهدف.
/// رُفع من 60→180م ليشمل الشوارع المزدوجة/الجزر الوسطية الشائعة في المناطق المسجّلة.
const double routeMaxStraightTailMeters = 180;

@Deprecated('Use routeNearEndpointTrimMeters')
const double routeNearDestinationTrimMeters = routeNearEndpointTrimMeters;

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
  double thresholdMeters = routeNearEndpointTrimMeters,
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

  final cut = _findBestCutNearEndpoint(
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

/// يقصّ استدارات بعيدة عند الانطلاق والوجهة معاً (مشكلة الأماكن المسجّلة).
RouteDestinationTrimResult trimRouteNearEndpoints({
  required List<LatLng> points,
  required LatLng origin,
  required LatLng destination,
  double thresholdMeters = routeNearEndpointTrimMeters,
  double? distanceMeters,
  int? durationSeconds,
}) {
  final afterDropoff = trimRouteNearDestination(
    points: points,
    destination: destination,
    thresholdMeters: thresholdMeters,
    distanceMeters: distanceMeters,
    durationSeconds: durationSeconds,
  );

  if (afterDropoff.points.length < 2) return afterDropoff;

  final reversed = afterDropoff.points.reversed.toList();
  final afterPickup = trimRouteNearDestination(
    points: reversed,
    destination: origin,
    thresholdMeters: thresholdMeters,
    distanceMeters: afterDropoff.distanceMeters,
    durationSeconds: afterDropoff.durationSeconds,
  );

  return RouteDestinationTrimResult(
    points: afterPickup.points.reversed.toList(),
    distanceMeters: afterPickup.distanceMeters,
    durationSeconds: afterPickup.durationSeconds,
    trimmed: afterDropoff.trimmed || afterPickup.trimmed,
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

_RouteCut? _findBestCutNearEndpoint(
  List<LatLng> points,
  LatLng endpoint,
  double thresholdMeters,
) {
  var accumulatedMeters = 0.0;
  _RouteCut? best;
  var bestCost = double.infinity;

  void consider(LatLng sample, int cutIndex, double alongMeters) {
    final toEnd = _distanceMeters(sample, endpoint);
    if (toEnd > thresholdMeters || toEnd > routeMaxStraightTailMeters) return;
    final cost = alongMeters + toEnd;
    if (cost >= bestCost) return;
    bestCost = cost;
    best = _RouteCut(
      cutPoint: sample,
      trimmedDistance: alongMeters + toEnd,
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
