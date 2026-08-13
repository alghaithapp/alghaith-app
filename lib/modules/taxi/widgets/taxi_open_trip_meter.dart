import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../models/taxi_request.dart';

/// عداد الرحلة المفتوحة — يعرض الأجرة اللحظية والمسافة والوقت.
///
/// يتحرك كل ثانية (الوقت) ويقرأ المسافة من آخر تحديث للخادم.
class TaxiOpenTripMeter extends StatefulWidget {
  const TaxiOpenTripMeter({
    super.key,
    required this.request,
    this.compact = false,
  });

  final TaxiRequest request;
  /// نسخة مختصرة داخل بطاقات السائق (بدون خطوة "المسافة والوقت" منفصلة).
  final bool compact;

  @override
  State<TaxiOpenTripMeter> createState() => _TaxiOpenTripMeterState();
}

class _TaxiOpenTripMeterState extends State<TaxiOpenTripMeter> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.request;
    final fare = req.openTripFareNow;
    final km = req.tripDistanceKm;
    final minutes = req.openTripMinutes;

    final fareText = Text(
      '$fare د.ع',
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 26,
        fontWeight: FontWeight.w900,
        color: AppColors.primary,
      ),
    );

    if (widget.compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'عداد الرحلة',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          fareText,
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.route_rounded, size: 13, color: Colors.grey.shade500),
              const SizedBox(width: 4),
              Text(
                '${km.toStringAsFixed(1)} كم',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(width: 12),
              Icon(Icons.timer_rounded, size: 13, color: Colors.grey.shade500),
              const SizedBox(width: 4),
              Text(
                '${minutes.toString().padLeft(2, '0')}:00 دقيقة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.speed_rounded, color: AppColors.primary, size: 18),
              SizedBox(width: 6),
              Text(
                'العداد الحالي',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          fareText,
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _MeterStat(
                icon: Icons.route_rounded,
                label: 'المسافة',
                value: '${km.toStringAsFixed(1)} كم',
              ),
              _MeterStat(
                icon: Icons.timer_rounded,
                label: 'الوقت',
                value: '${minutes.toString().padLeft(2, '0')} دقيقة',
              ),
              _MeterStat(
                icon: Icons.info_outline_rounded,
                label: 'التسعير',
                value: '+${req.openTripPerKm}/كم · +${req.openTripPerMin}/دقيقة',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MeterStat extends StatelessWidget {
  const _MeterStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
