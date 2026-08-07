import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../core/orders/order_adjustment.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../utils/extensions.dart';
import '../../courier/providers/courier_provider_context.dart';
import 'delivery_shared_widgets.dart';

const _bg = Color(0xFFF2F2F7);
const _shadowSoft = [
  BoxShadow(
    color: Color(0x10000000),
    blurRadius: 18,
    offset: Offset(0, 6),
  ),
];

class DeliveryCompletedScreen extends StatelessWidget {
  const DeliveryCompletedScreen({super.key, this.embedded = false});

  /// داخل صفحة رحلاتي: بدون شريط تنقل مكرر.
  final bool embedded;

  int _todayCompletedCount(List<ActiveOrder> orders) {
    final now = DateTime.now();
    return orders.where((order) {
      final raw = order.deliveredAt?.trim();
      if (raw == null || raw.isEmpty) return false;
      final parsed = DateTime.tryParse(raw);
      if (parsed == null) return false;
      final local = parsed.toLocal();
      return local.year == now.year &&
          local.month == now.month &&
          local.day == now.day;
    }).length;
  }

  @override
  Widget build(BuildContext context) {
    final courier = context.watchCourierProvider();
    final orders = [...courier.deliveryCompletedOrders]..sort((a, b) {
          final da = DateTime.tryParse(a.deliveredAt ?? a.createdAt ?? '');
          final db = DateTime.tryParse(b.deliveredAt ?? b.createdAt ?? '');
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return db.compareTo(da);
        });
    final todayCount = _todayCompletedCount(orders);
    final todayEarnings = courier.courierTodayEarnings;

    final list = RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () => courier.refreshCourierOrders(),
      child: orders.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: const [
                DeliveryEmptyCard(text: 'لا توجد طلبات مكتملة بعد'),
              ],
            )
          : ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, embedded ? 8 : 0, 16, 28),
              children: [
                if (!embedded) ...[
                  _TodaySummaryBanner(
                    count: todayCount,
                    earnings: todayEarnings,
                  ),
                  const SizedBox(height: 12),
                ],
                ...orders.map(
                  (order) => DeliveryCompletedCard(order: order),
                ),
              ],
            ),
    );

    if (embedded) {
      return ColoredBox(color: _bg, child: list);
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ColoredBox(
        color: _bg,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _CompletedHeader(
                onRefresh: () => courier.refreshCourierOrders(),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(child: list),
          ],
        ),
      ),
    );
  }
}

class _CompletedHeader extends StatelessWidget {
  final VoidCallback onRefresh;

  const _CompletedHeader({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'مكتملة',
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

class _TodaySummaryBanner extends StatelessWidget {
  final int count;
  final int earnings;

  const _TodaySummaryBanner({
    required this.count,
    required this.earnings,
  });

  @override
  Widget build(BuildContext context) {
    final countLabel = count == 0
        ? 'لا توجد توصيلات مكتملة اليوم'
        : count == 1
            ? 'اليوم توصيلة واحدة مكتملة'
            : 'اليوم $count توصيلات مكتملة';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5E9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.green.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF2E7D32),
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              countLabel,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFF2E7D32),
              ),
            ),
          ),
          Text(
            'أجور اليوم ${earnings.toPrice()} د.ع',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: AppColors.accentDark,
            ),
          ),
        ],
      ),
    );
  }
}

class DeliveryCompletedCard extends StatelessWidget {
  final ActiveOrder order;

  const DeliveryCompletedCard({super.key, required this.order});

  String _deliveredLabel() {
    final raw = order.deliveredAt?.trim();
    if (raw == null || raw.isEmpty) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return 'تم التسليم: $raw';
    final local = parsed.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final time = DateFormat('h:mm a', 'ar').format(local);
    if (day == today) return 'اليوم $time';
    if (day == today.subtract(const Duration(days: 1))) {
      return 'أمس $time';
    }
    return DateFormat('d MMM · h:mm a', 'ar').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final deliveryFee = resolveOrderDeliveryFee(order);
    final store = order.merchantStoreName?.trim();
    final title = (store != null && store.isNotEmpty)
        ? store
        : 'طلب #${order.orderNumber}';
    final when = _deliveredLabel();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: _shadowSoft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF2E7D32),
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      when.isNotEmpty
                          ? 'طلب #${order.orderNumber} · $when'
                          : 'طلب #${order.orderNumber}',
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
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'مكتمل',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF2E7D32),
                  ),
                ),
              ),
            ],
          ),
          if (order.addressAr.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 15,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    order.addressAr,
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
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'أجور التوصيل',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Text(
                '${deliveryFee.toPrice()} د.ع',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          if (order.customerNameAr.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0xFFF0F0F3)),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.person_outline_rounded,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    order.customerNameAr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  'تحصيل ${resolveOrderCodCollectAmount(order).toPrice()} د.ع',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF2E7D32),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
