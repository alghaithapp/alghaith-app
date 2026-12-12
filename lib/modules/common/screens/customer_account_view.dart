import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/ui/account_ui.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../../../providers/app_provider.dart';
import '../../../providers/app_shell_context.dart';
import '../../marketplace/services/customer_service.dart';
import '../../marketplace/providers/customer_provider_context.dart';
import '../../../utils/account_role_switch.dart';
import '../../../utils/helpers.dart';
import '../../chat/services/chat_service.dart';
import '../../chat/utils/chat_navigation.dart';
import '../widgets/account/account_page_header.dart';
import '../widgets/account/account_server_loading_view.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/image_remove_button.dart';
import '../../../widgets/iraq_admin_area_picker.dart';
import 'account_deletion_screen.dart';
import 'account_full_screen.dart';
import 'app_settings_screen.dart';
import '../../merchant/screens/merchant_chat_inbox_screen.dart';
import '../../merchant/screens/market_product_images_screen.dart';
import '../../marketplace/screens/orders_screen.dart';

/// واجهة حساب الزبون — تصميم موحّد مع هوية الغيث.
class CustomerAccountView extends StatelessWidget {
  const CustomerAccountView({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<AppProvider>();
    final isLoading = context.select<AppProvider, bool>(
      (p) => p.isLoadingAccountFromServer,
    );
    final notificationCount = context.watchShellProvider().unreadNotificationCount;

    return Scaffold(
      backgroundColor: accountBackground,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AccountPageHeader(notificationCount: notificationCount),
            if (isLoading) const AccountServerLoadingView(),
            if (!isLoading)
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  child: Column(
                    children: [
                      _ProfileCard(
                        provider: provider,
                        customer: context.watchCustomerProvider(),
                      ),
                      const SizedBox(height: 14),
                      _QuickActionsCard(provider: provider),
                      const SizedBox(height: 14),
                      const _SettingsListCard(),
                      const SizedBox(height: 14),
                      _LogoutCard(onTap: () => provider.resetAll()),
                      const SizedBox(height: 10),
                      _DeleteAccountLink(
                        onTap: () => Navigator.of(context).push(
                          CupertinoPageRoute(
                            builder: (_) => const AccountDeletionScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final AppProvider provider;
  final CustomerService customer;

  const _ProfileCard({required this.provider, required this.customer});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AccountUi.cardDecoration(radius: 22),
      child: Row(
        children: [
          _CustomerAvatar(avatarBase64: customer.customerAvatarBase64),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customer.customerName.trim().isNotEmpty
                      ? customer.customerName
                      : 'مستخدم الغيث',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: accountHeadline,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      CupertinoIcons.phone_fill,
                      size: 13,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        customer.customerPhone.trim().isNotEmpty
                            ? customer.customerPhone
                            : (context.authProvider.authPhone ?? '-'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: accountBodyGray,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _EditProfileButton(
                  onTap: () => _showEditProfileDialog(
                    context,
                    provider,
                    context.customerProvider,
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

class _CustomerAvatar extends StatelessWidget {
  final String? avatarBase64;

  const _CustomerAvatar({required this.avatarBase64});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 72,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.accent, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipOval(
        child: AppImage(
          imageData: avatarBase64,
          width: 66,
          height: 66,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

class _EditProfileButton extends StatelessWidget {
  final VoidCallback onTap;

  const _EditProfileButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.primary, width: 1.4),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                CupertinoIcons.pencil,
                color: AppColors.primary,
                size: 14,
              ),
              SizedBox(width: 4),
              Text(
                'تعديل',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionsCard extends StatelessWidget {
  final AppProvider provider;

  const _QuickActionsCard({required this.provider});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AccountUi.cardDecoration(radius: 22),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _QuickActionRow(
            icon: Icons.swap_horiz_rounded,
            title: 'تبديل بين الحسابات',
            subtitle: 'المندوب · التكسي · الزبون',
            onTap: () => showRoleSwitcher(context, provider),
            showDivider: true,
          ),
          _QuickActionRow(
            icon: Icons.chat_bubble_rounded,
            title: 'المحادثات',
            subtitle: 'رسائل الطلبات والدعم',
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              CupertinoPageRoute(builder: (_) => const ChatInboxScreen()),
            ),
            showDivider: true,
            trailing: FutureBuilder<int>(
              future: ChatService.fetchUnreadCount(),
              builder: (context, snapshot) {
                final count = snapshot.data ?? 0;
                if (count <= 0) {
                  return Icon(
                    CupertinoIcons.chevron_left,
                    size: 16,
                    color: Colors.grey.shade300,
                  );
                }
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red,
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
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      CupertinoIcons.chevron_left,
                      size: 16,
                      color: Colors.grey.shade300,
                    ),
                  ],
                );
              },
            ),
          ),
          _QuickActionRow(
            icon: Icons.badge_rounded,
            title: 'بيانات الحساب الكامل',
            subtitle: 'عرض وتحديث بياناتك',
            onTap: () => Navigator.of(context).push(
              CupertinoPageRoute(
                builder: (_) => const AccountFullScreen(),
              ),
            ),
            showDivider: false,
          ),
        ],
      ),
    );
  }
}

class _QuickActionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool showDivider;
  final Widget? trailing;

  const _QuickActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.showDivider,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: showDivider
                ? const Border(
                    bottom: BorderSide(color: Color(0xFFEEF2F4)),
                  )
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: accountHeadline,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: accountBodyGray,
                      ),
                    ),
                  ],
                ),
              ),
              trailing ??
                  Icon(
                    CupertinoIcons.chevron_left,
                    size: 16,
                    color: Colors.grey.shade300,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsListCard extends StatelessWidget {
  const _SettingsListCard();

  @override
  Widget build(BuildContext context) {
    final items = [
      _SettingsItemData(
        icon: CupertinoIcons.doc_text_fill,
        color: AppColors.accent,
        title: 'سجل الطلبات',
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          CupertinoPageRoute(builder: (_) => const OrdersScreen()),
        ),
      ),
      _SettingsItemData(
        icon: CupertinoIcons.settings,
        color: AppColors.primary,
        title: 'الإعدادات',
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          CupertinoPageRoute(builder: (_) => const AppSettingsScreen()),
        ),
      ),
      _SettingsItemData(
        icon: Icons.add_a_photo_rounded,
        color: AppColors.primary,
        title: 'دخول موظف الإدخال',
        onTap: () => openMarketStaffImages(context),
      ),
      _SettingsItemData(
        icon: Icons.headset_mic_rounded,
        color: AppColors.accent,
        title: 'خدمة دعم العملاء',
        onTap: () => ChatNavigation.openSupportChat(context),
        showDivider: false,
      ),
    ];

    return Container(
      decoration: AccountUi.cardDecoration(radius: 22),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: items.map((item) => _SettingsRow(item: item)).toList(),
      ),
    );
  }
}

class _SettingsItemData {
  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;
  final bool showDivider;
  final Widget? trailingBadge;

  const _SettingsItemData({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.showDivider = true,
    this.trailingBadge,
  });
}

class _SettingsRow extends StatelessWidget {
  final _SettingsItemData item;

  const _SettingsRow({required this.item});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: item.onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          decoration: BoxDecoration(
            border: item.showDivider
                ? Border(
                    bottom: BorderSide(
                      color: CupertinoColors.systemGrey6.withValues(alpha: 0.9),
                    ),
                  )
                : null,
          ),
          child: Row(
            children: [
              _IconSquare(icon: item.icon, color: item.color),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  item.title,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: accountHeadline,
                  ),
                ),
              ),
              if (item.trailingBadge != null)
                item.trailingBadge!
              else
                Icon(
                  CupertinoIcons.chevron_left,
                  size: 16,
                  color: Colors.grey.shade300,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconSquare extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _IconSquare({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 21),
    );
  }
}

class _LogoutCard extends StatelessWidget {
  final VoidCallback onTap;

  const _LogoutCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: CupertinoColors.systemRed.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: CupertinoColors.systemRed.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  CupertinoIcons.square_arrow_left,
                  color: CupertinoColors.systemRed,
                  size: 21,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Text(
                  'تسجيل الخروج',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: CupertinoColors.systemRed,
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

class _DeleteAccountLink extends StatelessWidget {
  final VoidCallback onTap;

  const _DeleteAccountLink({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: CupertinoColors.systemRed,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      ),
      child: const Text(
        'حذف الحساب نهائياً',
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          decoration: TextDecoration.underline,
          decorationColor: CupertinoColors.systemRed,
        ),
      ),
    );
  }
}

Future<void> _showEditProfileDialog(
  BuildContext context,
  AppProvider provider,
  CustomerService customer,
) async {
  final nameController = TextEditingController(text: customer.customerName);
  final phoneController = TextEditingController(text: customer.customerPhone);
  String? selectedAvatarBase64 = customer.customerAvatarBase64;
  var avatarRemoved = false;
  final savedIds = IraqAdminAreaPicker.idsFromNames(
    governorate: customer.customerGovernorate,
    district: customer.customerDistrict,
    locality: customer.customerLocality,
  );
  String? selectedGovernorateId = savedIds.governorateId;
  String? selectedDistrictId = savedIds.districtId;
  String? selectedLocalityId = savedIds.localityId;
  var isSaving = false;

  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setStateDialog) {
          final Widget avatarPreview;
          if (selectedAvatarBase64 != null && selectedAvatarBase64!.isNotEmpty) {
            avatarPreview = AppImage(
              imageData: selectedAvatarBase64,
              width: 72,
              height: 72,
              borderRadius: BorderRadius.circular(36),
            );
          } else {
            avatarPreview = const CircleAvatar(
              radius: 36,
              backgroundColor: AppColors.accent,
              child: Icon(
                CupertinoIcons.person_fill,
                color: Colors.white,
                size: 38,
              ),
            );
          }

          return PopScope(
            canPop: !isSaving,
            child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: const Text(
              'تعديل الملف الشخصي',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.accent, width: 2),
                        ),
                        child: avatarPreview,
                      ),
                      if (selectedAvatarBase64 != null &&
                          selectedAvatarBase64!.isNotEmpty &&
                          !isSaving)
                        Positioned(
                          top: 0,
                          left: 0,
                          child: ImageRemoveButton(
                            onRemove: () => setStateDialog(() {
                              selectedAvatarBase64 = null;
                              avatarRemoved = true;
                            }),
                            title: 'حذف الصورة الشخصية؟',
                            message:
                                'سيتم إزالة الصورة الحالية ويمكنك اختيار صورة أخرى.',
                          ),
                        ),
                      GestureDetector(
                        onTap: isSaving
                            ? null
                            : () async {
                          final picked = await AppHelpers.pickImage(context);
                          if (picked == null) return;

                          final imageRef =
                              await provider.uploadImage(File(picked.path));
                          if (!context.mounted) return;
                          if (imageRef != null) {
                            setStateDialog(() {
                              selectedAvatarBase64 = imageRef;
                            });
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'تعذر رفع الصورة. تحقق من الاتصال وحاول مجدداً.',
                                  style: TextStyle(fontFamily: 'Cairo'),
                                ),
                              ),
                            );
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            CupertinoIcons.camera_fill,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  IgnorePointer(
                    ignoring: isSaving,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _profileField(
                          label: 'الاسم',
                          controller: nameController,
                        ),
                        const SizedBox(height: 12),
                        _profileField(
                          label: 'رقم الهاتف',
                          controller: phoneController,
                          keyboardType: TextInputType.phone,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  IgnorePointer(
                    ignoring: isSaving,
                    child: IraqAdminAreaPicker(
                      governorateId: selectedGovernorateId,
                      districtId: selectedDistrictId,
                      localityId: selectedLocalityId,
                      onGovernorateChanged: (value) {
                        setStateDialog(() {
                          selectedGovernorateId = value;
                          selectedDistrictId = null;
                          selectedLocalityId = null;
                        });
                      },
                      onDistrictChanged: (value) {
                        setStateDialog(() {
                          selectedDistrictId = value;
                          selectedLocalityId = null;
                        });
                      },
                      onLocalityChanged: (value) {
                        setStateDialog(() => selectedLocalityId = value);
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      AppColors.accent.withValues(alpha: 0.65),
                  disabledForegroundColor: Colors.white,
                ),
                onPressed: isSaving
                    ? null
                    : () async {
                        final selectedArea = IraqAdminAreaPicker.resolve(
                          governorateId: selectedGovernorateId,
                          districtId: selectedDistrictId,
                          localityId: selectedLocalityId,
                        );
                        if (selectedArea == null) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'اختر منطقة متاحة: الصويرة أو المزرعة أو التنمية',
                                style: TextStyle(fontFamily: 'Cairo'),
                              ),
                            ),
                          );
                          return;
                        }
                        setStateDialog(() => isSaving = true);
                        try {
                          await customer.updateCustomerProfile(
                            name: nameController.text,
                            phone: phoneController.text,
                            address: selectedArea.areaLabel,
                            governorate: selectedArea.governorateNameAr,
                            district: selectedArea.districtNameAr,
                            locality: selectedArea.localityNameAr,
                            avatarBase64:
                                avatarRemoved ? '' : selectedAvatarBase64,
                          );
                          if (!dialogContext.mounted) return;
                          Navigator.pop(dialogContext);
                        } catch (error) {
                          if (!dialogContext.mounted) return;
                          setStateDialog(() => isSaving = false);
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'تعذر حفظ التعديل. حاول مرة أخرى.',
                                style: TextStyle(fontFamily: 'Cairo'),
                              ),
                            ),
                          );
                        }
                      },
                child: isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Text('حفظ'),
              ),
            ],
          ),
          );
        },
      );
    },
  );
}

Widget _profileField({
  required String label,
  required TextEditingController controller,
  TextInputType keyboardType = TextInputType.text,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          color: Colors.grey,
          fontFamily: 'Cairo',
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          filled: true,
          fillColor: const Color(0xFFF7F8FC),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    ],
  );
}