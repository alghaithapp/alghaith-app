import 'package:latlong2/latlong.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alghaith_app/modules/taxi/utils/taxi_map_route_utils.dart';

void main() {
  group('TaxiMapRouteUtils', () {
    test('closestPointOnRoute projects onto segment', () {
      final route = [
        const LatLng(33.0, 44.0),
        const LatLng(33.01, 44.01),
      ];
      const point = LatLng(33.005, 44.004);
      final snapped = TaxiMapRouteUtils.closestPointOnRoute(point, route);
      expect(snapped.latitude, closeTo(33.005, 0.002));
      expect(snapped.longitude, closeTo(44.005, 0.002));
    });

    test('headingOnRoute follows polyline bearing', () {
      final route = [
        const LatLng(33.0, 44.0),
        const LatLng(33.01, 44.0),
      ];
      final heading = TaxiMapRouteUtils.headingOnRoute(route.first, route);
      expect(heading, closeTo(0, 1));
    });

    test('snapDriverToRoute keeps gps when far from route', () {
      final route = [
        const LatLng(33.0, 44.0),
        const LatLng(33.01, 44.0),
      ];
      const far = LatLng(33.5, 44.5);
      final out = TaxiMapRouteUtils.snapDriverToRoute(far, route, maxSnapKm: 0.05);
      expect(out.latitude, far.latitude);
      expect(out.longitude, far.longitude);
    });
  });
}
