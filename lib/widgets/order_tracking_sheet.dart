import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../modules/marketplace/providers/customer_checkout_context.dart';
import '../utils/merchant_service_labels.dart';

class OrderTrackingSheet extends StatefulWidget {
  final ActiveOrder order;

  const OrderTrackingSheet({
    super.key,
    required this.order,
  });

  @override
  State<OrderTrackingSheet> createState() => _OrderTrackingSheetState();
}

class _OrderTrackingSheetState extends State<OrderTrackingSheet> {
  Timer? _timer;
  ActiveOrder? _liveOrder;

  @override
  void initState() {
    super.initState();
    _liveOrder = widget.order;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.checkoutProvider.refreshOrders();
      if (!mounted) return;
      _syncLiveOrder();
    });
    _timer = Timer.periodic(const Duration(seconds: 15), (_) async {
      await context.checkoutProvider.refreshOrders();
      if (!mounted) return;
      _syncLiveOrder();
    });
  }

  void _syncLiveOrder() {
    final updated = context.checkoutProvider.orders.firstWhere(
          (order) => order.id == widget.order.id,
          orElse: () => _liveOrder ?? widget.order,
        );
    setState(() => _liveOrder = updated);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final order = _liveOrder ?? widget.order;
    final steps = _buildSteps(order);
    final eta = _etaLabel(order);
    final checkout = context.checkoutProvider;

    return CupertinoActionSheet(
      title: Text(
        'تتبع الطلب #${order.orderNumber}',
        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
      ),
      message: Column(
        children: [
          if (order.statusKey == 'adjustment_pending') ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'عدّلت الإدارة الطلب',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFE65100),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...order.lineItems.map(
                    (item) => Text(
                      '${item.isAvailable ? '✓' : '✗'} ${item.nameAr}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        decoration:
                            item.isAvailable ? null : TextDecoration.lineThrough,
                        color: item.isAvailable ? Colors.black87 : Colors.grey,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'المبلغ الجديد: ${order.price} د.ع',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: CupertinoButton.filled(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    onPressed: () async {
                      final ok = await checkout.respondToOrderAdjustment(
                        order.id,
                        approve: true,
                      );
                      if (!context.mounted) return;
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok ? 'تم قبول الطلب المعدّل.' : 'تعذر قبول التعديل.',
                          ),
                        ),
                      );
                    },
                    child: const Text('موافقة'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    color: CupertinoColors.systemRed,
                    onPressed: () async {
                      final ok = await checkout.respondToOrderAdjustment(
                        order.id,
                        approve: false,
                      );
                      if (!context.mounted) return;
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok ? 'تم إلغاء الطلب.' : 'تعذر رفض التعديل.',
                          ),
                        ),
                      );
                    },
                    child: const Text('رفض', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (order.statusKey == 'return_pending') ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'أُلغي الطلب. المندوب يرجع المنتج أو الطعام للمتجر.',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFE65100),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if ((order.assignedCourierName ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'المندوب: ${order.assignedCourierName}',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
            ),
          ],
          if (eta != null) ...[
            const SizedBox(height: 6),
            Text(
              eta,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                color: Colors.deepOrange,
              ),
            ),
          ],
          const SizedBox(height: 16),
          ...steps,
        ],
      ),
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(context),
        child: const Text('إغلاق'),
      ),
    );
  }

  List<Widget> _buildSteps(ActiveOrder order) {
    final doneUntil = _doneIndex(order);

    final labels = [
      (
        'تم استلام الطلب',
        'الإدارة تستلم طلبك',
      ),
      (
        'قيد التحضير',
        'الإدارة تجهّز الطلب',
      ),
      (
        'المندوب في الطريق',
        order.deliveryStatusAr ?? 'جاري التوصيل',
      ),
      (
        'تم التسليم',
        order.codConfirmed ? 'تم الدفع نقداً' : 'بانتظار التسليم',
      ),
    ];

    return List.generate(labels.length, (index) {
      final isDone = index <= doneUntil;
      final isActive = index == doneUntil + 1;
      final deliveryStep = index == 2 ? _deliveryStepLabel(order) : null;
      return _TimelineStep(
        title: deliveryStep?.$1 ?? labels[index].$1,
        subtitle: deliveryStep?.$2 ?? labels[index].$2,
        isDone: isDone,
        isActive: isActive,
      );
    });
  }

  int _doneIndex(ActiveOrder order) {
    final dKey = order.deliveryStatusKey;
    final sKey = order.statusKey;

    if (sKey == 'return_pending' ||
        dKey == 'returning' ||
        dKey == 'return_arrived') {
      return 2;
    }
    if (const {'completed', 'delivered', 'done'}.contains(dKey) ||
        const {'completed', 'delivered', 'done'}.contains(sKey)) {
      return 3;
    }
    if (dKey == 'on_way') return 2;
    if (const {'picked_up', 'accepted'}.contains(dKey)) return 1;
    if (dKey == 'waiting' || sKey == 'delivering') return 1;
    if (const {'preparing', 'waiting', 'accepted'}.contains(sKey)) {
      return 0;
    }
    return -1;
  }

  (String, String) _deliveryStepLabel(ActiveOrder order) {
    switch (order.deliveryStatusKey) {
      case 'waiting':
        return (
          'بانتظار مندوب التوصيل',
          order.deliveryStatusAr ??
              (merchantOrdersManagedByAdmin
                  ? 'تعمل الإدارة على تجهيز توصيل طلبك'
                  : 'سيظهر الطلب للمندوبين المتاحين'),
        );
      case 'accepted':
        return (
          'المندوب في الطريق للمتجر',
          order.deliveryStatusAr ?? 'المندوب متجه لاستلام الطلب',
        );
      case 'picked_up':
        return (
          'تم استلام الطلب من المتجر',
          order.deliveryStatusAr ?? 'المندوب استلم الطلب',
        );
      case 'on_way':
        return (
          'المندوب في الطريق إليك',
          order.deliveryStatusAr ?? 'جاري التوصيل',
        );
      case 'returning':
      case 'return_arrived':
        return (
          'إرجاع للمتجر',
          order.deliveryStatusAr ?? 'المندوب يرجع الطلب للمتجر',
        );
      default:
        return (
          'التوصيل',
          order.deliveryStatusAr ?? 'بانتظار تجهيز الطلب',
        );
    }
  }

  String? _etaLabel(ActiveOrder order) {
    if (order.estimatedArrivalMinutes != null &&
        const {'on_way', 'picked_up', 'accepted'}.contains(order.deliveryStatusKey)) {
      return 'الوصول المتوقع: ~${order.estimatedArrivalMinutes} دقيقة';
    }
    if (order.estimatedArrivalAt != null) {
      return 'الوصول المتوقع: ${order.estimatedArrivalAt}';
    }
    return null;
  }
}

class _TimelineStep extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isDone;
  final bool isActive;

  const _TimelineStep({
    required this.title,
    required this.subtitle,
    required this.isDone,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    final color = isDone
        ? Colors.green
        : isActive
            ? AppColors.accent
            : CupertinoColors.systemGrey4;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Icon(
            isDone
                ? CupertinoIcons.checkmark_circle_fill
                : isActive
                    ? CupertinoIcons.location_solid
                    : CupertinoIcons.circle,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    color: isDone || isActive
                        ? CupertinoColors.black
                        : CupertinoColors.systemGrey,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: CupertinoColors.systemGrey,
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
