import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../utils/extensions.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/whatsapp_icon.dart';
import '../../chat/utils/chat_navigation.dart';
import '../../courier/providers/courier_provider_context.dart';
import '../services/delivery_service.dart';
import 'delivery_requests_screen.dart';
import 'delivery_shared_widgets.dart';

const _bg = Color(0xFFF2F2F7);
const _shadowSoft = [
  BoxShadow(
    color: Color(0x10000000),
    blurRadius: 18,
    offset: Offset(0, 6),
  ),
];

// ── Screen ───────────────────────────────────────────────────────

class DeliveryActiveScreen extends StatelessWidget {
  const DeliveryActiveScreen({super.key, this.embedded = false});

  /// داخل صفحة رحلاتي: بدون شريط تنقل مكرر.
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final courier = context.watchCourierProvider();
    final grouped = courier.deliveryActiveOrders.groupForCourier();

    final listBody = RefreshIndicator(
      color: AppColors.primary,
      onRefresh: courier.refreshCourierOrders,
      child: grouped.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: const [
                DeliveryEmptyCard(
                  text: 'لا توجد طلبات نشطة حالياً',
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                16,
                embedded ? 8 : 0,
                16,
                28,
              ),
              itemCount: grouped.length + (embedded ? 0 : 1),
              itemBuilder: (context, index) {
                if (!embedded && index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ActiveBanner(count: grouped.length),
                  );
                }
                final groupIndex = embedded ? index : index - 1;
                return DeliveryActiveGroupCard(group: grouped[groupIndex]);
              },
            ),
    );

    if (embedded) {
      return ColoredBox(color: _bg, child: listBody);
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ColoredBox(
        color: _bg,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _ActiveHeader(
                onRefresh: () => courier.refreshCourierOrders(),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(child: listBody),
          ],
        ),
      ),
    );
  }
}

class _ActiveHeader extends StatelessWidget {
  final VoidCallback onRefresh;

  const _ActiveHeader({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'نشطة',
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
            onTap: onRefresh,
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: _shadowSoft,
              ),
              child: const Icon(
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

class _ActiveBanner extends StatelessWidget {
  final int count;

  const _ActiveBanner({required this.count});

  @override
  Widget build(BuildContext context) {
    final label = count == 1
        ? 'لديك توصيل واحد قيد التنفيذ'
        : 'لديك $count توصيلات قيد التنفيذ';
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
            Icons.delivery_dining_rounded,
            color: AppColors.primary,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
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

// ── Active Group Card ────────────────────────────────────────────

class DeliveryActiveGroupCard extends StatelessWidget {
  final CourierGroupedOrder group;

  const DeliveryActiveGroupCard({super.key, required this.group});

  void _openMapToMerchant(BuildContext context, ActiveOrder order) {
    if (order.merchantLatitude != null && order.merchantLongitude != null) {
      AppHelpers.openExternalMapNavigation(
        latitude: order.merchantLatitude!,
        longitude: order.merchantLongitude!,
        travelMode: 'driving',
        context: context,
      );
    }
  }

  void _openMapToCustomer(BuildContext context) {
    if (group.customerLat != null && group.customerLng != null) {
      AppHelpers.openExternalMapNavigation(
        latitude: group.customerLat!,
        longitude: group.customerLng!,
        travelMode: 'driving',
        context: context,
      );
    }
  }

  int get _stepIndex {
    if (group.isReturning) return 2;
    if (group.isDelivered) return 2;
    if (group.allPickedUp) return 2;
    if (group.orders.any((o) =>
        o.deliveryStatusKey == 'picked_up' ||
        o.deliveryStatusKey == 'on_way')) {
      return 1;
    }
    return 1; // accepted → مرحلة الاستلام
  }

  String get _statusLabel {
    if (group.isReturning) return 'إرجاع للمتجر';
    if (group.isOnWay || (group.allPickedUp && group.isOnWay)) {
      return 'في الطريق للزبون';
    }
    if (group.allPickedUp) return 'جاهز للتسليم';
    return group.isSingle ? 'جاري الاستلام' : 'جاري تجميع الطلبات';
  }

  String get _title {
    if (!group.isSingle) return 'مجموعة طلبات (${group.orders.length})';
    final store = group.orders.first.merchantStoreName?.trim();
    if (store != null && store.isNotEmpty) return store;
    return 'طلب #${group.orderNumber}';
  }

  @override
  Widget build(BuildContext context) {
    final courier = context.courierProvider;
    final allPicked = group.allPickedUp;
    final isRestaurant = group.isRestaurantGroup;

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
                  allPicked
                      ? Icons.local_shipping_rounded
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
                      _title,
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
                      group.isSingle
                          ? 'طلب #${group.orderNumber} · COD'
                          : 'طلبات مجمّعة · COD',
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
                  _statusLabel,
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
          const SizedBox(height: 14),
          _ProgressSteps(currentIndex: _stepIndex),
          const SizedBox(height: 14),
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
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          CourierOrderAmountsBreakdown(
            itemsPrice: group.totalItemsPrice,
            deliveryFee: group.totalDeliveryFee,
            collectTotal: group.totalCollectAmount,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _OutlineAction(
                  icon: Icons.phone_rounded,
                  label: 'اتصال',
                  onTap: () {
                    final phone = group.customerPhone.trim();
                    if (phone.isEmpty) return;
                    AppHelpers.makePhoneCall(phone);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _OutlineAction(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'محادثة',
                  onTap: () => ChatNavigation.openOrderChat(
                    context,
                    orderId: group.orders.first.id,
                    otherPartyName: group.customerName,
                    receiverPhone: group.customerPhone,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _OutlineAction(
                  icon: Icons.chat,
                  iconWidget: const WhatsAppIcon(size: 18),
                  label: 'واتساب',
                  onTap: () {
                    final phone = group.customerPhone.trim();
                    if (phone.isEmpty) return;
                    AppHelpers.launchWhatsApp(
                      phone,
                      'مرحباً، أنا مندوب توصيل طلب #${group.orderNumber} من تطبيق الغيث.',
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _openMapToCustomer(context),
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text(
              'موقع الزبون على الخريطة',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: BorderSide(
                color: AppColors.primary.withValues(alpha: 0.35),
              ),
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (group.isReturning)
            _ReturnToMerchantBlock(
              onMap: () {
                final order = group.orders.first;
                _openMapToMerchant(context, order);
              },
            )
          else if (!allPicked) ...[
            Text(
              group.isSingle ? 'استلام من المتجر' : 'مرحلة التجميع',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 13,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 8),
            ...group.orders.map(
              (order) => _PickupOrderBlock(
                order: order,
                onMap: () => _openMapToMerchant(context, order),
                onPickedUp: () async {
                  try {
                    await courier.markDeliveryPickedUp(order.id);
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'خطأ: $e',
                            style: const TextStyle(fontFamily: 'Cairo'),
                          ),
                        ),
                      );
                    }
                  }
                },
                onChatMerchant: () {
                  final phone = order.merchantPhone?.trim() ?? '';
                  if (phone.isEmpty) return;
                  ChatNavigation.openOrderChat(
                    context,
                    orderId: order.id,
                    otherPartyName: order.merchantStoreName ?? 'التاجر',
                    receiverPhone: phone,
                  );
                },
              ),
            ),
          ] else
            _CustomerDeliveryBlock(
              group: group,
              onMap: () => _openMapToCustomer(context),
              onStartTrip: () async {
                try {
                  await courier.markDeliveryOnTheWay(group.orders.first.id);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'خطأ: $e',
                          style: const TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                    );
                  }
                }
              },
              onComplete: () async {
                try {
                  await courier.markDeliveryCompleted(group.orders.first.id);
                  if (context.mounted) {
                    _showCourierRatingDialog(context, courier);
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'خطأ: $e',
                          style: const TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                    );
                  }
                }
              },
            ),
          if (!group.isDelivered && !group.isReturning) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => _confirmCancelDelivery(context),
              icon: const Icon(Icons.close_rounded, size: 18),
              label: const Text(
                'إلغاء التوصيل',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFC62828),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmCancelDelivery(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text(
              'إلغاء التوصيل',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
            content: const Text(
              'لن يُلغى طلب الزبون. سيُعاد الطلب إلى قائمة التوصيل ويُعرض على مندوبين وكباتن آخرين، ولن يصلك هذا الطلب مجدداً.',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text(
                  'تراجع',
                  style: TextStyle(fontFamily: 'Cairo'),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text(
                  'إلغاء التوصيل',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFC62828),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (confirmed != true || !context.mounted) return;

    final courier = context.courierProvider;
    try {
      if (group.groupId != null) {
        await courier.cancelAssignedDeliveryGroup(group.groupId!);
      } else {
        await courier.cancelAssignedDelivery(group.orders.first.id);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تم إلغاء التوصيل. سيُعرض الطلب على مندوبين آخرين.',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تعذر إلغاء التوصيل: $e',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
      }
    }
  }
}

class _ProgressSteps extends StatelessWidget {
  final int currentIndex;

  const _ProgressSteps({required this.currentIndex});

  @override
  Widget build(BuildContext context) {
    const labels = ['قبول', 'استلام', 'تسليم'];
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: i <= currentIndex
                    ? AppColors.primary.withValues(alpha: 0.35)
                    : const Color(0xFFE5E5EA),
              ),
            ),
          _StepPill(
            label: labels[i],
            done: i < currentIndex,
            current: i == currentIndex,
          ),
        ],
      ],
    );
  }
}

class _StepPill extends StatelessWidget {
  final String label;
  final bool done;
  final bool current;

  const _StepPill({
    required this.label,
    required this.done,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    final bg = done
        ? AppColors.primary
        : current
            ? AppColors.accent
            : const Color(0xFFF2F2F7);
    final fg = done || current ? Colors.white : AppColors.textSecondary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (done) ...[
            const Icon(Icons.check_rounded, size: 14, color: Colors.white),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _OutlineAction extends StatelessWidget {
  final IconData icon;
  final Widget? iconWidget;
  final String label;
  final VoidCallback onTap;

  const _OutlineAction({
    required this.icon,
    this.iconWidget,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: iconWidget ?? Icon(icon, size: 18),
      label: Text(
        label,
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w800,
        ),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: BorderSide(color: AppColors.primary.withValues(alpha: 0.3)),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }
}

class _ReturnToMerchantBlock extends StatelessWidget {
  final VoidCallback onMap;

  const _ReturnToMerchantBlock({
    required this.onMap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFCC80)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'ألغى الزبون الطلب',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 15,
              color: Color(0xFFE65100),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'أرجع المنتج أو الطعام للمتجر. بعد التسليم يؤكد التاجر استلام الإرجاع.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              height: 1.45,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onMap,
            icon: const Icon(Icons.storefront_outlined, size: 18),
            label: const Text(
              'خريطة المتجر للإرجاع',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: BorderSide(
                color: AppColors.primary.withValues(alpha: 0.35),
              ),
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PickupOrderBlock extends StatelessWidget {
  final ActiveOrder order;
  final VoidCallback onMap;
  final VoidCallback onPickedUp;
  final VoidCallback onChatMerchant;

  const _PickupOrderBlock({
    required this.order,
    required this.onMap,
    required this.onPickedUp,
    required this.onChatMerchant,
  });

  @override
  Widget build(BuildContext context) {
    final picked = order.deliveryStatusKey == 'picked_up' ||
        order.deliveryStatusKey == 'on_way' ||
        order.deliveryStatusKey == 'delivered';
    final hasMerchantPhone =
        (order.merchantPhone?.trim().isNotEmpty ?? false);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: picked
            ? const Color(0xFFE8F5E9)
            : AppColors.primary.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: picked
              ? Colors.green.withValues(alpha: 0.25)
              : AppColors.primary.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                picked ? Icons.check_circle_rounded : Icons.storefront_rounded,
                color: picked ? Colors.green : AppColors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.merchantStoreName ?? 'متجر',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                        decoration: picked ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    Text(
                      order.itemsNameAr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!picked && hasMerchantPhone)
                IconButton(
                  onPressed: onChatMerchant,
                  icon: const Icon(
                    Icons.chat_bubble_outline_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
            ],
          ),
          if (!picked) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onMap,
              icon: const Icon(Icons.map_outlined, size: 18),
              label: const Text(
                'فتح الخريطة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: BorderSide(
                  color: AppColors.primary.withValues(alpha: 0.35),
                ),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: onPickedUp,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'تم الاستلام من المتجر',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CustomerDeliveryBlock extends StatelessWidget {
  final CourierGroupedOrder group;
  final VoidCallback onMap;
  final VoidCallback onStartTrip;
  final VoidCallback onComplete;

  const _CustomerDeliveryBlock({
    required this.group,
    required this.onMap,
    required this.onStartTrip,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final onWay = group.isOnWay;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.person_rounded, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  group.customerName,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            group.customerAddress,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12.5,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          if (!onWay)
            ElevatedButton(
              onPressed: onStartTrip,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'بدء التحرك للزبون',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                ),
              ),
            )
          else ...[
            OutlinedButton.icon(
              onPressed: onMap,
              icon: const Icon(Icons.map_outlined, size: 18),
              label: const Text(
                'فتح الخريطة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: BorderSide(
                  color: AppColors.primary.withValues(alpha: 0.35),
                ),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: onComplete,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'تسليم وتحصيل ${group.totalCollectAmount.toPrice()} د.ع',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> _showCourierRatingDialog(
  BuildContext context,
  DeliveryService courier,
) async {
  var selected = 5;
  var submitting = false;
  final commentController = TextEditingController();

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: const Text(
                'قيّم المندوب',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 1; i <= 5; i++)
                        IconButton(
                          onPressed: submitting
                              ? null
                              : () => setDialogState(() => selected = i),
                          icon: Icon(
                            i <= selected
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: Colors.amber,
                            size: 34,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: commentController,
                    maxLines: 3,
                    maxLength: 200,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: 'ملاحظة اختيارية عن خدمة المندوب...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text(
                    'إلغاء',
                    style: TextStyle(fontFamily: 'Cairo'),
                  ),
                ),
                ElevatedButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          setDialogState(() => submitting = true);
                          try {
                            await ApiClient.instance
                                .post('/db/rate-courier', body: {
                              'courierPhone': courier.courierPhone,
                              'rating': selected,
                              'comment': commentController.text.trim(),
                            });
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop();
                            }
                          } catch (_) {
                            setDialogState(() => submitting = false);
                            if (dialogContext.mounted) {
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'تعذر إرسال التقييم',
                                    style: TextStyle(fontFamily: 'Cairo'),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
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
                          'إرسال التقييم',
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

  commentController.dispose();
}
