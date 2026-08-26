import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// أدوات مساعدة لعرض الكابتن على مسار القيادة الحقيقي.
class TaxiMapRouteUtils {
  static const _distance = Distance();

  /// أقرب نقطة على polyline (بالكيلومترات).
  static LatLng closestPointOnRoute(LatLng point, List<LatLng> route) {
    if (route.isEmpty) return point;
    if (route.length == 1) return route.first;

    var best = route.first;
    var bestDist = double.infinity;

    for (var i = 0; i < route.length - 1; i++) {
      final projected = _projectOnSegment(point, route[i], route[i + 1]);
      final d = _distance.as(LengthUnit.Kilometer, point, projected);
      if (d < bestDist) {
        bestDist = d;
        best = projected;
      }
    }
    return best;
  }

  /// إذا كان GPS قريباً من المسار (< [maxSnapKm]) نُثبت العرض على الطريق.
  static LatLng snapDriverToRoute(
    LatLng gps,
    List<LatLng>? route, {
    double maxSnapKm = 0.12,
  }) {
    if (route == null || route.length < 2) return gps;
    final snapped = closestPointOnRoute(gps, route);
    final offRoute = _distance.as(LengthUnit.Kilometer, gps, snapped);
    return offRoute <= maxSnapKm ? snapped : gps;
  }

  /// اتجاه الحركة على المسار (بالدرجات، من الشمال clockwise).
  static double headingOnRoute(LatLng point, List<LatLng>? route) {
    if (route == null || route.length < 2) return 0;

    var bestIdx = 0;
    var bestDist = double.infinity;
    for (var i = 0; i < route.length - 1; i++) {
      final projected = _projectOnSegment(point, route[i], route[i + 1]);
      final d = _distance.as(LengthUnit.Kilometer, point, projected);
      if (d < bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }
    return bearingDegrees(route[bestIdx], route[bestIdx + 1]);
  }

  static double bearingDegrees(LatLng from, LatLng to) {
    const deg2rad = 0.0174532925;
    const rad2deg = 57.295779513;
    final dLng = (to.longitude - from.longitude) * deg2rad;
    final lat1 = from.latitude * deg2rad;
    final lat2 = to.latitude * deg2rad;
    final y = math.sin(dLng) * math.cos(lat2);
    final x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    return math.atan2(y, x) * rad2deg;
  }

  static LatLng lerp(LatLng from, LatLng to, double t) {
    final clamped = t.clamp(0.0, 1.0);
    return LatLng(
      from.latitude + (to.latitude - from.latitude) * clamped,
      from.longitude + (to.longitude - from.longitude) * clamped,
    );
  }

  static LatLng _projectOnSegment(LatLng p, LatLng a, LatLng b) {
    final ax = a.longitude;
    final ay = a.latitude;
    final bx = b.longitude;
    final by = b.latitude;
    final px = p.longitude;
    final py = p.latitude;

    final dx = bx - ax;
    final dy = by - ay;
    if (dx == 0 && dy == 0) return a;

    final t = ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy);
    final clamped = t.clamp(0.0, 1.0);
    return LatLng(ay + dy * clamped, ax + dx * clamped);
  }
}
