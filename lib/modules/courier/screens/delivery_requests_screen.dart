import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../../models/app_models.dart';
import '../../courier/providers/courier_provider_context.dart';
import '../services/delivery_service.dart';
import '../../../core/orders/order_adjustment.dart';
import '../../../core/theme/app_colors.dart';
import '../../taxi/utils/taxi_distance_calculator.dart';
import 'delivery_shared_widgets.dart';

const _bg = Color(0xFFF2F2F7);
const _shadowSoft = [
  BoxShadow(
    color: Color(0x10000000),
    blurRadius: 18,
    offset: Offset(0, 6),
  ),
];

enum _OrdersFilter { all, nearby, restaurants, shopping }

// ── Model ────────────────────────────────────────────────────────

class CourierGroupedOrder {
  final String? groupId;
  final List<ActiveOrder> orders;
  CourierGroupedOrder(this.groupId, this.orders);

  String get orderNumber => orders.first.orderNumber;
  int get totalPrice => orders.fold(0, (sum, o) => sum + o.price);
  int get totalItemsPrice =>
      orders.fold(0, (sum, o) => sum + resolveOrderItemsCollectAmount(o));
  int get totalDeliveryFee =>
      orders.fold(0, (sum, o) => sum + resolveOrderDeliveryFee(o));
  int get totalCollectAmount =>
      orders.fold(0, (sum, o) => sum + resolveOrderCodCollectAmount(o));
  String get customerName => orders.first.customerNameAr;
  String get customerPhone => orders.first.customerPhone;
  String get customerAddress => orders.first.addressAr;
  double? get customerLat => orders.first.customerLatitude;
  double? get customerLng => orders.first.customerLongitude;
  double? get merchantLat => orders.first.merchantLatitude;
  double? get merchantLng => orders.first.merchantLongitude;

  bool get isSingle => orders.length == 1;
  bool get isRestaurantGroup =>
      orders.every((o) => o.isRestaurantOrder);
  bool get isShoppingGroup =>
      orders.every((o) => !o.isRestaurantOrder);
  bool get allPickedUp => orders.every((o) =>
      o.deliveryStatusKey == 'picked_up' ||
      o.deliveryStatusKey == 'on_way' ||
      o.deliveryStatusKey == 'delivered');
  bool get isOnWay => orders.any((o) => o.deliveryStatusKey == 'on_way');
  bool get isDelivered =>
      orders.every((o) => o.deliveryStatusKey == 'delivered');
  bool get isReturning => orders.any((o) =>
      o.statusKey == 'return_pending' ||
      o.deliveryStatusKey == 'returning' ||
      o.deliveryStatusKey == 'return_arrived');

  String get titleAr {
    if (!isSingle) return 'مجموعة طلبات (${orders.length})';
    final store = orders.first.merchantStoreName?.trim();
    if (store != null && store.isNotEmpty) return store;
    return 'طلب #$orderNumber';
  }

  double? distanceToCustomerKm(double? actorLat, double? actorLng) {
    final lat = customerLat;
    final lng = customerLng;
    if (actorLat == null || actorLng == null || lat == null || lng == null) {
      return null;
    }
    return TaxiDistanceCalculator.calculateDistance(
      actorLat,
      actorLng,
      lat,
      lng,
    );
  }

  double? distanceToStoreKm(double? actorLat, double? actorLng) {
    final lat = merchantLat;
    final lng = merchantLng;
    if (actorLat == null || actorLng == null || lat == null || lng == null) {
      return null;
    }
    return TaxiDistanceCalculator.calculateDistance(
      actorLat,
      actorLng,
      lat,
      lng,
    );
  }
}

// ── Extension ────────────────────────────────────────────────────

extension CourierOrderGrouping on List<ActiveOrder> {
  List<CourierGroupedOrder> groupForCourier({
    double? sortByActorLat,
    double? sortByActorLng,
  }) {
    final Map<String, List<ActiveOrder>> grouped = {};
    final List<CourierGroupedOrder> result = [];

    for (final order in this) {
      if (order.groupId != null && order.groupId!.isNotEmpty) {
        grouped.putIfAbsent(order.groupId!, () => []).add(order);
      } else {
        result.add(CourierGroupedOrder(null, [order]));
      }
    }

    for (final entry in grouped.entries) {
      result.add(CourierGroupedOrder(entry.key, entry.value));
    }

    final canSortByDistance =
        sortByActorLat != null && sortByActorLng != null;
    result.sort((a, b) {
      if (canSortByDistance) {
        final da = a.distanceToCustomerKm(sortByActorLat, sortByActorLng);
        final db = b.distanceToCustomerKm(sortByActorLat, sortByActorLng);
        if (da != null || db != null) {
          if (da == null) return 1;
          if (db == null) return -1;
          final byDistance = da.compareTo(db);
          if (byDistance != 0) return byDistance;
        }
      }
      final ta =
          DateTime.tryParse(a.orders.first.createdAt ?? '') ?? DateTime(2000);
      final tb =
          DateTime.tryParse(b.orders.first.createdAt ?? '') ?? DateTime(2000);
      return tb.compareTo(ta);
    });

    return result;
  }
}

// ── Screen ───────────────────────────────────────────────────────

class DeliveryRequestsScreen extends StatefulWidget {
  const DeliveryRequestsScreen({super.key});

  @override
  State<DeliveryRequestsScreen> createState() => _DeliveryRequestsScreenState();
}

class _DeliveryRequestsScreenState extends State<DeliveryRequestsScreen> {
  double? _actorLat;
  double? _actorLng;
  _OrdersFilter _filter = _OrdersFilter.all;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _loadActorLocation();
  }

  Future<void> _loadActorLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && mounted) {
        setState(() {
          _actorLat = last.latitude;
          _actorLng = last.longitude;
        });
      }
      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
        ),
      ).timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() {
        _actorLat = current.latitude;
        _actorLng = current.longitude;
      });
    } catch (_) {}
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await context.courierProvider.refreshCourierOrders();
      await _loadActorLocation();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'خطأ: $e',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  List<CourierGroupedOrder> _applyFilter(List<CourierGroupedOrder> all) {
    switch (_filter) {
      case _OrdersFilter.all:
        return all;
      case _OrdersFilter.nearby:
        const maxKm = 5.0;
        return all.where((g) {
          final toStore = g.distanceToStoreKm(_actorLat, _actorLng);
          final toCustomer = g.distanceToCustomerKm(_actorLat, _actorLng);
          final nearest = [
            if (toStore != null) toStore,
            if (toCustomer != null) toCustomer,
          ];
          if (nearest.isEmpty) return true;
          return nearest.reduce((a, b) => a < b ? a : b) <= maxKm;
        }).toList();
      case _OrdersFilter.restaurants:
        return all.where((g) => g.isRestaurantGroup).toList();
      case _OrdersFilter.shopping:
        return all.where((g) => g.isShoppingGroup).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final courier = context.watchCourierProvider();
    final allGrouped = courier.deliveryIncomingOrders.groupForCourier(
      sortByActorLat: _actorLat,
      sortByActorLng: _actorLng,
    );
    final grouped = _applyFilter(allGrouped);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ColoredBox(
        color: _bg,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _OrdersHeader(
                refreshing: _refreshing,
                onRefresh: _refresh,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _FilterChip(
                    label: 'الكل',
                    selected: _filter == _OrdersFilter.all,
                    onTap: () => setState(() => _filter = _OrdersFilter.all),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'قريبة',
                    selected: _filter == _OrdersFilter.nearby,
                    accent: true,
                    onTap: () =>
                        setState(() => _filter = _OrdersFilter.nearby),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'مطاعم',
                    selected: _filter == _OrdersFilter.restaurants,
                    onTap: () =>
                        setState(() => _filter = _OrdersFilter.restaurants),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'تسوق',
                    selected: _filter == _OrdersFilter.shopping,
                    onTap: () =>
                        setState(() => _filter = _OrdersFilter.shopping),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _AvailableBanner(count: grouped.length),
            ),
            if (courier.hasBlockingActiveDelivery) ...[
              const SizedBox(height: 8),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: _BusyBanner(),
              ),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: grouped.isEmpty
                  ? const DeliveryEmptyCard(
                      text: 'لا توجد طلبات جاهزة للتوصيل حالياً',
                    )
                  : RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: _refresh,
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                        itemCount: grouped.length,
                        itemBuilder: (context, index) {
                          return DeliveryGroupCard(
                            group: grouped[index],
                            actorLat: _actorLat,
                            actorLng: _actorLng,
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrdersHeader extends StatelessWidget {
  final bool refreshing;
  final VoidCallback onRefresh;

  const _OrdersHeader({
    required this.refreshing,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'الطلبات',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: AppColors.primary,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 36,
                height: 3.5,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
        ),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: refreshing ? null : onRefresh,
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: _shadowSoft,
              ),
              child: refreshing
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary,
                      ),
                    )
                  : const Icon(
                      Icons.refresh_rounded,
                      color: AppColors.primary,
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool accent;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? (accent ? AppColors.accent : AppColors.primary)
        : Colors.white;
    final fg = selected
        ? Colors.white
        : (accent ? AppColors.accentDark : AppColors.textSecondary);
    final border = selected
        ? Colors.transparent
        : (accent
            ? AppColors.accent.withValues(alpha: 0.55)
            : const Color(0xFFE5E5EA));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
            boxShadow: selected ? null : _shadowSoft,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

class _AvailableBanner extends StatelessWidget {
  final int count;

  const _AvailableBanner({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.inventory_2_outlined,
            color: AppColors.primary,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              count == 0
                  ? 'لا توجد طلبات متاحة حالياً'
                  : '$count طلبات متاحة للاستلام',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BusyBanner extends StatelessWidget {
  const _BusyBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline_rounded, color: AppColors.accentDark, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'لديك طلب نشط — أكمله قبل قبول طلب جديد',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.accentDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Group Card ───────────────────────────────────────────────────

class DeliveryGroupCard extends StatefulWidget {
  final CourierGroupedOrder group;
  final double? actorLat;
  final double? actorLng;

  const DeliveryGroupCard({
    super.key,
    required this.group,
    this.actorLat,
    this.actorLng,
  });

  @override
  State<DeliveryGroupCard> createState() => _DeliveryGroupCardState();
}

class _DeliveryGroupCardState extends State<DeliveryGroupCard> {
  bool _accepting = false;
  bool _rejecting = false;

  bool get _busy => _accepting || _rejecting;

  Future<void> _onAccept(DeliveryService courier) async {
    if (_busy) return;
    setState(() => _accepting = true);
    try {
      final group = widget.group;
      if (group.groupId != null) {
        await courier.acceptDeliveryGroup(group.groupId!);
      } else {
        await courier.acceptDeliveryOrder(group.orders.first.id);
      }
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      final message = raw.contains(DeliveryService.busyDeliveryMessage)
          ? DeliveryService.busyDeliveryMessage
          : raw.replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(fontFamily: 'Cairo')),
        ),
      );
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  Future<void> _onReject(DeliveryService courier) async {
    if (_busy) return;
    setState(() => _rejecting = true);
    try {
      final group = widget.group;
      if (group.groupId != null) {
        await courier.rejectDeliveryGroup(group.groupId!);
      } else {
        await courier.rejectDeliveryOrder(group.orders.first.id);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _rejecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final courier = context.courierProvider;
    final group = widget.group;
    final actorLat = widget.actorLat;
    final actorLng = widget.actorLng;
    final isGroup = !group.isSingle;
    final isRestaurant = group.isRestaurantGroup;
    final toCustomer = group.distanceToCustomerKm(actorLat, actorLng);
    final toStore = group.distanceToStoreKm(actorLat, actorLng);
    final canAccept =
        courier.canAcceptNewDelivery(groupId: group.groupId);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: _shadowSoft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  isGroup
                      ? Icons.grid_view_rounded
                      : (isRestaurant
                          ? Icons.restaurant_rounded
                          : Icons.shopping_bag_rounded),
                  color: AppColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.titleAr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isGroup
                          ? 'طلبات مجمّعة · COD'
                          : 'طلب #${group.orderNumber} · COD',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isGroup ? 'مجموعة' : 'جديد',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          if (isGroup) ...[
            const SizedBox(height: 10),
            ...group.orders.map(
              (order) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    const Icon(Icons.storefront_outlined,
                        size: 15, color: AppColors.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${order.merchantStoreName ?? 'متجر'} · ${order.itemsNameAr}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              group.orders.first.itemsNameAr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 16,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  group.customerAddress,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (toCustomer != null)
                Text(
                  TaxiDistanceCalculator.formatDistanceKm(toCustomer),
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _DeliveryDistanceInfo(
            actorLat: actorLat,
            actorLng: actorLng,
            distanceToCustomerKm: toCustomer,
            distanceToStoreKm: toStore,
          ),
          const SizedBox(height: 12),
          CourierOrderAmountsBreakdown(
            itemsPrice: group.totalItemsPrice,
            deliveryFee: group.totalDeliveryFee,
            collectTotal: group.totalCollectAmount,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy ? null : () => _onReject(courier),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: BorderSide(
                      color: AppColors.error.withValues(alpha: 0.35),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _rejecting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppColors.error,
                          ),
                        )
                      : const Text(
                          'رفض',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _busy
                      ? null
                      : (canAccept
                          ? () => _onAccept(courier)
                          : () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    DeliveryService.busyDeliveryMessage,
                                    style: TextStyle(fontFamily: 'Cairo'),
                                  ),
                                ),
                              );
                            }),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canAccept
                        ? AppColors.accent
                        : const Color(0xFFBDBDBD),
                    disabledBackgroundColor: canAccept
                        ? AppColors.accent.withValues(alpha: 0.72)
                        : const Color(0xFFBDBDBD),
                    foregroundColor: Colors.white,
                    disabledForegroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _accepting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          canAccept
                              ? (isGroup ? 'قبول المجموعة' : 'قبول الطلب')
                              : 'أكمل الطلب النشط أولاً',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeliveryDistanceInfo extends StatelessWidget {
  final double? actorLat;
  final double? actorLng;
  final double? distanceToCustomerKm;
  final double? distanceToStoreKm;

  const _DeliveryDistanceInfo({
    required this.actorLat,
    required this.actorLng,
    required this.distanceToCustomerKm,
    required this.distanceToStoreKm,
  });

  @override
  Widget build(BuildContext context) {
    final hasActor = actorLat != null && actorLng != null;
    if (!hasActor) {
      return const _DistanceChip(
        icon: Icons.straighten,
        label: 'المسافة غير متاحة',
      );
    }

    final rows = <Widget>[];
    if (distanceToStoreKm != null) {
      rows.add(
        _DistanceChip(
          icon: Icons.storefront_outlined,
          label:
              'إلى المتجر: ${TaxiDistanceCalculator.formatDistanceKm(distanceToStoreKm!)}',
        ),
      );
    }
    if (distanceToCustomerKm != null) {
      rows.add(
        _DistanceChip(
          icon: Icons.person_pin_circle_outlined,
          label:
              'إلى الزبون: ${TaxiDistanceCalculator.formatDistanceKm(distanceToCustomerKm!)}',
        ),
      );
    }
    if (rows.isEmpty) {
      return const _DistanceChip(
        icon: Icons.straighten,
        label: 'المسافة غير متاحة',
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: rows,
    );
  }
}

class _DistanceChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _DistanceChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}
