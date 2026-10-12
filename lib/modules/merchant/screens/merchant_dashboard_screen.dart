import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../marketplace/providers/customer_checkout_context.dart';
import '../../../providers/app_shell_context.dart';
import '../providers/merchant_provider_context.dart';
import '../../../models/app_models.dart';
import '../../../utils/merchant_service_labels.dart';
import '../../chat/services/chat_service.dart';
import 'merchant_chat_inbox_screen.dart';
import 'merchant_notifications_screen.dart';
import 'merchant_orders_screen.dart';
import 'merchant_profile_screen.dart';
import 'widgets/shared_dashboard_widgets.dart';

const _bg = Color(0xFFF2F2F7);
const _brand = Color(0xFFF01008);

class MerchantDashboardScreen extends StatelessWidget {
  const MerchantDashboardScreen({super.key});

  /// من 6 مراتب فأكثر: 100K / 1.2M
  static String formatMoney(int value) {
    final abs = value.abs();
    final sign = value < 0 ? '-' : '';
    if (abs >= 1000000) {
      final m = abs / 1000000;
      final body = abs % 1000000 == 0
          ? '${m.toInt()}M'
          : '${m.toStringAsFixed(1)}M';
      return '$sign$body';
    }
    if (abs >= 100000) {
      final k = abs / 1000;
      final body =
          abs % 1000 == 0 ? '${k.toInt()}K' : '${k.toStringAsFixed(1)}K';
      return '$sign$body';
    }
    return '$sign$abs';
  }

  static String moneyLabel(int value) => '${formatMoney(value)} د.ع';

  @override
  Widget build(BuildContext context) {
    final merchant = context.watchMerchantProvider();
    final checkout = context.watchCheckoutProvider();
    final shell = context.watchShellProvider();
    final labels = merchant.merchantActiveLabels;
    final recentOrders = merchant.merchantIncomingOrders.take(3).toList();
    final alerts = shell.notifications.take(3).toList();
    final storeName = merchant.merchantStoreName.trim().isNotEmpty
        ? merchant.merchantStoreName
        : 'حساب التاجر';
    final address = merchant.merchantAddress.trim().isNotEmpty
        ? merchant.merchantAddress
        : '—';
    final rating = merchant.merchantRating;
    final ratingLabel = rating > 0 ? rating.toStringAsFixed(1) : '—';
    final todaySales = _todayCompletedSales(merchant.merchantIncomingOrders);
    final uniqueCustomersCount =
        _uniqueCustomersCount(merchant.merchantIncomingOrders);
    // الطلبات تُدار من لوحة الإدارة — تُخفى إحصائيات وقسم الطلبات عن التاجر.
    final usesOrderFlow =
        merchantServiceUsesOrderFlow(merchant.merchantActiveServiceId) &&
            !merchantOrdersManagedByAdmin;
    final unread = shell.unreadNotificationCount;

    return ColoredBox(
      color: _bg,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: _DashboardTitleBar(
                unreadCount: unread,
                onNotifications: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantNotificationsScreen(),
                  ),
                ),
                onChats: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantChatInboxScreen(),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _HeroCard(
                storeName: storeName,
                address: address,
                isOpen: merchant.isMerchantStoreOpen,
                onToggleOpen: merchant.toggleMerchantOpenStatus,
                profileImage: merchant.merchantProfileImageBase64,
                coverImage: merchant.merchantCoverImage,
                productsCount: merchant.merchantProductCount,
                customersCount: uniqueCustomersCount,
                ratingLabel: ratingLabel,
                itemLabel: labels.itemPluralAr,
                showOrderStats: usesOrderFlow,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: MerchantProfilePillButton(
                label: 'عرض الملف الكامل',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantProfileScreen(),
                  ),
                ),
              ),
            ),
          ),
          if (merchant.merchantHasMultipleServices)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: _ActiveServiceChips(
                  serviceIds: merchant.merchantVisibleServiceIds,
                  activeId: merchant.merchantActiveServiceId,
                  onSelected: merchant.setMerchantActiveService,
                ),
              ),
            ),
          if (usesOrderFlow) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                child: MerchantSectionHeader(
                  title: 'إحصائيات المتجر',
                  icon: Icons.analytics_outlined,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: MerchantStatCard(
                            label: 'إجمالي ${labels.itemPluralAr}',
                            value: '${merchant.merchantProductCount}',
                            icon: Icons.inventory_2_rounded,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: MerchantStatCard(
                            label: 'طلبات جديدة',
                            value: '${merchant.merchantPendingOrdersCount}',
                            icon: Icons.notifications_active_rounded,
                            color: AppColors.accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: MerchantStatCard(
                            label: 'طلبات مكتملة',
                            value: '${merchant.merchantCompletedOrdersCount}',
                            icon: Icons.check_circle_rounded,
                            color: const Color(0xFF22C55E),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: MerchantStatCard(
                            label: 'مبيعات اليوم',
                            value: moneyLabel(todaySales),
                            icon: Icons.payments_rounded,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                child: MerchantSectionHeader(
                  title: 'إحصائيات ${labels.storeLabelAr}',
                  icon: Icons.analytics_outlined,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: MerchantStatCard(
                        label: 'إجمالي ${labels.itemPluralAr}',
                        value: '${merchant.merchantProductCount}',
                        icon: Icons.home_work_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: MerchantStatCard(
                        label: 'التقييم',
                        value: ratingLabel,
                        icon: Icons.star_rounded,
                        color: _brand,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE8EEF0)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: AppColors.primary.withValues(alpha: 0.85),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          labels.dashboardIntroAr,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            height: 1.5,
                            color: Color(0xFF555555),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (usesOrderFlow) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
                child: MerchantSectionHeader(
                  title: 'آخر الطلبات',
                  icon: Icons.receipt_long_rounded,
                  actionLabel: 'عرض الكل',
                  onAction: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MerchantOrdersScreen(),
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: recentOrders.isEmpty
                    ? const MerchantOrdersEmptyCard()
                    : MerchantOrdersListCard(
                        orders: recentOrders,
                        displayOrderNumber: checkout.displayOrderNumber,
                      ),
              ),
            ),
          ],
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
              child: MerchantSectionHeader(
                title: 'التنبيهات المهمة',
                icon: Icons.notifications_rounded,
                actionLabel: 'عرض الكل',
                onAction: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantNotificationsScreen(),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              child: MerchantAlertsCard(alerts: alerts),
            ),
          ),
        ],
      ),
    );
  }

  static int _todayCompletedSales(List<ActiveOrder> orders) {
    final now = DateTime.now();
    bool isToday(ActiveOrder o) {
      final raw = o.createdAt?.trim();
      if (raw == null || raw.isEmpty) return false;
      final dt = DateTime.tryParse(raw)?.toLocal();
      if (dt == null) return false;
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }

    return orders
        .where((o) => o.statusKey == 'completed' && isToday(o))
        .fold<int>(0, (sum, o) => sum + o.price);
  }

  static int _uniqueCustomersCount(List<ActiveOrder> orders) {
    return orders.map((o) => o.customerNameAr.trim()).toSet().length;
  }
}

class _DashboardTitleBar extends StatelessWidget {
  final int unreadCount;
  final VoidCallback onNotifications;
  final VoidCallback onChats;

  const _DashboardTitleBar({
    required this.unreadCount,
    required this.onNotifications,
    required this.onChats,
  });

  @override
  Widget build(BuildContext context) {
    final showBack = Navigator.canPop(context);
    return Row(
      children: [
        if (showBack) ...[
          _TitleIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            iconColor: AppColors.primary,
            badgeCount: 0,
            onTap: () => Navigator.pop(context),
          ),
          const SizedBox(width: 8),
        ],
        FutureBuilder<int>(
          future: ChatService.fetchUnreadCount(),
          builder: (context, snapshot) {
            final chatUnread = snapshot.data ?? 0;
            return _TitleIconButton(
              icon: CupertinoIcons.chat_bubble_2_fill,
              iconColor: AppColors.primary,
              badgeCount: chatUnread,
              onTap: onChats,
            );
          },
        ),
        const Expanded(
          child: Text(
            'الرئيسية',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        _TitleIconButton(
          icon: CupertinoIcons.bell_fill,
          iconColor: AppColors.accent,
          badgeCount: unreadCount,
          onTap: onNotifications,
        ),
      ],
    );
  }
}

class _TitleIconButton extends StatelessWidget {
  const _TitleIconButton({
    required this.icon,
    required this.iconColor,
    required this.badgeCount,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE8EEF0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, color: iconColor, size: 20),
              if (badgeCount > 0)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 16),
                    height: 16,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      badgeCount > 9 ? '9+' : '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'Cairo',
                        height: 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  final String storeName;
  final String address;
  final bool isOpen;
  final VoidCallback onToggleOpen;
  final String? profileImage;
  final String coverImage;
  final int productsCount;
  final int customersCount;
  final String ratingLabel;
  final String itemLabel;
  final bool showOrderStats;

  const _HeroCard({
    required this.storeName,
    required this.address,
    required this.isOpen,
    required this.onToggleOpen,
    required this.profileImage,
    required this.coverImage,
    required this.productsCount,
    required this.customersCount,
    required this.ratingLabel,
    required this.itemLabel,
    this.showOrderStats = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 140,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 112,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: AppColors.primary),
                      buildMerchantCoverImage(coverImage),
                    ],
                  ),
                ),
                PositionedDirectional(
                  start: 16,
                  bottom: 0,
                  child: MerchantStoreAvatar(imageData: profileImage),
                ),
                PositionedDirectional(
                  end: 14,
                  top: 14,
                  child: MerchantStoreStatusSwitch(
                    isOpen: isOpen,
                    onToggle: onToggleOpen,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  storeName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'Cairo',
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.location_on_rounded,
                      size: 15,
                      color: Colors.grey.shade500,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 12.5,
                          height: 1.35,
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: MerchantHeroMiniStat(
                        label: itemLabel,
                        value: '$productsCount',
                        light: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: MerchantHeroMiniStat(
                        label: 'التقييم',
                        value: ratingLabel == '—' ? ratingLabel : '$ratingLabel★',
                        light: true,
                      ),
                    ),
                    if (showOrderStats) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: MerchantHeroMiniStat(
                          label: 'زبائن',
                          value: '$customersCount',
                          light: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveServiceChips extends StatelessWidget {
  final List<String> serviceIds;
  final String activeId;
  final Future<void> Function(String) onSelected;

  const _ActiveServiceChips({
    required this.serviceIds,
    required this.activeId,
    required this.onSelected,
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
          final chipLabels = merchantServiceLabels(serviceId);
          final selected = serviceId == activeId;
          return ChoiceChip(
            label: Text(
              chipLabels.storeLabelAr,
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
            selected: selected,
            onSelected: (_) => onSelected(serviceId),
            selectedColor: AppColors.primary,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: selected ? Colors.white : const Color(0xFF1C1C1E),
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
            ),
          );
        },
      ),
    );
  }
}
