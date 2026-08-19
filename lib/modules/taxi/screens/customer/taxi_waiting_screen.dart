import 'package:flutter/material.dart';

import '../../models/taxi_trip_create_params.dart';
import 'taxi_live_tracking_screen.dart';

export '../../models/taxi_trip_create_params.dart';

/// مدخل انتظار الكابتن — نفس شاشة الرحلة الموحدة (انتظار ثم تتبع).
class TaxiWaitingScreen extends StatelessWidget {
  final TaxiTripCreateParams? createParams;
  final bool resumeExisting;
  final bool transferred;

  const TaxiWaitingScreen({
    super.key,
    this.createParams,
    this.resumeExisting = false,
    this.transferred = false,
  });

  @override
  Widget build(BuildContext context) {
    return TaxiLiveTrackingScreen(
      createParams: createParams,
      resumeExisting: resumeExisting,
      transferred: transferred,
    );
  }
}
