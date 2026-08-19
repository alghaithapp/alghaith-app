import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../providers/taxi_provider.dart';
import '../../models/taxi_request.dart';

/// شاشة أرباح السائق — بطاقة اليوم + فترات + آخر الرحلات.
class DriverEarningsScreen extends StatelessWidget {
  const DriverEarningsScreen({super.key});

  static bool _isToday(DateTime dt) {
    final now = DateTime.now();
    final local = dt.toLocal();
    return local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
  }

  static String _whenLabel(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final t =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    if (day == today) return 'اليوم · $t';
    if (day == today.subtract(const Duration(days: 1))) return 'أمس · $t';
    final d =
        '${local.year}/${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')}';
    return '$d · $t';
  }

  /// من 6 مراتب فأكثر: 100K / 1.2M — أقل من ذلك يظهر كاملاً.
  static String formatMoney(int value) {
    final abs = value.abs();
    final sign = value < 0 ? '-' : '';
    if (abs >= 1000000) {
      final m = abs / 1000000;
      final body = abs % 1000000 == 0
          ? '${m.toInt()}M'
          : '${m.toStringAsFixed(1)}M';
      return '$sign$body';
    }
    if (abs >= 100000) {
      final k = abs / 1000;
      final body = abs % 1000 == 0
          ? '${k.toInt()}K'
          : '${k.toStringAsFixed(1)}K';
      return '$sign$body';
    }
    return '$sign$abs';
  }

  static String moneyLabel(int value) => '${formatMoney(value)} د.ع';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TaxiProvider>();
    final completedTrips = provider.completedTrips;
    final todayEarnings = provider.todayEarnings;
    final weeklyEarnings = provider.weeklyEarnings;
    final monthlyEarnings = provider.monthlyEarnings;
    final totalEarnings = provider.totalEarnings;
    final todayTripsCount = completedTrips
        .where((r) => r.completedAt != null && _isToday(r.completedAt!))
        .length;
    final totalFare = completedTrips.fold<int>(0, (sum, t) => sum + t.fare);
    final avgFare =
        completedTrips.isEmpty ? 0 : (totalFare / completedTrips.length).round();
    final recent = completedTrips.take(5).toList();

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        title: const Text(
          'الأرباح',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _TodayHeroCard(
            amountLabel: moneyLabel(todayEarnings),
            tripsToday: todayTripsCount,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _PeriodStatCard(
                  label: 'الأسبوع',
                  value: moneyLabel(weeklyEarnings),
                  icon: Icons.calendar_view_week_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PeriodStatCard(
                  label: 'الشهر',
                  value: moneyLabel(monthlyEarnings),
                  icon: Icons.calendar_month_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PeriodStatCard(
                  label: 'الإجمالي',
                  value: moneyLabel(totalEarnings),
                  icon: Icons.account_balance_wallet_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SummaryCard(
            completedCount: completedTrips.length,
            avgFareLabel: moneyLabel(avgFare),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'آخر الرحلات المكتملة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (completedTrips.isNotEmpty)
                TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _AllCompletedEarningsScreen(
                          trips: completedTrips,
                        ),
                      ),
                    );
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'عرض الكل',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (recent.isEmpty)
            const _EmptyEarningsState()
          else
            ...recent.map(
              (trip) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _EarningsTripTile(
                  trip: trip,
                  whenLabel: _whenLabel(trip.completedAt ?? trip.createdAt),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TodayHeroCard extends StatelessWidget {
  final String amountLabel;
  final int tripsToday;

  const _TodayHeroCard({
    required this.amountLabel,
    required this.tripsToday,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.account_balance_wallet_rounded,
              color: AppColors.accent,
              size: 24,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'أرباح اليوم',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            amountLabel,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 34,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.local_taxi_rounded,
                    size: 16, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  '$tripsToday رحلات اليوم',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PeriodStatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _PeriodStatCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
              Icon(icon, size: 15, color: AppColors.primary.withValues(alpha: 0.55)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: AppColors.primary,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final int completedCount;
  final String avgFareLabel;

  const _SummaryCard({
    required this.completedCount,
    required this.avgFareLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'رحلات مكتملة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$completedCount',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
          Container(width: 1, height: 44, color: const Color(0xFFEEF2F4)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'متوسط الأجرة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  avgFareLabel,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: AppColors.accent,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EarningsTripTile extends StatelessWidget {
  final TaxiRequest trip;
  final String whenLabel;

  const _EarningsTripTile({
    required this.trip,
    required this.whenLabel,
  });

  @override
  Widget build(BuildContext context) {
    final name = trip.customerNameAr.trim().isNotEmpty
        ? trip.customerNameAr.trim()
        : 'زبون';
    final distance =
        trip.billedDistanceKm > 0 ? '${trip.billedDistanceKm.toStringAsFixed(1)} كم' : null;
    final subtitle = [
      name,
      if (distance != null) distance,
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.local_taxi_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trip.requestNumber.isNotEmpty ? trip.requestNumber : 'TX',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                DriverEarningsScreen.moneyLabel(trip.fare),
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: AppColors.primary,
                ),
              ),
              if (whenLabel.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  whenLabel,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade500,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyEarningsState extends StatelessWidget {
  const _EmptyEarningsState();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EEF0)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.local_taxi_rounded,
            size: 48,
            color: AppColors.accent.withValues(alpha: 0.85),
          ),
          const SizedBox(height: 12),
          const Text(
            'لا توجد رحلات مكتملة بعد',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Colors.black54,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'عند إتمام رحلاتك ستظهر هنا مع تفاصيل الأرباح',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}

class _AllCompletedEarningsScreen extends StatelessWidget {
  final List<TaxiRequest> trips;

  const _AllCompletedEarningsScreen({required this.trips});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        title: const Text(
          'الرحلات المكتملة',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        itemCount: trips.length,
        itemBuilder: (context, i) {
          final trip = trips[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _EarningsTripTile(
              trip: trip,
              whenLabel: DriverEarningsScreen._whenLabel(
                trip.completedAt ?? trip.createdAt,
              ),
            ),
          );
        },
      ),
    );
  }
}
