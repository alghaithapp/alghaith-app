import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// مكان ضمن كتالوج التكسي (مرتبط بمنطقة خدمة).
class SuwayraPlace {
  final String name;
  final double latitude;
  final double longitude;
  final String serviceAreaId;
  final String kind;
  final bool quickPick;
  final bool enabled;
  final String? subtitle;

  const SuwayraPlace({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.serviceAreaId = 'suwayra',
    this.kind = 'poi',
    this.quickPick = false,
    this.enabled = true,
    this.subtitle,
  });

  LatLng get latlng => LatLng(latitude, longitude);

  double distanceKm(LatLng from) {
    const r = 6371.0;
    final dLat = (latitude - from.latitude) * math.pi / 180;
    final dLon = (longitude - from.longitude) * math.pi / 180;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(from.latitude * math.pi / 180) *
            math.cos(latitude * math.pi / 180) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}

/// نتيجة بحث مع مصدر المكان.
class PlaceSearchHit {
  final SuwayraPlace place;
  final String source;

  const PlaceSearchHit({
    required this.place,
    required this.source,
  });
}
