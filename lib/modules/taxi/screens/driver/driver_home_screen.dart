import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:latlong2/latlong.dart' as latlong2;

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/taxi_design_system.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../../driver/providers/driver_provider_context.dart';
import '../../../../widgets/app_image.dart';
import '../../models/taxi_request.dart';
import '../../providers/taxi_provider.dart';
import '../../services/driver_presence_service.dart';
import '../../utils/driver_readiness.dart';
import '../../utils/taxi_distance_calculator.dart';
import '../../utils/taxi_driver_request_actions.dart';
import '../../utils/taxi_labels.dart';
import '../../utils/taxi_round_trip_wait_options.dart';
import '../../utils/taxi_stop_wait_options.dart';
import '../../widgets/driver_to_pickup_away_text.dart';
import '../../widgets/taxi_admin_request_badge.dart';
import '../../widgets/taxi_map_widget.dart';
import '../../widgets/taxi_party_avatar.dart';
import '../../widgets/taxi_trip_kind_badge.dart';
import 'driver_earnings_screen.dart';
import 'driver_trip_screen.dart';

/// الشاشة الرئيسية للسائق — خريطة + حالة الاتصال + إحصائيات + طلب وارد.
class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({super.key});

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  bool _isAccepting = false;
  bool _isRejecting = false;

  @override
  void initState() {
    super.initState();
    // التاريخ يُحمَّل مسبقاً من DriverShell — لا نعيد الطلب عند كل بناء للرئيسية.
  }

  Future<void> _goOfflineManually(
    BuildContext context,
    TaxiProvider taxi,
  ) async {
    final phone = context.authProvider.authPhone?.trim() ?? '';
    if (phone.isEmpty) return;
    await DriverPresenceService.instance.stop(
      phone: phone,
      taxiProvider: taxi,
      goOffline: true,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'أنت غير متصل ولن تستقبل طلبات حتى تعود للاتصال',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
      ),
    );
  }

  Future<void> _goOnlineManually(
    BuildContext context,
    TaxiProvider taxi,
  ) async {
    final phone = context.authProvider.authPhone?.trim() ?? '';
    if (phone.isEmpty) return;
    final result = await DriverReadiness.requestGoOnline(
      driver: context.driverProvider,
      taxiProvider: taxi,
      phone: phone,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.messageAr,
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final driver = context.watchDriverProvider();
    final taxiProvider = context.watch<TaxiProvider>();
    final pendingRequests = taxiProvider.incomingRequests;
    final todayTrips = taxiProvider.requests
        .where((r) => r.isCompleted && r.completedAt != null)
        .where((r) {
          final completedAt = r.completedAt!;
          final now = DateTime.now();
          return completedAt.year == now.year &&
              completedAt.month == now.month &&
              completedAt.day == now.day;
        })
        .length;
    final todayDistance = taxiProvider.todayDistanceKm;
    final todayEarnings = taxiProvider.todayEarnings;
    final driverProfile = driver.driverProfile ?? {};
    final driverName = (driverProfile['name'] as String?)?.trim() ?? 'السائق';
    final driverRating = driver.driverRating;
    final driverRatingCount = driver.driverRatingCount;

    final activeRequest = taxiProvider.currentRequest;
    final hasActiveTrip = activeRequest != null &&
        !activeRequest.isCompleted &&
        !activeRequest.isCancelled;

    latlong2.LatLng? pickup;
    if (pendingRequests.isNotEmpty) {
      final r = pendingRequests.first;
      pickup = latlong2.LatLng(r.pickupLat, r.pickupLng);
    }

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                TaxiMapWidget(
                  pickupLocation: pickup,
                  driverLocation: null,
                  zoom: 13.0,
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                      child: Column(
                        children: [
                          _DriverHomeHeader(
                            driverName: driverName,
                            driverRating: driverRating,
                            driverRatingCount: driverRatingCount,
                            profileImage:
                                driverProfile['profileImage'] as String?,
                            isOnline: taxiProvider.isOnline,
                            offlineHint: !taxiProvider.isOnline
                                ? (taxiProvider.readinessStatus != null &&
                                        !taxiProvider
                                            .readinessStatus!.isReady
                                    ? DriverReadiness.offlineHint(
                                        taxiProvider.readinessStatus!,
                                      )
                                    : 'اضغط هنا للاتصال')
                                : null,
                            onToggleOnline: () {
                              if (taxiProvider.isOnline) {
                                _goOfflineManually(context, taxiProvider);
                              } else {
                                _goOnlineManually(context, taxiProvider);
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                          _DriverHomeStatsBar(
                            todayTrips: todayTrips,
                            todayDistanceKm: todayDistance,
                            todayEarnings: todayEarnings,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // ── بطاقة الرحلة النشطة (تظهر على الصفحة الرئيسية بعد القبول) ──
          if (hasActiveTrip)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: _ActiveTripHomeCard(
                  request: activeRequest,
                  onOpenTrip: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const DriverTripScreen(),
                      ),
                    );
                  },
                ),
              ),
            )
          else if (pendingRequests.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: _IncomingRequestCard(
                  request: pendingRequests.first,
                  isAccepting: _isAccepting ||
                      taxiProvider
                          .isBackendActionPending(pendingRequests.first.id),
                  isRejecting: _isRejecting,
                  onReject: () {
                    setState(() => _isRejecting = true);
                    unawaited(() async {
                      await handleDriverRejectRequest(
                        context,
                        pendingRequests.first,
                      );
                      if (mounted) setState(() => _isRejecting = false);
                    }());
                  },
                  onAccept: () {
                    if (taxiProvider
                        .isBackendActionPending(pendingRequests.first.id)) {
                      return;
                    }
                    setState(() => _isAccepting = true);
                    unawaited(() async {
                      await handleDriverAcceptRequest(
                        context,
                        pendingRequests.first,
                      );
                      if (mounted) setState(() => _isAccepting = false);
                    }());
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// بطاقة الرحلة النشطة — تظهر على الصفحة الرئيسية بعد قبول الطلب.
class _ActiveTripHomeCard extends StatelessWidget {
  const _ActiveTripHomeCard({
    required this.request,
    required this.onOpenTrip,
  });

  final TaxiRequest request;
  final VoidCallback onOpenTrip;

  String get _statusLabel {
    switch (request.statusKey) {
      case 'accepted':
      case 'on_way':
        return 'في الطريق للزبون';
      case 'arrived':
        return 'وصلت للموقع';
      case 'picked_up':
        return 'في الرحلة';
      default:
        return 'رحلة نشطة';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: TaxiD.surfaceCard(radius: TaxiD.radiusXLarge),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // شارة الحالة
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: TaxiD.primary,
                  borderRadius: BorderRadius.circular(TaxiD.radiusPill),
                ),
                child: Text(
                  _statusLabel,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                request.isOpenTrip
                    ? 'عداد'
                    : '${request.displayedFare} د.ع',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: TaxiD.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // مسار الرحلة (انطلاق → وصول)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // عمود النقاط
              SizedBox(
                width: 18,
                child: Column(
                  children: [
                    Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: TaxiD.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Container(
                      width: 2,
                      height: 24,
                      color: TaxiD.divider,
                    ),
                    Container(
                      width: 11,
                      height: 11,
                      decoration: BoxDecoration(
                        color: TaxiD.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.pickupAddress.isNotEmpty
                          ? request.pickupAddress
                          : 'نقطة الانطلاق',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TaxiText.h3,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      request.dropoffAddress.isNotEmpty
                          ? request.dropoffAddress
                          : 'نقطة الوصول',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TaxiText.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // زر إدارة الرحلة
          SizedBox(
            width: double.infinity,
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: TaxiD.primary,
                boxShadow: [
                  BoxShadow(
                    color: TaxiD.primary.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onOpenTrip,
                  borderRadius: BorderRadius.circular(16),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.route_rounded,
                          size: 20, color: Colors.white),
                      SizedBox(width: 8),
                      Text(
                        'إدارة الرحلة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverHomeHeader extends StatelessWidget {  final String driverName;
  final double driverRating;
  final int driverRatingCount;
  final String? profileImage;
  final bool isOnline;
  final String? offlineHint;
  final VoidCallback onToggleOnline;

  const _DriverHomeHeader({
    required this.driverName,
    required this.driverRating,
    required this.driverRatingCount,
    required this.profileImage,
    required this.isOnline,
    required this.offlineHint,
    required this.onToggleOnline,
  });

  @override
  Widget build(BuildContext context) {
    final onlineColor = isOnline ? AppColors.success : Colors.grey;
    final onlineLabel = isOnline ? 'متصل' : 'غير متصل';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.accent, width: 2),
            ),
            child: ClipOval(
              child: AppImage(
                imageData: profileImage,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تكسي الغيث',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'Cairo',
                    color: AppColors.textPrimary,
                    height: 1.15,
                  ),
                ),
                Text(
                  'مرحباً، $driverName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
                if (driverRatingCount > 0) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      ...List.generate(5, (i) {
                        final star = i < driverRating.round();
                        return Icon(
                          star
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: star
                              ? AppColors.accent
                              : Colors.grey.shade300,
                          size: 14,
                        );
                      }),
                      const SizedBox(width: 4),
                      Text(
                        driverRating.toStringAsFixed(1),
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w700,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ],
                if (offlineHint != null)
                  Text(
                    offlineHint!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontFamily: 'Cairo',
                      color: Colors.grey.shade600,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: onToggleOnline,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: onlineColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: onlineColor.withValues(alpha: 0.25)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: onlineColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    onlineLabel,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: onlineColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverHomeStatsBar extends StatelessWidget {
  final int todayTrips;
  final double todayDistanceKm;
  final int todayEarnings;

  const _DriverHomeStatsBar({
    required this.todayTrips,
    required this.todayDistanceKm,
    required this.todayEarnings,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _StatCell(
              icon: Icons.directions_car_rounded,
              iconBg: AppColors.accent.withValues(alpha: 0.14),
              iconColor: AppColors.accent,
              label: 'رحلات اليوم',
              value: '$todayTrips',
            ),
          ),
          Container(width: 1, height: 42, color: const Color(0xFFEEF2F4)),
          Expanded(
            child: _StatCell(
              icon: Icons.route_rounded,
              iconBg: AppColors.primary.withValues(alpha: 0.10),
              iconColor: AppColors.primary,
              label: 'المسافة',
              value: '${todayDistanceKm.toStringAsFixed(1)} كم',
            ),
          ),
          Container(width: 1, height: 42, color: const Color(0xFFEEF2F4)),
          Expanded(
            child: _StatCell(
              icon: Icons.account_balance_wallet_rounded,
              iconBg: AppColors.primary.withValues(alpha: 0.10),
              iconColor: AppColors.primary,
              label: 'أرباح اليوم',
              value: DriverEarningsScreen.moneyLabel(todayEarnings),
              valueColor: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String value;
  final Color? valueColor;

  const _StatCell({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              fontFamily: 'Cairo',
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _IncomingRequestCard extends StatelessWidget {
  final TaxiRequest request;
  final bool isAccepting;
  final bool isRejecting;
  final VoidCallback onReject;
  final VoidCallback onAccept;

  const _IncomingRequestCard({
    required this.request,
    required this.isAccepting,
    required this.isRejecting,
    required this.onReject,
    required this.onAccept,
  });

  @override
  Widget build(BuildContext context) {
    final customerName = request.customerNameAr.trim().isNotEmpty
        ? request.customerNameAr.trim()
        : 'زبون';
    final tripDistanceLabel = request.billedDistanceKm > 0
        ? 'الرحلة ${TaxiDistanceCalculator.formatDistanceKm(request.billedDistanceKm)}'
        : null;
    final busy = isAccepting || isRejecting;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ColoredBox(
            color: AppColors.accent,
            child: SizedBox(height: 4),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.notifications_active_rounded,
                      color: AppColors.accent,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'طلب جديد',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'Cairo',
                              color: AppColors.textPrimary,
                              height: 1.1,
                            ),
                          ),
                          if (request.isAdminCustomer) ...[
                            const SizedBox(height: 4),
                            const TaxiAdminRequestBadge(compact: true),
                          ],
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: DriverToPickupAwayText(
                            pickupLat: request.pickupLat,
                            pickupLng: request.pickupLng,
                            loadingText: 'حساب…',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                            loadingStyle: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        if (tripDistanceLabel != null) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              tripDistanceLabel,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.accentDark,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    TaxiPartyAvatar(
                      photoUrl: request.customerPhoto,
                      displayName: customerName,
                      radius: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      DriverEarningsScreen.moneyLabel(request.fare),
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                if (request.hurryBumpCount > 0) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF1E6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'مستعجل — رفع الأجرة ×${request.hurryBumpCount}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFC05621),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TaxiTripKindBadge(request: request),
                ),
                const SizedBox(height: 14),
                _MiniRouteTimeline(
                  pickupAddress: request.pickupAddressAr,
                  dropoffAddress: request.dropoffAddressAr,
                  stopWaitLabel: TaxiRoundTripWaitOptions.requestWaitBadge(
                    isRoundTrip: request.isRoundTrip,
                    hasWaypointStop: request.waypoints.isNotEmpty,
                    waitingMinutes: request.waitingMinutes,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy ? null : onReject,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.grey.shade800,
                          side: BorderSide(color: Colors.grey.shade400),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: isRejecting
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.grey.shade700,
                                ),
                              )
                            : const Text(
                                'رفض',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: busy ? null : onAccept,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: isAccepting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'قبول الطلب',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniRouteTimeline extends StatelessWidget {
  final String pickupAddress;
  final String dropoffAddress;
  final String stopWaitLabel;

  const _MiniRouteTimeline({
    required this.pickupAddress,
    required this.dropoffAddress,
    this.stopWaitLabel = '',
  });

  @override
  Widget build(BuildContext context) {
    final pickup = pickupAddress.trim().isNotEmpty
        ? pickupAddress.trim()
        : TaxiLabels.driverPickupLabel;
    final dropoff = dropoffAddress.trim().isNotEmpty
        ? dropoffAddress.trim()
        : TaxiLabels.driverDropoffLabel;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 20,
          child: Column(
            children: [
              const Icon(Icons.location_on_rounded,
                  size: 18, color: Color(0xFF22C55E)),
              Container(
                width: 2,
                height: 22,
                margin: const EdgeInsets.symmetric(vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF22C55E).withValues(alpha: 0.55),
                      AppColors.accent.withValues(alpha: 0.7),
                    ],
                  ),
                ),
              ),
              const Icon(Icons.location_on_rounded,
                  size: 18, color: AppColors.accent),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                TaxiLabels.driverPickupLabel,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade500,
                ),
              ),
              Text(
                pickup,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                TaxiLabels.driverDropoffLabel,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade500,
                ),
              ),
              Text(
                dropoff,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              if (stopWaitLabel.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  stopWaitLabel,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB45309),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
