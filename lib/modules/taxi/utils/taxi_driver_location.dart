import 'package:flutter/widgets.dart';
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
