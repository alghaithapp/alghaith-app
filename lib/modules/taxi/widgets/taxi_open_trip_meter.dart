import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../models/taxi_request.dart';

enum TaxiOpenTripMeterLayout { full, compact, hud }

/// عداد الرحلة المفتوحة — أجرة لحظية + مسافة بالكم + وقت بالدقيقة.
///
/// يتحرك كل ثانية مع الوقت، وتتحدث المسافة من موقع الكابتن.
class TaxiOpenTripMeter extends StatefulWidget {
  const TaxiOpenTripMeter({
    super.key,
    required this.request,
    this.compact = false,
    this.layout,
  });

  final TaxiRequest request;
  /// نسخة مختصرة داخل بطاقات السائق.
  final bool compact;
  final TaxiOpenTripMeterLayout? layout;

  @override
  State<TaxiOpenTripMeter> createState() => _TaxiOpenTripMeterState();
}

class _TaxiOpenTripMeterState extends State<TaxiOpenTripMeter> {
  Timer? _ticker;

  TaxiOpenTripMeterLayout get _layout =>
      widget.layout ??
      (widget.compact
          ? TaxiOpenTripMeterLayout.compact
          : TaxiOpenTripMeterLayout.full);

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
    final seconds = req.openTripElapsedSeconds;
    final minutes = seconds ~/ 60;
    final kmLabel = '${km.toStringAsFixed(2)} كم';
    final minutesLabel = minutes == 1 ? 'دقيقة واحدة' : '$minutes دقيقة';

    if (_layout == TaxiOpenTripMeterLayout.compact) {
      return _CompactMeter(
        fare: fare,
        kmLabel: kmLabel,
        minutesLabel: minutesLabel,
      );
    }

    if (_layout == TaxiOpenTripMeterLayout.hud) {
      return _HudMeter(
        fare: fare,
        kmLabel: kmLabel,
        minutesLabel: minutesLabel,
      );
    }

    return _FullMeter(
      fare: fare,
      kmLabel: kmLabel,
      minutesLabel: minutesLabel,
    );
  }
}

class _FareAmount extends StatelessWidget {
  const _FareAmount({required this.fare, this.fontSize = 28});

  final int fare;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: Text(
        '$fare د.ع',
        key: ValueKey(fare),
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

class _FullMeter extends StatelessWidget {
  const _FullMeter({
    required this.fare,
    required this.kmLabel,
    required this.minutesLabel,
  });

  final int fare;
  final String kmLabel;
  final String minutesLabel;

  @override
  Widget build(BuildContext context) {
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
          const Text(
            'الأجرة الحالية',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          _FareAmount(fare: fare),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _MeterStat(
                  icon: Icons.route_rounded,
                  label: 'المسافة',
                  value: kmLabel,
                ),
              ),
              Expanded(
                child: _MeterStat(
                  icon: Icons.timer_rounded,
                  label: 'الوقت',
                  value: minutesLabel,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HudMeter extends StatelessWidget {
  const _HudMeter({
    required this.fare,
    required this.kmLabel,
    required this.minutesLabel,
  });

  final int fare;
  final String kmLabel;
  final String minutesLabel;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'الأجرة الحالية',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
            _FareAmount(fare: fare, fontSize: 30),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _HudChip(
                    icon: Icons.route_rounded,
                    label: kmLabel,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _HudChip(
                    icon: Icons.timer_rounded,
                    label: minutesLabel,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HudChip extends StatelessWidget {
  const _HudChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F7F8),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: AppColors.textSecondary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactMeter extends StatelessWidget {
  const _CompactMeter({
    required this.fare,
    required this.kmLabel,
    required this.minutesLabel,
  });

  final int fare;
  final String kmLabel;
  final String minutesLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'الأجرة الحالية',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
        _FareAmount(fare: fare, fontSize: 24),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.route_rounded, size: 13, color: Colors.grey.shade500),
            const SizedBox(width: 4),
            Text(
              kmLabel,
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
              minutesLabel,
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
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
