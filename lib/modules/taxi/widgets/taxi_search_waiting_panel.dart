import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../utils/extensions.dart';
import '../models/taxi_request.dart';
import '../utils/expanding_search_radius.dart';
import 'taxi_search_radar.dart';

/// محتوى ورقة «جار البحث عن كابتن» — مضغوط بدون تمرير.
class TaxiSearchWaitingPanel extends StatelessWidget {
  const TaxiSearchWaitingPanel({
    super.key,
    required this.headline,
    required this.subtitle,
    required this.fare,
    required this.bumpCount,
    required this.bumpStep,
    required this.nearbyCounts,
    required this.secondsLeft,
    required this.searchTimeoutSeconds,
    required this.progressColor,
    required this.timerLabel,
    required this.pickup,
    required this.dropoff,
    required this.isOpenTrip,
    this.tripLabel,
    this.typeLabel,
    this.kmLabel,
    this.createdAt,
    this.taxiType,
  });

  final String headline;
  final String subtitle;
  final int fare;
  final int bumpCount;
  final int bumpStep;
  final Map<int, int> nearbyCounts;
  final int secondsLeft;
  final int searchTimeoutSeconds;
  final Color progressColor;
  final String timerLabel;
  final String pickup;
  final String dropoff;
  final bool isOpenTrip;
  final String? tripLabel;
  final String? typeLabel;
  final String? kmLabel;
  final DateTime? createdAt;
  final TaxiType? taxiType;

  double get _searchProgress {
    if (searchTimeoutSeconds <= 0) return 0;
    final elapsed = searchTimeoutSeconds - secondsLeft;
    return (elapsed / searchTimeoutSeconds).clamp(0.0, 1.0);
  }

  double? get _currentRadiusKm {
    if (taxiType == null || !ExpandingSearchRadius.appliesToTaxiType(taxiType!)) {
      return null;
    }
    return ExpandingSearchRadius.radiusKm(createdAt);
  }

  @override
  Widget build(BuildContext context) {
    final radius = _currentRadiusKm;
    final nearbyCount =
        nearbyCounts[(radius ?? ExpandingSearchRadius.maxRadiusKm).round()] ?? -1;
    final metaLine = <String>[
      if (tripLabel != null && typeLabel != null) '$tripLabel · $typeLabel',
      if (kmLabel != null) kmLabel!,
      'الوقت $timerLabel',
      if (radius != null) 'نطاق ${radius.toStringAsFixed(0)} كم',
    ].join('  ·  ');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFD0D5DD),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                AppColors.primary.withValues(alpha: 0.08),
                AppColors.accent.withValues(alpha: 0.06),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.12)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            headline,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: AppColors.primaryDark,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: progressColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            timerLabel,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: Text(
                        subtitle,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      nearbyCount > 0
                          ? 'تم العثور على $nearbyCount كابتن قريب'
                          : nearbyCount == 0
                              ? 'لا يوجد كابتن متاح ضمن النطاق الحالي'
                              : 'جارٍ البحث عن كباتن متاحين',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: nearbyCount > 0
                            ? AppColors.success
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const TaxiSearchRadar(size: 96),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: _searchProgress,
            minHeight: 5,
            backgroundColor: const Color(0xFFE4EAEC),
            color: progressColor,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الأجرة التقديرية',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      fare > 0 ? fare.toLocaleString() : '—',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: bumpCount > 0
                            ? AppColors.accentDark
                            : AppColors.primary,
                        height: 1,
                      ),
                    ),
                    if (fare > 0) ...[
                      const SizedBox(width: 4),
                      const Text(
                        'د.ع',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (bumpCount > 0) ...[
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'مستعجل +${(bumpCount * bumpStep).toLocaleString()}',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accentDark,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (metaLine.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            metaLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        if (pickup.isNotEmpty || dropoff.isNotEmpty || isOpenTrip) ...[
          const SizedBox(height: 8),
          _CompactRouteCard(
            pickup: pickup.isEmpty ? 'موقع الانطلاق' : pickup,
            dropoff: dropoff.isEmpty ? 'الوجهة' : dropoff,
            isOpen: isOpenTrip,
          ),
        ],
      ],
    );
  }
}

class _CompactRouteCard extends StatelessWidget {
  const _CompactRouteCard({
    required this.pickup,
    required this.dropoff,
    required this.isOpen,
  });

  final String pickup;
  final String dropoff;
  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.scaffold,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE4EAEC)),
      ),
      child: Column(
        children: [
          _RouteLine(
            label: 'من',
            place: pickup,
            color: AppColors.primary,
          ),
          if (!isOpen) ...[
            const SizedBox(height: 4),
            _RouteLine(
              label: 'إلى',
              place: dropoff,
              color: AppColors.accent,
            ),
          ],
        ],
      ),
    );
  }
}

class _RouteLine extends StatelessWidget {
  const _RouteLine({
    required this.label,
    required this.place,
    required this.color,
  });

  final String label;
  final String place;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          '$label · ',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
        Expanded(
          child: Text(
            place,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
