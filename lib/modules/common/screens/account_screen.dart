import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../providers/app_provider.dart';
import '../../../utils/account_role_switch.dart';
import '../../../utils/extensions.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_service_labels.dart';
import '../../merchant/providers/merchant_provider_context.dart';
import '../../merchant/widgets/quick_publish_panel.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/app_logo.dart';
import 'notifications_screen.dart';
import '../../merchant/screens/merchant_dashboard_screen.dart';
import '../../merchant/screens/merchant_orders_screen.dart';
import '../../merchant/screens/merchant_products_screen.dart';
import '../../merchant/screens/market_product_images_screen.dart';
import '../../merchant/screens/merchant_store_settings_screen.dart';
import 'account_full_screen.dart';
import 'account_deletion_screen.dart';
import 'customer_account_view.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../../auth/screens/guest_account_view.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final auth = context.watchAuthProvider();

    if (auth.isGuestMode) {
      return const GuestAccountView();
    }

    if (context.merchantProvider.isMerchant) {
      return const _MerchantAccountView();
    }

    return const CustomerAccountView();
  }
}

class _MerchantAccountView extends StatelessWidget {
  const _MerchantAccountView();

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final merchant = context.watchMerchantProvider();
    final storeName = merchant.merchantStoreName;
    final isOpen = merchant.isMerchantStoreOpen;
    final labels = merchant.merchantActiveLabels;
    final hideFee = merchant.merchantActiveServiceId == 'professionals' ||
        merchant.merchantActiveServiceId == 'restaurant';
    final profileImageBase64 = merchant.merchantProfileImageBase64;
    final workSamples = merchant.merchantWorkSampleImagesBase64;
    final showWorkSamples = merchant.merchantActiveServiceId != 'restaurant';
    final displayStoreName = storeName.trim().isNotEmpty
        ? storeName
        : 'حساب التاجر';
    String showOrDash(String value) =>
        value.trim().isNotEmpty ? value.trim() : '-';

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      navigationBar: CupertinoNavigationBar(
        backgroundColor: Colors.white.withValues(alpha: 0.92),
        border: const Border(bottom: BorderSide(color: Color(0x11000000))),
        leading: const Padding(
          padding: EdgeInsets.only(top: 2),
          child: AppLogo(size: 28),
        ),
        middle: Text(
          labels.accountTitleAr,
          style:
              const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'Cairo'),
        ),
        trailing: GestureDetector(
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            CupertinoPageRoute(
                builder: (context) => const NotificationsScreen()),
          ),
          child: const Icon(CupertinoIcons.bell_fill,
              color: AppColors.accent, size: 22),
        ),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.black, Colors.grey.shade900],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(28),
              ),
              child: Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppColors.accentLight.withValues(alpha: 0.35),
                      shape: BoxShape.circle,
                    ),
                    child: AppImage(
                      imageData: profileImageBase64,
                      borderRadius: BorderRadius.circular(30),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayStoreName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            fontFamily: 'Cairo',
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          showOrDash(merchant.merchantDescription),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            height: 1.4,
                            fontFamily: 'Cairo',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _RoleSwitchCard(
              title: 'بيانات الحساب الكامل',
              subtitle: 'عرض كل بيانات الحساب من مكان واحد',
              icon: Icons.badge_rounded,
              color: Colors.purple,
              onTap: () => Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => const AccountFullScreen(),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _RoleSwitchCard(
              title: 'تبديل بين الحسابات',
              subtitle: 'الانتقال إلى واجهة الزبون أو المندوب أو التكسي',
              icon: Icons.swap_horiz_rounded,
              color: const Color(0xFFE040FB),
              onTap: () => showRoleSwitcher(context, appProvider),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _MetricTile(
                          label: 'المبيعات',
                          value: '${merchant.totalSales.toPrice()} د.ع',
                          color: Colors.green,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MetricTile(
                          label: 'الطلبات',
                          value: '${merchant.merchantOrdersCount}',
                          color: AppColors.accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _MetricTile(
                          label: labels.itemPluralAr,
                          value: '${merchant.merchantProductCount}',
                          color: Colors.blue,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MetricTile(
                          label: 'الحالة',
                          value: isOpen ? 'مفتوح' : 'مغلق',
                          color: isOpen ? Colors.green : Colors.red,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'إدارة الخدمات',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      fontFamily: 'Cairo',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'يمكنك تفعيل أكثر من خدمة لنفس الحساب، ثم النشر في كل خدمة بحسب نوعها.',
                    style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                      height: 1.5,
                      fontFamily: 'Cairo',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ServiceStatusPills(
                    serviceIds: merchant.merchantServiceIds,
                    activeServiceId: merchant.merchantActiveServiceId,
                    onActivate: (serviceId) async {
                      await merchant.setMerchantActiveService(
                        serviceId,
                        allowHiddenService: true,
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  ...merchant.merchantServiceIds.map((serviceId) {
                    final serviceLabels = merchantServiceLabels(serviceId);
                    final isActive =
                        serviceId == merchant.merchantActiveServiceId;
                    final actionLabel = _servicePublishLabel(serviceId);
                    final subtitle = _servicePublishSubtitle(serviceId);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ServiceManagementCard(
                        title: serviceLabels.storeLabelAr,
                        subtitle: subtitle,
                        active: isActive,
                        actionLabel: actionLabel,
                        onActivate: isActive
                            ? null
                            : () async {
                                await merchant.setMerchantActiveService(
                                  serviceId,
                                  allowHiddenService: true,
                                );
                              },
                        onPublish: () async {
                          await merchant.setMerchantActiveService(
                            serviceId,
                            allowHiddenService: true,
                          );
                          if (!context.mounted) return;
                          await openMerchantPublisher(
                            context,
                            serviceId,
                            allowHiddenService: true,
                          );
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'إدارة ${labels.storeLabelAr}',
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Cairo'),
                  ),
                  const SizedBox(height: 12),
                  _MerchantActionTile(
                    icon: CupertinoIcons.graph_square_fill,
                    title: 'لوحة التاجر',
                    subtitle:
                        'مؤشرات الأداء والملخصات الخاصة بـ ${labels.storeLabelAr}',
                    color: AppColors.accent,
                    onTap: () => Navigator.of(context).push(CupertinoPageRoute(
                        builder: (_) => const MerchantDashboardScreen())),
                  ),
                  _MerchantActionTile(
                    icon: CupertinoIcons.square_grid_2x2_fill,
                    title: labels.productsTitleAr,
                    subtitle: 'إضافة وتعديل وحذف ${labels.itemPluralAr}',
                    color: Colors.blue,
                    onTap: () => Navigator.of(context).push(CupertinoPageRoute(
                        builder: (_) => const MerchantProductsScreen())),
                  ),
                  if (isAlghaithMarketPhone(merchant.merchantPhone))
                    _MerchantActionTile(
                      icon: CupertinoIcons.camera_fill,
                      title: 'صور المنتجات',
                      subtitle: 'تصوير المنتجات ورفع صورها',
                      color: Colors.teal,
                      onTap: () => Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (_) => const MarketProductImagesScreen(),
                        ),
                      ),
                    ),
                  if (merchantServiceUsesOrderFlow(
                      merchant.merchantActiveServiceId))
                    _MerchantActionTile(
                      icon: CupertinoIcons.list_bullet_below_rectangle,
                      title: 'الطلبات',
                      subtitle: 'التحكم بحالات الطلبات',
                      color: Colors.green,
                      onTap: () => Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (_) => const MerchantOrdersScreen(),
                        ),
                      ),
                    ),
                  _MerchantActionTile(
                    icon: CupertinoIcons.pencil_circle,
                    title: 'تعديل بيانات ${labels.storeLabelAr}',
                    subtitle: 'الاسم والوصف والهاتف والعنوان والصور',
                    color: Colors.purple,
                    onTap: () => Navigator.of(context).push(
                      CupertinoPageRoute(
                        builder: (_) => const MerchantStoreSettingsScreen(),
                      ),
                    ),
                  ),
                  _MerchantActionTile(
                    icon: CupertinoIcons.power,
                    title: 'فتح / إغلاق ${labels.storeLabelAr}',
                    subtitle: 'تبديل جاهزية الاستقبال',
                    color: isOpen ? Colors.red : Colors.green,
                    onTap: merchant.toggleMerchantOpenStatus,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'تفاصيل ${labels.storeLabelAr}',
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Cairo'),
                  ),
                  const SizedBox(height: 12),
                  _InfoRow(
                      label: 'رقم الهاتف',
                      value: showOrDash(merchant.merchantPhone)),
                  _InfoRow(
                      label: 'واتساب',
                      value: showOrDash(merchant.merchantWhatsApp)),
                  _InfoRow(
                      label: 'العنوان',
                      value: showOrDash(merchant.merchantAddress)),
                  _InfoRow(
                      label: 'ساعات العمل',
                      value:
                          '${showOrDash(merchant.merchantOpenTime)} - ${showOrDash(merchant.merchantCloseTime)}'),
                  if (!hideFee)
                    _InfoRow(
                        label: 'رسوم التوصيل',
                        value:
                            '${merchant.merchantDeliveryFee.toPrice()} د.ع')
                  else
                    _InfoRow(
                        label: 'نوع الخدمة',
                        value: 'بدون رسوم مباشرة'),
                  if (profileImageBase64 != null &&
                      profileImageBase64.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _InlinePreview(
                      title: 'الصورة الشخصية',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: AppImage(
                          imageData: profileImageBase64,
                          height: 160,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ],
                  if (showWorkSamples && workSamples.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _InlinePreview(
                      title: 'نماذج الأعمال',
                      child: SizedBox(
                        height: 110,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: workSamples.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 10),
                          itemBuilder: (context, index) {
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: AppImage(
                                imageData: workSamples[index],
                                width: 110,
                                height: 110,
                                fit: BoxFit.cover,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            _DeleteAccountButton(
              onTap: () => Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => const AccountDeletionScreen(),
                ),
              ),
            ),
            const SizedBox(height: 16),
            _LogoutButton(
              onTap: () => appProvider.resetAll(),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleSwitchCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _RoleSwitchCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: color.withValues(alpha: 0.15)),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontFamily: 'Cairo',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: CupertinoColors.systemGrey,
                      fontSize: 12,
                      height: 1.4,
                      fontFamily: 'Cairo',
                    ),
                  ),
                ],
              ),
            ),
            const Icon(CupertinoIcons.chevron_left, size: 16),
          ],
        ),
      ),
    );
  }
}

class _DeleteAccountButton extends StatelessWidget {
  final VoidCallback onTap;

  const _DeleteAccountButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: CupertinoColors.white.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(25),
          border: Border.all(
            color: CupertinoColors.systemRed.withValues(alpha: 0.3),
          ),
        ),
        child: const Row(
          children: [
            Icon(CupertinoIcons.trash,
                color: CupertinoColors.systemRed, size: 20),
            SizedBox(width: 15),
            Text(
              'حذف الحساب نهائياً',
              style: TextStyle(
                color: CupertinoColors.systemRed,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                fontFamily: 'Cairo',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 11, color: Colors.grey, fontFamily: 'Cairo')),
          const SizedBox(height: 8),
          Text(value,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}

class _MerchantActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _MerchantActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontFamily: 'Cairo')),
                  const SizedBox(height: 4),
                  Text(subtitle,
                      style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                          fontFamily: 'Cairo')),
                ],
              ),
            ),
            const Icon(CupertinoIcons.chevron_left,
                color: Colors.grey, size: 16),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(label,
                style: const TextStyle(
                    color: Colors.grey, fontSize: 12, fontFamily: 'Cairo')),
          ),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                  fontWeight: FontWeight.w700, fontFamily: 'Cairo'),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlinePreview extends StatelessWidget {
  final String title;
  final Widget child;

  const _InlinePreview({
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FC),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.grey,
              fontFamily: 'Cairo',
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  final VoidCallback onTap;

  const _LogoutButton({
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: CupertinoColors.white,
            borderRadius: BorderRadius.circular(25)),
        child: Row(
          children: [
            const Icon(CupertinoIcons.power, color: CupertinoColors.systemRed),
            const SizedBox(width: 15),
            Text('تسجيل الخروج',
                style: const TextStyle(
                    color: CupertinoColors.systemRed,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Cairo')),
          ],
        ),
      ),
    );
  }
}

String _servicePublishLabel(String serviceId) => merchantPublishLabel(serviceId);

String _servicePublishSubtitle(String serviceId) =>
    merchantPublishSubtitle(serviceId);

class _ServiceStatusPills extends StatelessWidget {
  final List<String> serviceIds;
  final String activeServiceId;
  final Future<void> Function(String serviceId) onActivate;

  const _ServiceStatusPills({
    required this.serviceIds,
    required this.activeServiceId,
    required this.onActivate,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: serviceIds.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final serviceId = serviceIds[index];
          final labels = merchantServiceLabels(serviceId);
          final selected = serviceId == activeServiceId;
          return ChoiceChip(
            label: Text(
              labels.storeLabelAr,
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
            selected: selected,
            onSelected: (_) => onActivate(serviceId),
            selectedColor: AppColors.accent,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: selected ? Colors.white : Colors.black87,
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
            ),
          );
        },
      ),
    );
  }
}

class _ServiceManagementCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final bool active;
  final String actionLabel;
  final Future<void> Function()? onActivate;
  final Future<void> Function() onPublish;

  const _ServiceManagementCard({
    required this.title,
    required this.subtitle,
    required this.active,
    required this.actionLabel,
    required this.onActivate,
    required this.onPublish,
  });

  @override
  State<_ServiceManagementCard> createState() => _ServiceManagementCardState();
}

class _ServiceManagementCardState extends State<_ServiceManagementCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onActivate == null || _busy
          ? null
          : () => _run(widget.onActivate!),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: widget.active
              ? AppColors.accent.withValues(alpha: 0.06)
              : const Color(0xFFF8F9FC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: widget.active
                ? AppColors.accent.withValues(alpha: 0.25)
                : const Color(0xFFE6E8F0),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: widget.active
                              ? AppColors.accent.withValues(alpha: 0.12)
                              : Colors.green.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          widget.active ? 'الحالية' : 'مفعلة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w700,
                            color: widget.active
                                ? AppColors.accent
                                : Colors.green,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.grey,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: _busy ? null : () => _run(widget.onPublish),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                    AppColors.accent.withValues(alpha: 0.65),
                disabledForegroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _busy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_rounded, size: 16),
              label: Text(
                widget.actionLabel,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
