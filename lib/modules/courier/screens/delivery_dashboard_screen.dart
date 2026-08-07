import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../providers/app_shell_context.dart';
import '../../../utils/courier_profile_fields.dart';
import '../../../widgets/app_image.dart';
import '../../common/screens/notifications_screen.dart';
import '../../courier/providers/courier_provider_context.dart';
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

class DeliveryDashboardScreen extends StatelessWidget {
  const DeliveryDashboardScreen({super.key});

  int _todayCompletedCount(List<ActiveOrder> completed) {
    final now = DateTime.now();
    return completed.where((order) {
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
    final shell = context.watchShellProvider();
    final groupedIncoming = courier.deliveryIncomingOrders.groupForCourier();
    final active = courier.deliveryActiveOrders.length;
    final done = courier.deliveryCompletedOrders.length;
    final todayDone = _todayCompletedCount(courier.deliveryCompletedOrders);
    final rating = courier.courierRating;
    final ratingLabel =
        rating > 0 ? rating.toStringAsFixed(1) : '—';
    final isAvailable = courier.isCourierAvailable;
    final profile = courier.courierProfile ?? const {};
    final profileImage = CourierProfileFields.profileImage(profile);
    final unread = shell.unreadNotificationCount;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ColoredBox(
        color: _bg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _HeaderBar(
              unreadCount: unread,
              onNotifications: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const NotificationsScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 14),
            _HeroCard(
              name: courier.deliveryCourierName,
              isAvailable: isAvailable,
              todayDeliveries: todayDone,
              ratingLabel: ratingLabel,
              profileImage: profileImage.isNotEmpty ? profileImage : null,
              onToggleAvailability: () async {
                try {
                  await courier.setCourierAvailability(!isAvailable);
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'تعذر تحديث حالة التوفر',
                        style: TextStyle(fontFamily: 'Cairo'),
                      ),
                    ),
                  );
                }
              },
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    label: 'جديدة',
                    value: '${groupedIncoming.length}',
                    color: AppColors.accent,
                    icon: Icons.receipt_long_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    label: 'نشطة',
                    value: '$active',
                    color: AppColors.primary,
                    icon: Icons.schedule_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    label: 'مكتملة',
                    value: '$done',
                    color: const Color(0xFF2E7D32),
                    icon: Icons.check_circle_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'طلبات جديدة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    shell.requestTabForRole('delivery', 1);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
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
            const SizedBox(height: 8),
            if (groupedIncoming.isEmpty)
              const DeliveryEmptyCard(
                text: 'لا توجد طلبات جديدة من المطاعم أو التسوق الآن',
              )
            else
              ...groupedIncoming
                  .take(3)
                  .map((group) => DeliveryGroupCard(group: group)),
          ],
        ),
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  final int unreadCount;
  final VoidCallback onNotifications;

  const _HeaderBar({
    required this.unreadCount,
    required this.onNotifications,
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
                'الرئيسية',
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
            onTap: onNotifications,
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: _shadowSoft,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Icon(
                    Icons.notifications_none_rounded,
                    color: AppColors.primary,
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE53935),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          unreadCount > 99 ? '99+' : '$unreadCount',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  final String name;
  final bool isAvailable;
  final int todayDeliveries;
  final String ratingLabel;
  final String? profileImage;
  final VoidCallback onToggleAvailability;

  const _HeroCard({
    required this.name,
    required this.isAvailable,
    required this.todayDeliveries,
    required this.ratingLabel,
    required this.profileImage,
    required this.onToggleAvailability,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            AppColors.primary,
            AppColors.primaryDark,
            Color(0xFF0A3A42),
          ],
        ),
        boxShadow: _shadowSoft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(
                    color: AppColors.accent.withValues(alpha: 0.55),
                    width: 2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: profileImage != null
                    ? AppImage(
                        imageData: profileImage,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                      )
                    : const Icon(
                        Icons.delivery_dining_rounded,
                        color: AppColors.primary,
                        size: 32,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مرحباً $name',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'مندوب توصيل · مطاعم وتسوق',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: onToggleAvailability,
                          borderRadius: BorderRadius.circular(20),
                          child: Ink(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isAvailable
                                  ? AppColors.accent
                                  : Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(20),
                              border: isAvailable
                                  ? null
                                  : Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.35),
                                    ),
                            ),
                            child: Text(
                              isAvailable ? 'متاح الآن' : 'غير متاح',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: isAvailable
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _HeroChip(
                  icon: Icons.calendar_today_rounded,
                  label: 'اليوم $todayDeliveries توصيلات',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _HeroChip(
                  icon: Icons.star_rounded,
                  label: 'تقييم $ratingLabel',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _HeroChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.accent),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: _shadowSoft,
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
