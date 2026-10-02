import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/taxi_provider.dart';
import '../utils/taxi_driver_location.dart';
import '../utils/taxi_driver_pickup_road_distance.dart';

/// يعرض مسافة الطريق بين الكابتن ونقطة انطلاق الطلب (أو لا شيء أثناء التحميل/الفشل).
class DriverToPickupAwayText extends StatefulWidget {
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
  State<DriverToPickupAwayText> createState() => _DriverToPickupAwayTextState();
}

class _DriverToPickupAwayTextState extends State<DriverToPickupAwayText> {
  Future<String?>? _future;
  String _coordsKey = '';

  String _keyFor(double? lat, double? lng) =>
      '${lat?.toStringAsFixed(4)}|${lng?.toStringAsFixed(4)}'
      '|${widget.pickupLat}|${widget.pickupLng}';

  Future<String?> _resolve() async {
    // قراءة GPS طازجة أولاً — موقع الاستطلاع/الملف قد يكون قديماً.
    final (driverLat, driverLng) = await resolveBestDriverLatLng(context);
    return TaxiDriverPickupRoadDistance.awayLabel(
      driverLat: driverLat,
      driverLng: driverLng,
      pickupLat: widget.pickupLat,
      pickupLng: widget.pickupLng,
    );
  }

  @override
  Widget build(BuildContext context) {
    final taxi = context.watch<TaxiProvider>();
    final key = _keyFor(taxi.incomingPollLat, taxi.incomingPollLng);
    if (key != _coordsKey) {
      _coordsKey = key;
      _future = _resolve();
    }
    return FutureBuilder<String?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Text(
            widget.loadingText,
            style: widget.loadingStyle ?? widget.style,
          );
        }
        final label = snapshot.data;
        if (label == null || label.isEmpty) return const SizedBox.shrink();
        return Text(label, style: widget.style);
      },
    );
  }
}
