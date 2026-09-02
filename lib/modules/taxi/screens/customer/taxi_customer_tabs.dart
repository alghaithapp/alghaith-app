import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/taxi_request.dart';
import '../../providers/taxi_provider.dart';
import '../../widgets/taxi_customer_trip_actions.dart';
import '../../widgets/taxi_type_image.dart';
import '../../widgets/taxi_plate_badge.dart';
import '../../widgets/taxi_order_tracking_map.dart';
import '../../utils/taxi_rating_navigation.dart';
import '../../utils/taxi_labels.dart';
import 'taxi_live_tracking_screen.dart';
import 'taxi_waiting_screen.dart';
import '../../../../utils/helpers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../widgets/taxi_party_contact_buttons.dart';
import '../../../../widgets/app_image.dart';

/// تبويب طلبي الحالي.
class TaxiCurrentRequestTab extends StatefulWidget {
  const TaxiCurrentRequestTab({super.key});

  @override
  State<TaxiCurrentRequestTab> createState() => _TaxiCurrentRequestTabState();
}

class _TaxiCurrentRequestTabState extends State<TaxiCurrentRequestTab> {
  @override
  Widget build(BuildContext context) {
    return Consumer<TaxiProvider>(
      builder: (context, provider, _) {
        final currentRequest = provider.currentRequest;
        final activeRequest = currentRequest != null &&
                !currentRequest.isCompleted &&
                !currentRequest.isCancelled
            ? currentRequest
            : null;

        if (provider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (activeRequest == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.taxi_alert, size: 64, color: Colors.grey[300]),
                const SizedBox(height: 16),
                Text(
                  'لا يوجد طلب حالي',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[500],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'اذهب إلى طلب رحلة لإنشاء طلب جديد',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    color: Colors.grey[400],
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          );
        }

        final request = activeRequest;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: _statusIconColor(request.statusKey)
                            .withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _statusIcon(request.statusKey),
                        color: _statusIconColor(request.statusKey),
                        size: 32,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      request.isPending &&
                              (request.statusAr.contains('تحويل') ||
                                  request.statusAr.contains('كابتن آخر'))
                          ? request.statusAr
                          : _statusLabel(request.statusKey),
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: _statusIconColor(request.statusKey),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (request.requestNumber.isNotEmpty)
                      Text(
                        'رقم الطلب: ${request.requestNumber}',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14,
                          color: Colors.grey[500],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (request.isPending) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => TaxiWaitingScreen(
                            createParams: TaxiTripCreateParams(
                              pickupAddress: request.pickupAddress,
                              dropoffAddress: request.dropoffAddress,
                              pickupLat: request.pickupLat,
                              pickupLng: request.pickupLng,
                              dropoffLat: request.dropoffLat,
                              dropoffLng: request.dropoffLng,
                              distanceKm: request.distanceKm,
                              taxiType: request.taxiType.toApiName,
                              confirmedFare: request.fare,
                              waypoints: request.waypoints,
                              isRoundTrip: request.isRoundTrip,
                              waitingMinutes: request.waitingMinutes,
                            ),
                            resumeExisting: true,
                            transferred: (request.statusAr.contains('تحويل') ||
                                request.statusAr.contains('كابتن آخر')),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.search_rounded),
                    label: const Text(
                      'متابعة البحث عن كابتن',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (request.canShowLiveTracking) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const TaxiLiveTrackingScreen(),
                        ),
                      );
                    },
                    icon: const Icon(Icons.map_rounded),
                    label: Text(
                      'تتبع ${TaxiLabels.theCaptain} على الخريطة',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TaxiOrderTrackingMap(
                  request: request,
                  onExpand: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const TaxiLiveTrackingScreen(),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'تفاصيل الرحلة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Divider(),
                    if (!request.canShowLiveTracking) ...[
                      _detailRow(Icons.my_location, 'من', request.pickupAddress),
                      const SizedBox(height: 8),
                      _detailRow(Icons.place, 'إلى', request.dropoffAddress),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      children: [
                        const Icon(
                          Icons.straighten,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'المسافة: ${request.billedDistanceKm.toStringAsFixed(1)} كم',
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                        ),
                        const Spacer(),
                        const Icon(
                          Icons.payments,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${request.displayedFare} د.ع',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                    if (request.taxiTypeLabelAr.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          TaxiTypeImage(
                            type: request.taxiType,
                            width: 36,
                            height: 36,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'نوع الخدمة: ${request.taxiTypeLabelAr}',
                            style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                          ),
                        ],
                      ),
                    ],
                    if (request.isCancelRequested &&
                        request.cancellationReason != null &&
                        request.cancellationReason!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'سبب الإلغاء: ${request.cancellationReason}',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          color: Colors.orange.shade800,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (request.hasAssignedDriver) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'معلومات الكابتن',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Divider(),
                      _detailRow(
                        Icons.person,
                        'الاسم',
                        (request.driverName?.trim().isNotEmpty == true)
                            ? request.driverName!
                            : TaxiLabels.captain,
                      ),
                      if (request.hasCarImage) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: AppImage(
                              imageData: request.carImage,
                              width: double.infinity,
                              height: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ],
                      if (request.vehicleModelDisplay.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _detailRow(
                          Icons.directions_car,
                          'السيارة',
                          request.vehicleModelDisplay,
                        ),
                      ],
                      if (request.plateNumberDisplay.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            const Icon(
                              Icons.pin,
                              size: 18,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'اللوحة:',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 14,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            TaxiPlateBadge(plateNumber: request.plateNumberDisplay),
                          ],
                        ),
                      ] else if (request.driverVehicleInfo != null &&
                          request.driverVehicleInfo!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _detailRow(
                          Icons.directions_car,
                          'السيارة',
                          request.driverVehicleInfo ?? '',
                        ),
                      ],
                      if (request.hasAssignedDriver) ...[
                        const SizedBox(height: 12),
                        TaxiCustomerContactSection(
                          requestId: request.id,
                          driverName: TaxiLabels.captainTitle(request.driverName),
                          driverPhone: request.driverPhone,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (request.canCustomerCancel ||
                  request.canCustomerCompleteTrip ||
                  request.canCustomerStartMeter) ...[
                const SizedBox(height: 16),
                TaxiCustomerTripActions(
                  request: request,
                  onTripEnded: () => provider.loadActiveRequest(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.textSecondary),
        const SizedBox(width: 8),
        SizedBox(
          width: 40,
          child: Text(
            '$label:',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              color: Colors.grey[600],
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  IconData _statusIcon(String key) {
    switch (key) {
      case 'pending':
        return Icons.hourglass_empty;
      case 'accepted':
      case 'on_way':
        return Icons.directions_car;
      case 'arrived':
        return Icons.location_on;
      case 'picked_up':
        return Icons.trip_origin;
      case 'completed':
        return Icons.check_circle;
      case 'cancelled':
        return Icons.cancel;
      case 'cancel_requested':
        return Icons.hourglass_top;
      default:
        return Icons.info;
    }
  }

  Color _statusIconColor(String key) {
    switch (key) {
      case 'pending':
        return const Color(0xFFF9A825);
      case 'accepted':
      case 'on_way':
        return AppColors.primary;
      case 'arrived':
        return const Color(0xFF2E7D32);
      case 'picked_up':
        return const Color(0xFF145B66);
      case 'completed':
        return const Color(0xFF2E7D32);
      case 'cancelled':
        return const Color(0xFFC62828);
      case 'cancel_requested':
        return const Color(0xFFE65100);
      default:
        return Colors.grey;
    }
  }

  String _statusLabel(String key) {
    switch (key) {
      case 'pending':
        return 'بانتظار كابتن';
      case 'accepted':
        return 'تم قبول الطلب';
      case 'on_way':
        return 'الكابتن في الطريق إليك';
      case 'arrived':
        return 'الكابتن في مكان الالتقاء';
      case 'picked_up':
        return 'أنت في الرحلة';
      case 'return_waiting':
        return 'بانتظار العودة — احفظ الكود';
      case 'return_on_way':
        return 'الكابتن في طريق العودة';
      case 'return_arrived':
        return 'وصل الكابتن — العودة مجانية';
      case 'completed':
        return 'اكتملت الرحلة';
      case 'cancelled':
        return 'ملغية';
      case 'cancel_requested':
        return 'بانتظار موافقة الكابتن على الإلغاء';
      default:
        return key;
    }
  }
}

/// تبويب سجل الطلبات.
enum _HistoryFilter { all, completed, cancelled }

/// تبويب سجل الرحلات.
class TaxiHistoryTab extends StatefulWidget {
  const TaxiHistoryTab({super.key, this.onReplayTrip});

  final ValueChanged<TaxiRequest>? onReplayTrip;

  @override
  State<TaxiHistoryTab> createState() => _TaxiHistoryTabState();
}

class _TaxiHistoryTabState extends State<TaxiHistoryTab> {
  _HistoryFilter _filter = _HistoryFilter.all;

  @override
  Widget build(BuildContext context) {
    return Consumer<TaxiProvider>(
      builder: (context, provider, _) {
        final all = provider.customerHistoryRequests;
        final filtered = switch (_filter) {
          _HistoryFilter.all => all,
          _HistoryFilter.completed =>
            all.where((r) => r.isCompleted).toList(),
          _HistoryFilter.cancelled =>
            all.where((r) => r.isCancelled).toList(),
        };
        // الباكند يجلب 10 أولاً، وloadMore يضيف الباقي عند الطلب.
        final requests = filtered;
        final showLoadMore = _filter == _HistoryFilter.all &&
            provider.customerHistoryHasMore;

        if (provider.isLoading && all.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: _CustomerHistoryStatsBar(
                hours: provider.customerTotalTripHours,
                trips: provider.customerCompletedTripCount,
                distanceKm: provider.customerTotalDistanceKm,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Row(
                children: [
                  _HistoryFilterChip(
                    label: 'الكل',
                    selected: _filter == _HistoryFilter.all,
                    onTap: () =>
                        setState(() => _filter = _HistoryFilter.all),
                  ),
                  const SizedBox(width: 8),
                  _HistoryFilterChip(
                    label: 'مكتمل',
                    selected: _filter == _HistoryFilter.completed,
                    onTap: () => setState(
                        () => _filter = _HistoryFilter.completed),
                  ),
                  const SizedBox(width: 8),
                  _HistoryFilterChip(
                    label: 'ملغي',
                    selected: _filter == _HistoryFilter.cancelled,
                    onTap: () => setState(
                        () => _filter = _HistoryFilter.cancelled),
                  ),
                ],
              ),
            ),
            Expanded(
              child: requests.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.history_rounded,
                              size: 56, color: Colors.grey[300]),
                          const SizedBox(height: 12),
                          Text(
                            all.isEmpty
                                ? 'لا توجد طلبات سابقة'
                                : 'لا توجد رحلات في هذا التصفية',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey[500],
                            ),
                          ),
                          if (all.isEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'قم برحلة جديدة لتظهر هنا',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                color: Colors.grey[400],
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => provider.loadHistory(),
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
                        itemCount:
                            requests.length + (showLoadMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index >= requests.length) {
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
                              child: OutlinedButton(
                                onPressed: provider.isLoadingMoreHistory
                                    ? null
                                    : () => provider.loadMoreCustomerHistory(),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.primary,
                                  side: const BorderSide(
                                    color: AppColors.primary,
                                  ),
                                  minimumSize: const Size.fromHeight(44),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: provider.isLoadingMoreHistory
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text(
                                        'عرض المزيد من الرحلات',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                              ),
                            );
                          }
                          return _HistoryTripCard(
                            request: requests[index],
                            onReplayTrip: widget.onReplayTrip,
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// شريط إحصائيات الزبون أعلى سجل الرحلات (ساعات · رحلات · كيلومترات).
class _CustomerHistoryStatsBar extends StatelessWidget {
  const _CustomerHistoryStatsBar({
    required this.hours,
    required this.trips,
    required this.distanceKm,
  });

  final int hours;
  final int trips;
  final double distanceKm;

  @override
  Widget build(BuildContext context) {
    final kmLabel = distanceKm >= 100
        ? distanceKm.round().toString()
        : (distanceKm <= 0
            ? '0'
            : distanceKm.toStringAsFixed(distanceKm >= 10 ? 0 : 1));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD7E0E3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _HistoryStatCell(
              asset: 'assets/images/taxi_stat_hours.png',
              value: '$hours',
              label: 'ساعة مع الغيث',
            ),
          ),
          Container(width: 1, height: 48, color: const Color(0xFFE8EEF0)),
          Expanded(
            child: _HistoryStatCell(
              asset: 'assets/images/taxi_stat_trips.png',
              value: '$trips',
              label: 'رحلة مع الغيث',
            ),
          ),
          Container(width: 1, height: 48, color: const Color(0xFFE8EEF0)),
          Expanded(
            child: _HistoryStatCell(
              asset: 'assets/images/taxi_stat_km.png',
              value: kmLabel,
              label: 'كيلومتراً مع الغيث',
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryStatCell extends StatelessWidget {
  const _HistoryStatCell({
    required this.asset,
    required this.value,
    required this.label,
  });

  final String asset;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            asset,
            width: 34,
            height: 34,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(
              Icons.insights_rounded,
              size: 28,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Color(0xFF152024),
              height: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF6B7C80),
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryFilterChip extends StatelessWidget {
  const _HistoryFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : Colors.white,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: selected ? AppColors.primary : const Color(0xFFD7E0E3),
              width: 1.5,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : const Color(0xFF6B7C80),
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryTripCard extends StatelessWidget {
  final TaxiRequest request;
  final ValueChanged<TaxiRequest>? onReplayTrip;

  const _HistoryTripCard({
    required this.request,
    this.onReplayTrip,
  });

  String _formatDate(DateTime? date) {
    if (date == null) return '--';
    return '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isCompleted = request.isCompleted;
    final statusColor =
        isCompleted ? const Color(0xFF1B7A4E) : const Color(0xFFC62828);
    final statusText = isCompleted ? 'مكتمل' : 'ملغي';
    final rated = isCompleted && request.driverRating > 0;
    final canRate = isCompleted && request.driverRating <= 0;
    final canReplay = request.canReplayTrip && onReplayTrip != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD7E0E3), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  request.requestNumber.isNotEmpty
                      ? request.requestNumber
                      : '---',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _formatDate(request.completedAt ?? request.acceptedAt),
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6B7C80),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _CompactRouteLine(
            label: 'من',
            address: request.pickupAddress,
            color: AppColors.primary,
          ),
          const SizedBox(height: 4),
          _CompactRouteLine(
            label: 'إلى',
            address: request.dropoffAddress,
            color: AppColors.accent,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.only(top: 8),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0xFFD5DEE2)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        '${request.billedDistanceKm.toStringAsFixed(1)} كم',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF6B7C80),
                        ),
                      ),
                      Text(
                        '${request.displayedFare} د.ع',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                      if (rated)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 14,
                              color: Color(0xFFC9A100),
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '${request.driverRating}',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFC9A100),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (canRate || canReplay)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (canRate) ...[
                        _CompactHistoryButton(
                          label: 'تقييم',
                          icon: Icons.star_border_rounded,
                          filled: false,
                          onTap: () => TaxiRatingNavigation.openIfNeeded(
                            context,
                            request,
                          ),
                        ),
                        if (canReplay) const SizedBox(width: 6),
                      ],
                      if (canReplay)
                        _CompactHistoryButton(
                          label: 'إعادة',
                          icon: Icons.replay_rounded,
                          filled: true,
                          onTap: () => onReplayTrip!(request),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          if (isCompleted &&
              (request.hasComplaint || request.canSubmitComplaint)) ...[
            const SizedBox(height: 6),
            if (request.hasComplaint)
              Text(
                'تم إرسال شكواك للإدارة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.orange.shade800,
                ),
              )
            else
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => _showComplaintDialog(context, request),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFC2410C),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'تقديم شكوى',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _showComplaintDialog(
    BuildContext context,
    TaxiRequest request,
  ) async {
    final controller = TextEditingController();
    var submitting = false;

    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                title: const Text(
                  'تقديم شكوى',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                  ),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'اكتب تفاصيل الشكوى على الكابتن، وستصل مباشرة إلى الإدارة.',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      maxLines: 5,
                      maxLength: 1000,
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'مثال: تأخر الكابتن / سلوك غير لائق / مسار خاطئ...',
                        hintStyle: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          color: Colors.grey.shade500,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppColors.primary,
                            width: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: submitting
                        ? null
                        : () => Navigator.of(dialogContext).pop(false),
                    child: const Text(
                      'إلغاء',
                      style: TextStyle(fontFamily: 'Cairo'),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: submitting
                        ? null
                        : () async {
                            final note = controller.text.trim();
                            if (note.length < 5) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'اكتب تفاصيل أوضح للشكوى (5 أحرف على الأقل)',
                                    style: TextStyle(fontFamily: 'Cairo'),
                                  ),
                                ),
                              );
                              return;
                            }
                            setDialogState(() => submitting = true);
                            final ok = await context
                                .read<TaxiProvider>()
                                .submitComplaint(
                                  requestId: request.id,
                                  note: note,
                                );
                            if (!dialogContext.mounted) return;
                            if (ok) {
                              Navigator.of(dialogContext).pop(true);
                            } else {
                              setDialogState(() => submitting = false);
                              final err = context.read<TaxiProvider>().error;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    err ?? 'تعذّر إرسال الشكوى',
                                    style: const TextStyle(fontFamily: 'Cairo'),
                                  ),
                                  backgroundColor: Colors.red.shade700,
                                ),
                              );
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC2410C),
                      foregroundColor: Colors.white,
                    ),
                    child: submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'إرسال للإدارة',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    controller.dispose();
    if (submitted == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تم إرسال الشكوى للإدارة بنجاح',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
          backgroundColor: Color(0xFF15803D),
        ),
      );
    }
  }
}

class _CompactRouteLine extends StatelessWidget {
  const _CompactRouteLine({
    required this.label,
    required this.address,
    required this.color,
  });

  final String label;
  final String address;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Color(0xFF6B7C80),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            address.trim().isEmpty ? '—' : address,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF152024),
            ),
          ),
        ),
      ],
    );
  }
}

class _CompactHistoryButton extends StatelessWidget {
  const _CompactHistoryButton({
    required this.label,
    required this.icon,
    required this.filled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: FilledButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 15),
        label: Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
        style: FilledButton.styleFrom(
          backgroundColor:
              filled ? AppColors.primary : const Color(0xFFEEF2F4),
          foregroundColor:
              filled ? Colors.white : const Color(0xFF152024),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          visualDensity: VisualDensity.compact,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }
}

/// تبويب تواصل معنا.
class TaxiSupportTab extends StatelessWidget {
  const TaxiSupportTab({super.key});

  void _openSupportWhatsApp() {
    AppHelpers.launchWhatsApp(
      AppHelpers.supportWhatsAppNumber,
      'مرحباً، أحتاج مساعدة في خدمة التكسي',
    );
  }

  void _openSupportCall() {
    AppHelpers.makePhoneCall(AppHelpers.supportPhoneNumber);
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: const Color(0xFF25D366).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.support_agent,
                size: 40,
                color: Color(0xFF25D366),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'تواصل مع الدعم الفني',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'لديك استفسار أو مشكلة؟ تواصل مع فريق الدعم عبر واتساب أو الاتصال.',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                color: Colors.grey[600],
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton.icon(
                onPressed: _openSupportWhatsApp,
                icon: const Icon(Icons.message, color: Colors.white),
                label: const Text(
                  'راسلنا على واتساب',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF25D366),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 4,
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton.icon(
                onPressed: _openSupportCall,
                icon: const Icon(Icons.phone, color: AppColors.primary),
                label: const Text(
                  'اتصال بالدعم',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'ساعات العمل: من ٩ صباحاً إلى ١٢ ليلاً',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                color: Colors.grey[400],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
