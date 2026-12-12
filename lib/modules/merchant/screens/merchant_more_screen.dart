import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../providers/app_provider.dart';
import '../../../utils/account_role_switch.dart';
import '../../../utils/merchant_service_labels.dart';
import '../../../utils/sync_error_message.dart';
import '../../../widgets/app_image.dart';
import '../../chat/services/chat_service.dart';
import '../providers/merchant_provider_context.dart';
import 'market_product_images_screen.dart';
import 'merchant_chat_inbox_screen.dart';
import 'merchant_notifications_screen.dart';
import 'merchant_offers_screen.dart';
import 'merchant_profile_screen.dart';
import 'merchant_reviews_screen.dart';
import 'merchant_store_settings_screen.dart';
import 'merchant_couriers_screen.dart';
import 'merchant_support_screen.dart';

const _bg = Color(0xFFF2F2F7);
const _shadowSoft = [
  BoxShadow(
    color: Color(0x10000000),
    blurRadius: 18,
    offset: Offset(0, 6),
  ),
];

class MerchantMoreScreen extends StatelessWidget {
  const MerchantMoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final merchant = context.watchMerchantProvider();
    final app = context.watch<AppProvider>();
    final labels = merchant.merchantActiveLabels;
    final subCategory = (merchant.merchantStore?['serviceSubCategory'] ??
            merchant.merchantStore?['service_sub_category'] ??
            '')
        .toString();
    final isPharmacy = merchant.merchantActiveServiceId == 'pharmacy' ||
        (merchant.merchantActiveServiceId == 'beauty' &&
            merchantIsPharmacySubCategory(subCategory));
    final profileImage = merchant.merchantProfileImageBase64;
    final workSamples = merchant.merchantWorkSampleImagesBase64;
    final showWorkSamples = merchant.merchantActiveServiceId != 'restaurant' &&
        workSamples.isNotEmpty;
    final storeName = merchant.merchantStoreName.trim().isNotEmpty
        ? merchant.merchantStoreName
        : 'حساب التاجر';
    final phone = merchant.merchantPhone.trim();
    final whatsapp = merchant.merchantWhatsApp.trim();
    final hasContact = phone.isNotEmpty || whatsapp.isNotEmpty;
    final phoneLabel = phone.isNotEmpty ? phone : 'أضف رقم الهاتف';
    final whatsappLabel = whatsapp.isNotEmpty
        ? (whatsapp == phone ? 'واتساب متصل' : whatsapp)
        : (phone.isNotEmpty ? 'واتساب متصل' : 'أضف واتساب');

    return ColoredBox(
      color: _bg,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          const _PageTitle(),
          const SizedBox(height: 14),
          _HeroCard(
            storeName: storeName,
            subtitle: '${labels.storeLabelAr} · القائمة الإضافية',
            isOpen: merchant.isMerchantStoreOpen,
            profileImage: profileImage,
            phoneLabel: phoneLabel,
            whatsappLabel: whatsappLabel,
            hasContact: hasContact,
            onEditContact: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const MerchantStoreSettingsScreen(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _ProfileSummaryCard(
            phoneLabel: phoneLabel,
            whatsappLabel: whatsappLabel,
            hasContact: hasContact,
            showWorkSamples: showWorkSamples,
            workSamples: workSamples,
            onOpenProfile: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const MerchantProfileScreen(),
              ),
            ),
            onEditContact: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const MerchantStoreSettingsScreen(),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const _SectionLabel('إدارة الحساب'),
          const SizedBox(height: 8),
          _MenuGroup(
            children: [
              _MenuRow(
                icon: Icons.delivery_dining_rounded,
                title: 'إعداد المندوبين',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantCouriersScreen(),
                  ),
                ),
              ),
              _MenuRow(
                icon: Icons.swap_horiz_rounded,
                title: 'تبديل بين الحسابات',
                onTap: () => showRoleSwitcher(context, app),
              ),
              _MenuRow(
                icon: Icons.chat_bubble_outline_rounded,
                title: 'المحادثات',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantChatInboxScreen(),
                  ),
                ),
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
              if (!isPharmacy)
                _MenuRow(
                  icon: Icons.sync_rounded,
                  title: 'مزامنة المنتجات',
                  onTap: () => _syncCatalog(context),
                ),
              if (isAlghaithMarketPhone(context.merchantProvider.merchantPhone))
                _MenuRow(
                  icon: Icons.add_a_photo_rounded,
                  title: 'صور المنتجات',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MarketProductImagesScreen(),
                    ),
                  ),
                ),
              _MenuRow(
                icon: Icons.local_offer_rounded,
                title: 'العروض والخصومات',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantOffersScreen(),
                  ),
                ),
              ),
              _MenuRow(
                icon: Icons.star_rounded,
                title: 'التقييمات',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantReviewsScreen(),
                  ),
                ),
                showDivider: false,
              ),
            ],
          ),
          const SizedBox(height: 18),
          const _SectionLabel('المتجر والتواصل'),
          const SizedBox(height: 8),
          _MenuGroup(
            children: [
              _MenuRow(
                icon: Icons.settings_rounded,
                title: labels.storeSettingsTitleAr,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantStoreSettingsScreen(),
                  ),
                ),
              ),
              _MenuRow(
                icon: Icons.notifications_rounded,
                title: 'الإشعارات',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantNotificationsScreen(),
                  ),
                ),
              ),
              _MenuRow(
                icon: Icons.support_agent_rounded,
                title: 'الدعم الفني',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const MerchantSupportScreen(),
                  ),
                ),
                showDivider: false,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _MenuGroup(
            children: [
              _MenuRow(
                icon: Icons.logout_rounded,
                title: 'تسجيل الخروج',
                danger: true,
                onTap: () => _confirmLogout(context, app),
                showDivider: false,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _syncCatalog(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final merchant = context.merchantProvider;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppColors.primary),
                SizedBox(height: 14),
                Text(
                  'جاري المزامنة...',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    try {
      await merchant.syncMerchantCatalogToCloud();
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'تمت مزامنة بيانات المتجر والمنتجات بنجاح.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            syncErrorMessage(error),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    }
  }

  Future<void> _confirmLogout(BuildContext context, AppProvider app) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'تسجيل الخروج',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'هل تريد تسجيل الخروج من حساب التاجر؟',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'خروج',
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
    if (confirmed == true) {
      app.resetAll();
    }
  }
}

class _PageTitle extends StatelessWidget {
  const _PageTitle();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'المزيد',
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
    );
  }
}

class _HeroCard extends StatelessWidget {
  final String storeName;
  final String subtitle;
  final bool isOpen;
  final String? profileImage;
  final String phoneLabel;
  final String whatsappLabel;
  final bool hasContact;
  final VoidCallback onEditContact;

  const _HeroCard({
    required this.storeName,
    required this.subtitle,
    required this.isOpen,
    required this.profileImage,
    required this.phoneLabel,
    required this.whatsappLabel,
    required this.hasContact,
    required this.onEditContact,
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
              _Avatar(profileImage: profileImage),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      storeName,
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
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          isOpen ? 'مفتوح' : 'مغلق',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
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
                  icon: Icons.phone_rounded,
                  label: phoneLabel,
                  onTap: hasContact ? null : onEditContact,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _HeroChip(
                  icon: Icons.chat_rounded,
                  label: whatsappLabel,
                  onTap: hasContact ? null : onEditContact,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String? profileImage;

  const _Avatar({required this.profileImage});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.55), width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: profileImage != null && profileImage!.isNotEmpty
          ? AppImage(
              imageData: profileImage,
              width: 64,
              height: 64,
              fit: BoxFit.cover,
            )
          : const Icon(
              Icons.storefront_rounded,
              color: AppColors.primary,
              size: 30,
            ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _HeroChip({
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.accent),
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
    if (onTap == null) return child;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: child,
      ),
    );
  }
}

class _ProfileSummaryCard extends StatelessWidget {
  final String phoneLabel;
  final String whatsappLabel;
  final bool hasContact;
  final bool showWorkSamples;
  final List<String> workSamples;
  final VoidCallback onOpenProfile;
  final VoidCallback onEditContact;

  const _ProfileSummaryCard({
    required this.phoneLabel,
    required this.whatsappLabel,
    required this.hasContact,
    required this.showWorkSamples,
    required this.workSamples,
    required this.onOpenProfile,
    required this.onEditContact,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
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
              const Expanded(
                child: Text(
                  'ملخص الملف',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primary,
                  ),
                ),
              ),
              TextButton(
                onPressed: onOpenProfile,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'فتح الملف الكامل',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(width: 2),
                    Icon(Icons.chevron_left_rounded, size: 18),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _SummaryLine(
            icon: Icons.phone_rounded,
            label: 'رقم الهاتف',
            value: phoneLabel,
            emphasize: !hasContact,
          ),
          const SizedBox(height: 8),
          _SummaryLine(
            icon: Icons.chat_rounded,
            label: 'واتساب',
            value: whatsappLabel,
            emphasize: !hasContact,
          ),
          if (!hasContact) ...[
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: onEditContact,
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text(
                  'إضافة رقم من إعدادات المتجر',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accentDark,
                  padding: EdgeInsets.zero,
                ),
              ),
            ),
          ],
          if (showWorkSamples) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 72,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: workSamples.take(4).length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AppImage(
                      imageData: workSamples[index],
                      width: 72,
                      height: 72,
                      fit: BoxFit.cover,
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool emphasize;

  const _SummaryLine({
    required this.icon,
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: AppColors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: emphasize ? AppColors.accentDark : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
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

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool danger;
  final bool showDivider;

  const _MenuRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
    this.danger = false,
    this.showDivider = true,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = danger ? AppColors.error : AppColors.primary;
    final titleColor = danger ? AppColors.error : AppColors.textPrimary;
    final iconBg = danger
        ? AppColors.error.withValues(alpha: 0.08)
        : AppColors.primary.withValues(alpha: 0.08);

    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, color: iconColor, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: titleColor,
                      ),
                    ),
                  ),
                  if (trailing != null) trailing!,
                  Icon(
                    Icons.chevron_left_rounded,
                    color: danger
                        ? AppColors.error.withValues(alpha: 0.55)
                        : AppColors.accent,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showDivider)
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 68, end: 14),
            child: Divider(height: 1, thickness: 1, color: Color(0xFFF0F0F3)),
          ),
      ],
    );
  }
}
