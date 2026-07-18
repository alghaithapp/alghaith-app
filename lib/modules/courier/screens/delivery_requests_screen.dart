import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../../models/app_models.dart';
import '../../courier/providers/courier_provider_context.dart';
import '../../../core/orders/order_adjustment.dart';
import '../../../core/theme/app_colors.dart';
import '../../taxi/utils/taxi_distance_calculator.dart';
import 'delivery_shared_widgets.dart';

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
  bool get allPickedUp => orders.every((o) =>
      o.deliveryStatusKey == 'picked_up' ||
      o.deliveryStatusKey == 'on_way' ||
      o.deliveryStatusKey == 'delivered');
  bool get isOnWay => orders.any((o) => o.deliveryStatusKey == 'on_way');
  bool get isDelivered =>
      orders.every((o) => o.deliveryStatusKey == 'delivered');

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

  @override
  Widget build(BuildContext context) {
    final courier = context.watchCourierProvider();
    final grouped = courier.deliveryIncomingOrders.groupForCourier(
      sortByActorLat: _actorLat,
      sortByActorLng: _actorLng,
    );

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: CupertinoNavigationBar(
        middle: const Text(
          'الطلبات الواردة',
          style: TextStyle(fontWeight: FontWeight.bold, fontFamily: 'Cairo'),
        ),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () async {
            try {
              await courier.refreshCourierOrders();
              await _loadActorLocation();
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('خطأ: $e', style: const TextStyle(fontFamily: 'Cairo'))),
                );
              }
            }
          },
          child: const Icon(CupertinoIcons.refresh, size: 22),
        ),
        border: null,
      ),
      child: SafeArea(
        child: grouped.isEmpty
            ? const DeliveryEmptyCard(
                text: 'لا توجد طلبات جاهزة للتوصيل حالياً',
              )
            : RefreshIndicator(
                onRefresh: () async {
                  try {
                    await courier.refreshCourierOrders();
                    await _loadActorLocation();
                  } catch (e) {
                    // SnackBar skipped in RefreshIndicator context
                  }
                },
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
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
    );
  }
}

// ── Group Card ───────────────────────────────────────────────────

class DeliveryGroupCard extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final courier = context.courierProvider;
    final count = group.orders.length;
    final isGroup = !group.isSingle;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                  isGroup
                      ? CupertinoIcons.square_grid_2x2_fill
                      : CupertinoIcons.bag_fill,
                  color: AppColors.accent,
                  size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isGroup
                      ? 'مجموعة طلبات ($count)'
                      : 'طلب #${group.orderNumber}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Cairo',
                      fontSize: 18),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'COD',
                  style: TextStyle(
                    color: Colors.green,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Cairo',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...group.orders.map((order) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Icon(Icons.store, size: 16, color: Colors.grey),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${order.merchantStoreName ?? 'متجر'} · ${order.itemsNameAr}',
                        style:
                            const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              )),
          const Divider(height: 24),
          Row(
            children: [
              const Icon(CupertinoIcons.location_solid,
                  size: 16, color: Colors.grey),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  group.customerAddress,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    color: Colors.grey,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _DeliveryDistanceInfo(
            actorLat: actorLat,
            actorLng: actorLng,
            distanceToCustomerKm:
                group.distanceToCustomerKm(actorLat, actorLng),
            distanceToStoreKm: group.distanceToStoreKm(actorLat, actorLng),
          ),
          const SizedBox(height: 14),
          CourierOrderAmountsBreakdown(
            itemsPrice: group.totalItemsPrice,
            deliveryFee: group.totalDeliveryFee,
            collectTotal: group.totalCollectAmount,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: CupertinoButton(
                  padding: EdgeInsets.zero,
                  color: Colors.red.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  onPressed: () async {
                    try {
                      if (group.groupId != null) {
                        await courier.rejectDeliveryGroup(group.groupId!);
                      } else {
                        await courier.rejectDeliveryOrder(group.orders.first.id);
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('خطأ: $e', style: const TextStyle(fontFamily: 'Cairo'))),
                        );
                      }
                    }
                  },
                  child: const Text('رفض',
                      style: TextStyle(
                          color: Colors.red,
                          fontSize: 14,
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: CupertinoButton(
                  padding: EdgeInsets.zero,
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(12),
                  onPressed: () async {
                    try {
                      if (group.groupId != null) {
                        await courier.acceptDeliveryGroup(group.groupId!);
                      } else {
                        await courier.acceptDeliveryOrder(group.orders.first.id);
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('خطأ: $e', style: const TextStyle(fontFamily: 'Cairo'))),
                        );
                      }
                    }
                  },
                  child: const Text('قبول المجموعة وتوصيلها',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold)),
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
    if (distanceToCustomerKm != null) {
      rows.add(
        _DistanceChip(
          icon: Icons.person_pin_circle_outlined,
          label:
              'إلى الزبون: ${TaxiDistanceCalculator.formatDistanceKm(distanceToCustomerKm!)}',
        ),
      );
    }
    if (distanceToStoreKm != null) {
      rows.add(
        _DistanceChip(
          icon: Icons.storefront_outlined,
          label:
              'إلى المتجر: ${TaxiDistanceCalculator.formatDistanceKm(distanceToStoreKm!)}',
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
        color: const Color(0xFFEEF5FF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF1565C0)),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1565C0),
            ),
          ),
        ],
      ),
    );
  }
}
