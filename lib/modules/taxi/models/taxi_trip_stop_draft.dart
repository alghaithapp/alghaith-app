import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// مسودة نقطة توقف وسيطة في الرحلة.
class TaxiTripStopDraft {
  final TextEditingController controller = TextEditingController();
  LatLng? coord;

  void dispose() {
    controller.dispose();
  }
}
