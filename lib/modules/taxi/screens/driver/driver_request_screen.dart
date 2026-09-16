import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../models/taxi_request.dart';
import '../../providers/taxi_provider.dart';
import '../../widgets/taxi_admin_request_badge.dart';
import '../../widgets/taxi_type_image.dart';
import '../../widgets/taxi_party_avatar.dart';
import '../../widgets/taxi_trip_kind_badge.dart';
import '../../utils/taxi_driver_request_actions.dart';
import '../../utils/taxi_labels.dart';
import '../../utils/taxi_round_trip_wait_options.dart';
import '../../utils/taxi_stop_wait_options.dart';
import '../../widgets/driver_to_pickup_away_text.dart';
import '../../../auth/providers/auth_provider_context.dart';
import '../../../courier/providers/courier_provider_context.dart';
import '../../../courier/screens/delivery_requests_screen.dart';
import '../../../driver/services/driver_service.dart';
import '../../../salary_cashout/config/salary_cashout_constants.dart';
import '../../../salary_cashout/screens/courier/salary_courier_requests_screen.dart';
import '../../../../providers/app_shell_context.dart';

/// شاشة طلبات السائق الواردة — تقرأ من TaxiProvider
class DriverRequestScreen extends StatefulWidget {
  const DriverRequestScreen({super.key});

  @override
  State<DriverRequestScreen> createState() => _DriverRequestScreenState();
}

class _DriverRequestScreenState extends State<DriverRequestScreen>
    with SingleTickerProviderStateMixin {
  TabController? _tabController;
  bool _isSalaryHandler = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrapTabs());
  }

  void _bootstrapTabs() {
    if (!mounted) return;
    final phone = context.authProvider.authPhone;
    final isHandler = SalaryCashoutConstants.isHandlerPhone(phone);
    final tabCount = isHandler ? 3 : 2;
    final openSalary = context.shellProvider.takePendingDriverSalaryCashoutOpen();
    final initialIndex = openSalary && isHandler ? 2 : 0;
    setState(() {
      _isSalaryHandler = isHandler;
      _tabController?.dispose();
      _tabController = TabController(
        length: tabCount,
        vsync: this,
        initialIndex: initialIndex.clamp(0, tabCount - 1),
      );
    });
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  (double?, double?) _resolveActorLocation(BuildContext context) {
    final taxi = context.watch<TaxiProvider>();
    var lat = taxi.incomingPollLat;
    var lng = taxi.incomingPollLng;
    if (lat != null && lng != null) return (lat, lng);

    final profile = context.watch<DriverService>().driverProfile;
    lat = ((profile?['latitude'] ?? profile?['lat']) as num?)?.toDouble();
    lng = ((profile?['longitude'] ?? profile?['lng']) as num?)?.toDouble();
    return (lat, lng);
  }

  @override
  Widget build(BuildContext context) {
    final taxiProvider = context.watch<TaxiProvider>();
    final pending = taxiProvider.incomingRequests;
    final (actorLat, actorLng) = _resolveActorLocation(context);
    final deliveryGroups =
        context.watchCourierProvider().deliveryIncomingOrders.groupForCourier(
              sortByActorLat: actorLat,
              sortByActorLng: actorLng,
            );

    final tabController = _tabController;
    if (tabController == null) {
      return const Scaffold(
        backgroundColor: AppColors.scaffold,
        body: Center(child: CupertinoActivityIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        title: const Text(
          'الطلبات الواردة',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        bottom: TabBar(
          controller: tabController,
          indicatorColor: AppColors.accent,
          labelColor: AppColors.accent,
          unselectedLabelColor: Colors.grey,
          labelStyle: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
          ),
          tabs: [
            Tab(text: 'تكسي (${pending.length})'),
            Tab(text: 'توصيل (${deliveryGroups.length})'),
            if (_isSalaryHandler) const Tab(text: 'صرف/شحن'),
          ],
        ),
      ),
      body: TabBarView(
        controller: tabController,
        children: [
          _buildTaxiRequests(context, pending),
          _buildDeliveryRequests(
            context,
            deliveryGroups,
            actorLat: actorLat,
            actorLng: actorLng,
          ),
          if (_isSalaryHandler)
            const SalaryCourierRequestsScreen(embedded: true),
        ],
      ),
    );
  }

  Widget _buildTaxiRequests(
    BuildContext context,
    List<TaxiRequest> pending,
  ) {
    if (pending.isEmpty) return _buildEmptyState();
    return RefreshIndicator(
      onRefresh: () => context.read<TaxiProvider>().fetchIncomingRequests(),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: pending.length,
        itemBuilder: (context, i) => _RequestCard(request: pending[i]),
      ),
    );
  }

  Widget _buildDeliveryRequests(
    BuildContext context,
    List<CourierGroupedOrder> groups, {
    double? actorLat,
    double? actorLng,
  }) {
    if (groups.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد طلبات توصيل بأجرة 2,000 د.ع أو أكثر',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Cairo', color: Colors.grey),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => context.courierProvider.refreshCourierOrders(),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: groups.length,
        itemBuilder: (context, index) => DeliveryGroupCard(
          group: groups[index],
          actorLat: actorLat,
          actorLng: actorLng,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CupertinoIcons.bell_slash, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Text(
            'لا توجد طلبات واردة',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.grey,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'ستظهر هنا طلبات التكسي الجديدة تلقائياً',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestCard extends StatefulWidget {
  final TaxiRequest request;
  const _RequestCard({required this.request});

  @override
  State<_RequestCard> createState() => _RequestCardState();
}

class _RequestCardState extends State<_RequestCard> {
  bool _isAccepting = false;
  bool _isRejecting = false;

  @override
  Widget build(BuildContext context) {
    final req = widget.request;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: const Border(
          top: BorderSide(color: AppColors.accent, width: 3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                const Icon(Icons.notifications_active_rounded,
                    color: AppColors.accent, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          'طلب جديد — ${req.requestNumber}',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      if (req.isAdminCustomer) ...[
                        const SizedBox(width: 8),
                        const TaxiAdminRequestBadge(compact: true),
                      ],
                    ],
                  ),
                ),
                TaxiTypeImage(
                  type: req.taxiType,
                  width: 40,
                  height: 40,
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    req.rideTypeAr,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                TaxiPartyAvatar(
                  photoUrl: req.customerPhoto,
                  displayName: req.customerNameAr,
                  radius: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        req.customerNameAr,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (req.isAdminCustomer)
                        const TaxiAdminRequestBadge(compact: true)
                      else
                        const Text(
                          'زبون التكسي',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TaxiTripKindBadge(request: req),
            ),
            const SizedBox(height: 10),

            // مكان الزبون
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.trip_origin_rounded,
                    size: 16, color: Colors.black),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        TaxiLabels.driverPickupLabel,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                      Text(
                        req.pickupAddressAr,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                      ),
                      const SizedBox(height: 2),
                      DriverToPickupAwayText(
                        pickupLat: req.pickupLat,
                        pickupLng: req.pickupLng,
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
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),

            if (req.waypoints.isNotEmpty) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.flag_rounded,
                      size: 16, color: Color(0xFFF59E0B)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'نقطة التوقف',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                        Text(
                          req.waypoints.first.address,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                          ),
                        ),
                        if (TaxiRoundTripWaitOptions.requestWaitBadge(
                          isRoundTrip: req.isRoundTrip,
                          hasWaypointStop: req.waypoints.isNotEmpty,
                          waitingMinutes: req.waitingMinutes,
                        ).isNotEmpty)
                          Text(
                            TaxiRoundTripWaitOptions.requestWaitBadge(
                              isRoundTrip: req.isRoundTrip,
                              hasWaypointStop: req.waypoints.isNotEmpty,
                              waitingMinutes: req.waitingMinutes,
                            ),
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFB45309),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ],

            // مكان التوصيل
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.flag_rounded,
                    size: 16, color: AppColors.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        TaxiLabels.driverDropoffLabel,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                      Text(
                        req.dropoffAddressAr,
                        style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // الأجرة
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: AppColors.accent.withValues(alpha: 0.15)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.payments_rounded,
                      color: AppColors.accent, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    'الأجرة المقدرة',
                    style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: Colors.grey),
                  ),
                  if (req.hurryBumpCount > 0) ...[
                    const SizedBox(width: 6),
                    Text(
                      'مستعجل ×${req.hurryBumpCount}',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFC05621),
                      ),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    req.isOpenTrip
                        ? 'عداد (يبدأ ${req.fare} د.ع)'
                        : '${req.fare} د.ع',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Colors.black,
                    ),
                  ),
                ],
              ),
            ),

            if ((req.noteAr ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.notes_rounded,
                      size: 14, color: Colors.grey),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      req.noteAr ?? '',
                      style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          color: Colors.grey),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),

            // أزرار رفض / قبول
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: _isRejecting || _isAccepting
                        ? null
                        : () {
                            setState(() => _isRejecting = true);
                            unawaited(() async {
                              await handleDriverRejectRequest(context, req);
                              if (mounted) {
                                setState(() => _isRejecting = false);
                              }
                            }());
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: Colors.red.withValues(alpha: 0.2)),
                      ),
                      child: _isRejecting
                          ? const Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.red),
                              ),
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.close_rounded,
                                    color: Colors.red, size: 20),
                                SizedBox(width: 6),
                                Text(
                                  'رفض',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'Cairo',
                                    color: Colors.red,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: _isAccepting ||
                            _isRejecting ||
                            context
                                .read<TaxiProvider>()
                                .isBackendActionPending(req.id)
                        ? null
                        : () {
                            if (context
                                .read<TaxiProvider>()
                                .isBackendActionPending(req.id)) {
                              return;
                            }
                            setState(() => _isAccepting = true);
                            unawaited(() async {
                              await handleDriverAcceptRequest(context, req);
                              if (mounted) {
                                setState(() => _isAccepting = false);
                              }
                            }());
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        color: AppColors.success,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.success.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: _isAccepting ||
                              context
                                  .watch<TaxiProvider>()
                                  .isBackendActionPending(req.id)
                          ? const Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              ),
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.check_circle_rounded,
                                    color: Colors.white, size: 20),
                                SizedBox(width: 6),
                                Text(
                                  'قبول',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'Cairo',
                                    color: Colors.white,
                                  ),
                                ),
                              ],  
                            ),
                    ),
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