import 'package:flutter/material.dart';

import '../utils/taxi_driver_location.dart';
import '../utils/taxi_driver_pickup_road_distance.dart';

/// يعرض مسافة الطريق بين الكابتن ونقطة انطلاق الطلب (أو لا شيء أثناء التحميل/الفشل).
class DriverToPickupAwayText extends StatelessWidget {
  const DriverToPickupAwayText({
    super.key,
    required this.pickupLat,
    required this.pickupLng,
    this.style,
    this.loadingStyle,
    this.loadingText = 'جاري حساب مسافة الطريق…',
  });

  final double pickupLat;
  final double pickupLng;
  final TextStyle? style;
  final TextStyle? loadingStyle;
  final String loadingText;

  @override
  Widget build(BuildContext context) {
    final (driverLat, driverLng) = resolveDriverMapLatLng(context);
    return FutureBuilder<String?>(
      future: TaxiDriverPickupRoadDistance.awayLabel(
        driverLat: driverLat,
        driverLng: driverLng,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Text(
            loadingText,
            style: loadingStyle ?? style,
          );
        }
        final label = snapshot.data;
        if (label == null || label.isEmpty) return const SizedBox.shrink();
        return Text(label, style: style);
      },
    );
  }
}
