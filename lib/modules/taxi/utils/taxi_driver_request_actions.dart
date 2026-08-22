import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../driver/providers/driver_provider_context.dart';
import '../../../utils/driver_profile_fields.dart';
import '../models/taxi_request.dart';
import '../providers/taxi_provider.dart';
import '../screens/driver/driver_trip_screen.dart';

Future<bool> handleDriverAcceptRequest(
  BuildContext context,
  TaxiRequest request,
) async {
  final taxi = context.read<TaxiProvider>();
  final profile = context.driverProvider.driverProfile ?? const {};
  if (DriverProfileFields.profileImage(profile).isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'يجب رفع صورتك الشخصية في ملف الكابتن قبل قبول الرحلات.',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
        backgroundColor: Colors.orange,
      ),
    );
    return false;
  }

  final plate = DriverProfileFields.plate(profile).isNotEmpty
      ? DriverProfileFields.plate(profile)
      : (profile['plateNumber'] as String?)?.trim() ?? '';

  final ok = await taxi.acceptRequest(
    request.id,
    driverName: DriverProfileFields.name(profile),
    vehicleModel: DriverProfileFields.vehicle(profile),
    plateNumber: plate,
    driverPhoto: DriverProfileFields.profileImage(profile),
    carImage: DriverProfileFields.carImage(profile),
  );

  if (!context.mounted) return ok;

  if (ok) {
    await taxi.refreshDriverTaxiRequests();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم قبول الطلب بنجاح',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: Colors.green,
        ),
      );
      // انتقل تلقائياً لشاشة الرحلة النشطة — لا تنتظر إغلاقها (كان يبقي رنين التنبيه).
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const DriverTripScreen()),
        ),
      );
    }
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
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
  final ok = await taxi.rejectRequest(request.id);

  if (!context.mounted) return ok;

  if (!ok) {
    ScaffoldMessenger.of(context).showSnackBar(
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
