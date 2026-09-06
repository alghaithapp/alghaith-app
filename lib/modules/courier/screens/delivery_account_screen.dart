import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../providers/app_provider.dart';
import '../../../providers/app_shell_context.dart';
import '../../../utils/account_role_switch.dart';
import '../../../utils/courier_profile_fields.dart';
import '../../../widgets/app_image.dart';
import '../../chat/services/chat_service.dart';
import '../../common/screens/notifications_screen.dart';
import '../../common/screens/operator_setup_screen.dart';
import '../../courier/providers/courier_provider_context.dart';
import '../../merchant/screens/merchant_chat_inbox_screen.dart';
import 'delivery_earnings_screen.dart';

const _bg = Color(0xFFF2F2F7);
const _shadowSoft = [
  BoxShadow(
    color: Color(0x10000000),
    blurRadius: 18,
    offset: Offset(0, 6),
  ),
];

class DeliveryAccountScreen extends StatefulWidget {
  const DeliveryAccountScreen({super.key});

  @override
  State<DeliveryAccountScreen> createState() => _DeliveryAccountScreenState();
}

class _DeliveryAccountScreenState extends State<DeliveryAccountScreen> {
  bool _togglingAvailability = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final shell = context.watchShellProvider();
    final courier = context.watchCourierProvider();
    final profile = courier.courierProfile ?? const {};
    final isAvailable = courier.isCourierAvailable;
    final profileImage = CourierProfileFields.profileImage(profile);
    final unread = shell.unreadNotificationCount;
    final docs = <({String ref, String label})>[
      if (CourierProfileFields.vehicleImage(profile).isNotEmpty)
        (
          ref: CourierProfileFields.vehicleImage(profile),
          label: 'الدراجة',
        ),
      if (CourierProfileFields.residenceCardImage(profile).isNotEmpty)
        (
          ref: CourierProfileFields.residenceCardImage(profile),
          label: 'بطاقة السكن',
        ),
      if (CourierProfileFields.idFrontImage(profile).isNotEmpty)
        (
          ref: CourierProfileFields.idFrontImage(profile),
          label: 'الموحدة (1)',
        ),
      if (CourierProfileFields.idBackImage(profile).isNotEmpty)
        (
          ref: CourierProfileFields.idBackImage(profile),
          label: 'الموحدة (2)',
        ),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ColoredBox(
        color: _bg,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _AccountHeader(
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
              isBusy: _togglingAvailability,
              profileImage: profileImage.isNotEmpty ? profileImage : null,
              onEdit: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        const OperatorSetupScreen(role: 'delivery'),
                  ),
                );
              },
              onToggleAvailability: () async {
                if (_togglingAvailability) return;
                setState(() => _togglingAvailability = true);
                try {
                  await courier.setCourierAvailability(!isAvailable);
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'حدث خطأ: $e',
                        style: const TextStyle(fontFamily: 'Cairo'),
                      ),
                    ),
                  );
                } finally {
                  if (mounted) {
                    setState(() => _togglingAvailability = false);
                  }
                }
              },
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: DeliveryStatCard(
                    label: 'جديدة',
                    value: '${courier.deliveryIncomingOrders.length}',
                    color: AppColors.accent,
                    icon: Icons.receipt_long_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DeliveryStatCard(
                    label: 'نشطة',
                    value: '${courier.deliveryActiveOrders.length}',
                    color: AppColors.primary,
                    icon: Icons.schedule_rounded,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DeliveryStatCard(
                    label: 'مكتملة',
                    value: '${courier.deliveryCompletedOrders.length}',
                    color: const Color(0xFF2E7D32),
                    icon: Icons.check_circle_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const _SectionLabel('إدارة الحساب'),
            const SizedBox(height: 8),
            _MenuGroup(
              children: [
                DeliveryNavigationCard(
                  icon: Icons.swap_horiz_rounded,
                  iconColor: AppColors.primary,
                  title: 'تبديل بين الحسابات',
                  subtitle: 'الزبون أو المندوب أو التكسي',
                  onTap: () => showRoleSwitcher(context, app),
                  grouped: true,
                ),
                DeliveryNavigationCard(
                  icon: Icons.chat_bubble_outline_rounded,
                  iconColor: AppColors.primary,
                  title: 'المحادثات',
                  subtitle: 'محادثاتك مع الزبائن والطلبات',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ChatInboxScreen(),
                      ),
                    );
                  },
                  grouped: true,
                  trailing: FutureBuilder<int>(
                    future: ChatService.fetchUnreadCount(),
                    builder: (context, snapshot) {
                      final count = snapshot.data ?? 0;
                      if (count <= 0) return const SizedBox.shrink();
                      return Container(
                        margin: const EdgeInsetsDirectional.only(end: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE53935),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          count > 99 ? '99+' : '$count',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                DeliveryNavigationCard(
                  icon: Icons.payments_rounded,
                  iconColor: AppColors.primary,
                  title: 'شاشة الأرباح',
                  subtitle: 'تفاصيل الأرباح اليومية والأسبوعية',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const DeliveryEarningsScreen(),
                      ),
                    );
                  },
                  grouped: true,
                  showDivider: false,
                ),
              ],
            ),
            const SizedBox(height: 18),
            const _SectionLabel('بيانات السكن والوثائق'),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: _shadowSoft,
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  DeliveryInfoTile(
                    label: 'عنوان السكن',
                    value: CourierProfileFields.homeAddress(profile).isNotEmpty
                        ? CourierProfileFields.homeAddress(profile)
                        : '—',
                  ),
                  DeliveryInfoTile(
                    label: 'المحافظة',
                    value: CourierProfileFields.governorate(profile).isNotEmpty
                        ? CourierProfileFields.governorate(profile)
                        : '—',
                  ),
                  DeliveryInfoTile(
                    label: 'القضاء',
                    value: CourierProfileFields.district(profile).isNotEmpty
                        ? CourierProfileFields.district(profile)
                        : '—',
                  ),
                  DeliveryInfoTile(
                    label: 'المنطقة',
                    value: CourierProfileFields.locality(profile).isNotEmpty
                        ? CourierProfileFields.locality(profile)
                        : (CourierProfileFields.area(profile).isNotEmpty
                            ? CourierProfileFields.area(profile)
                            : '—'),
                  ),
                  DeliveryInfoTile(
                    label: 'اسم المختار',
                    value: CourierProfileFields.mukhtarName(profile).isNotEmpty
                        ? CourierProfileFields.mukhtarName(profile)
                        : '—',
                    showDivider: false,
                  ),
                ],
              ),
            ),
            if (docs.isNotEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 108,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    return _DocPreview(ref: doc.ref, label: doc.label);
                  },
                ),
              ),
            ],
            const SizedBox(height: 18),
            DeliveryLogoutCard(
              onTap: () {
                showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text(
                      'تأكيد الخروج',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    content: const Text(
                      'هل تريد تسجيل الخروج من حساب المندوب؟',
                      style: TextStyle(fontFamily: 'Cairo'),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text(
                          'إلغاء',
                          style: TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          app.resetAll();
                        },
                        child: const Text(
                          'تسجيل الخروج',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w800,
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountHeader extends StatelessWidget {
  final int unreadCount;
  final VoidCallback onNotifications;

  const _AccountHeader({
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
                'الحساب',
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
  final bool isBusy;
  final String? profileImage;
  final VoidCallback onEdit;
  final VoidCallback onToggleAvailability;

  const _HeroCard({
    required this.name,
    required this.isAvailable,
    required this.isBusy,
    required this.profileImage,
    required this.onEdit,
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
                      name,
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
                          onTap: isBusy ? null : onToggleAvailability,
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
                            child: isBusy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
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
          OutlinedButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_rounded, size: 16),
            label: const Text(
              'تعديل الملف',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 14,
        fontWeight: FontWeight.w900,
        color: AppColors.primary,
      ),
    );
  }
}

class _MenuGroup extends StatelessWidget {
  final List<Widget> children;

  const _MenuGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: _shadowSoft,
      ),
      child: Column(children: children),
    );
  }
}

class _DocPreview extends StatelessWidget {
  final String ref;
  final String label;

  const _DocPreview({required this.ref, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AppImage(
            imageData: ref,
            width: 92,
            height: 78,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

// ── Shared helper widgets (may be used elsewhere) ────────────────

class DeliveryStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData? icon;

  const DeliveryStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.icon,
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
          if (icon != null) ...[
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 4),
          ],
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class DeliveryNavigationCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool grouped;
  final bool showDivider;

  const DeliveryNavigationCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.grouped = false,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final tile = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(grouped ? 0 : 20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
              const Icon(
                Icons.chevron_left_rounded,
                color: AppColors.accent,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );

    if (!grouped) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: _shadowSoft,
        ),
        child: tile,
      );
    }

    return Column(
      children: [
        tile,
        if (showDivider)
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 68, end: 14),
            child: Divider(height: 1, thickness: 1, color: Color(0xFFF0F0F3)),
          ),
      ],
    );
  }
}

class DeliveryLogoutCard extends StatelessWidget {
  final VoidCallback onTap;

  const DeliveryLogoutCard({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: _shadowSoft,
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.logout_rounded,
                  color: AppColors.error,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'تسجيل الخروج',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.error,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_left_rounded,
                color: AppColors.error.withValues(alpha: 0.45),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DeliveryInfoTile extends StatelessWidget {
  final String label;
  final String value;
  final bool showDivider;

  const DeliveryInfoTile({
    super.key,
    required this.label,
    required this.value,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: showDivider
            ? const Border(
                bottom: BorderSide(color: Color(0xFFF0F0F3)),
              )
            : null,
      ),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
