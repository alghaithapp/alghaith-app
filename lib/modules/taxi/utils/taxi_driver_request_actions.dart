import 'dart:async';

import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import 'package:provider/provider.dart';

import '../../driver/providers/driver_provider_context.dart';
import '../../../utils/driver_profile_fields.dart';
import '../models/taxi_request.dart';
import '../providers/taxi_provider.dart';
import '../screens/driver/driver_trip_screen.dart';

Future<bool> handleDriverAcceptRequest(
  BuildContext context,
  TaxiRequest request, {
  /// عند القبول من نافذة التنبيه بملء الشاشة: false — تُغلق النافذة أولاً ثم تُفتح الرحلة.
  bool navigateToTrip = true,
}) async {
  final taxi = context.read<TaxiProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final profile = context.driverProvider.driverProfile ?? const {};
  if (DriverProfileFields.profileImage(profile).isEmpty) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'يجب رفع صورتك الشخصية في ملف الكابتن قبل قبول الرحلات.',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
        backgroundColor: AppColors.accent,
      ),
    );
    return false;
  }

  final plate = DriverProfileFields.plate(profile).isNotEmpty
      ? DriverProfileFields.plate(profile)
      : (profile['plateNumber'] as String?)?.trim() ?? '';

  // التحديث التفاؤلي يحدث قبل أول await داخل acceptRequest.
  final ok = await taxi.acceptRequest(
    request.id,
    requestSnapshot: request,
    driverName: DriverProfileFields.name(profile),
    vehicleModel: DriverProfileFields.vehicle(profile),
    plateNumber: plate,
    driverPhoto: DriverProfileFields.profileImage(profile),
    carImage: DriverProfileFields.carImage(profile),
  );

  if (ok) {
    unawaited(taxi.refreshDriverTaxiRequests());
    final confirming = taxi.isBackendActionPending(request.id);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          confirming
              ? 'جاري تأكيد القبول… الاتصال ضعيف'
              : 'تم قبول الطلب بنجاح',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        backgroundColor: confirming ? AppColors.accent : Colors.green,
      ),
    );
    if (navigateToTrip && context.mounted) {
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const DriverTripScreen()),
        ),
      );
    }
  } else {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          taxi.error ?? 'تعذر قبول الطلب',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        backgroundColor: Colors.red,
      ),
    );
  }

  return ok;
}

Future<bool> handleDriverRejectRequest(
  BuildContext context,
  TaxiRequest request,
) async {
  final taxi = context.read<TaxiProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final ok = await taxi.rejectRequest(request.id);

  if (!ok) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          taxi.error ?? 'تعذر رفض الطلب',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        backgroundColor: Colors.red,
      ),
    );
  }

  return ok;
}
