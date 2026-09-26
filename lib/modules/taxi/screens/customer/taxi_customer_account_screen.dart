import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../providers/app_provider.dart';
import '../../../marketplace/providers/customer_provider_context.dart';
import '../../models/taxi_favorite_place.dart';
import '../../models/taxi_saved_place_use.dart';
import '../../providers/taxi_provider.dart';
import '../../widgets/taxi_party_avatar.dart';
import '../../../../widgets/image_remove_button.dart';
import 'taxi_saved_places_screen.dart';

const _muted = Color(0xFF6B7C80);
const _line = Color(0xFFD7E0E3);

/// حساب الزبون داخل خدمة التكسي — مستقل عن حساب التطبيق العام.
class TaxiCustomerAccountScreen extends StatefulWidget {
  final void Function(TaxiFavoritePlace place, TaxiSavedPlaceField field)?
      onUseSavedPlace;
  final VoidCallback? onOpenHistory;

  const TaxiCustomerAccountScreen({
    super.key,
    this.onUseSavedPlace,
    this.onOpenHistory,
  });

  @override
  State<TaxiCustomerAccountScreen> createState() =>
      _TaxiCustomerAccountScreenState();
}

class _TaxiCustomerAccountScreenState extends State<TaxiCustomerAccountScreen> {
  bool _isUploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final taxi = context.read<TaxiProvider>();
      taxi.loadFavoritePlaces();
      taxi.loadHistory();
    });
  }

  Future<void> _pickAvatar(AppProvider app) async {
    final customer = context.customerProvider;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
      maxWidth: 900,
    );
    if (picked == null || !mounted) return;

    setState(() => _isUploadingPhoto = true);
    try {
      final url = await app.uploadImage(File(picked.path));
      if (url != null && url.isNotEmpty) {
        await customer.updateCustomerProfile(avatarBase64: url);
      }
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  /// يحذف الصورة الشخصية ليتمكن المستخدم من اختيار صورة أخرى فوراً.
  Future<void> _removeAvatar() async {
    final confirmed = await confirmImageRemoval(
      context,
      title: 'حذف الصورة الشخصية؟',
      message: 'سيتم إزالة صورتك الحالية ويمكنك اختيار صورة أخرى.',
    );
    if (!confirmed || !mounted) return;

    setState(() => _isUploadingPhoto = true);
    try {
      await context.customerProvider.updateCustomerProfile(avatarBase64: '');
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  void _openSavedPlaces() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => TaxiSavedPlacesScreen(
          onPlaceSelected: (place, field) {
            Navigator.pop(ctx);
            widget.onUseSavedPlace?.call(place, field);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final customer = context.watchCustomerProvider();
    final taxi = context.watch<TaxiProvider>();
    final places = taxi.favoritePlaces;
    final name = customer.customerName.trim().isNotEmpty
        ? customer.customerName.trim()
        : 'زبون التكسي';
    final phone = customer.customerPhone.trim();
    final savedCount = places.length;
    final completedCount =
        taxi.requests.where((r) => r.isCompleted).length;
    final avatar = customer.customerAvatarBase64;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ProfileCard(
            name: name,
            phone: phone,
            avatarUrl: avatar,
            uploading: _isUploadingPhoto,
            onPickAvatar: () => _pickAvatar(app),
            onRemoveAvatar: (avatar ?? '').trim().isEmpty
                ? null
                : () => _removeAvatar(),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'عناوين محفوظة',
                  value: '$savedCount',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatCard(
                  label: 'رحلات مكتملة',
                  value: '$completedCount',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _MenuItem(
            icon: Icons.place_rounded,
            iconColor: AppColors.primary,
            iconBg: AppColors.primary.withValues(alpha: 0.1),
            title: 'عناويني المحفوظة',
            subtitle: savedCount == 0
                ? 'أضف المنزل والعمل وأماكن أخرى'
                : 'المنزل · العمل · أماكن أخرى',
            onTap: _openSavedPlaces,
          ),
          const SizedBox(height: 8),
          _MenuItem(
            icon: Icons.history_rounded,
            iconColor: const Color(0xFFC07A0A),
            iconBg: AppColors.accent.withValues(alpha: 0.14),
            title: 'سجل الرحلات',
            subtitle: 'عرض وإعادة طلب رحلة سابقة',
            onTap: widget.onOpenHistory,
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'عند اختيار عنوان محفوظ حدّد هل تريده كنقطة انطلاق أم وجهة، ثم أكمل الحقل الآخر من شاشة الطلب.',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF4FA01A),
                    ),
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

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.name,
    required this.phone,
    required this.avatarUrl,
    required this.uploading,
    required this.onPickAvatar,
    this.onRemoveAvatar,
  });

  final String name;
  final String phone;
  final String? avatarUrl;
  final bool uploading;
  final VoidCallback onPickAvatar;

  /// عند تمريره يظهر زر حذف الصورة الشخصية المرفوعة.
  final VoidCallback? onRemoveAvatar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              TaxiPartyAvatar(
                photoUrl: avatarUrl,
                displayName: name,
                radius: 32,
              ),
              if (uploading)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black38,
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: -2,
                bottom: -2,
                child: Material(
                  color: AppColors.primary,
                  shape: const CircleBorder(),
                  child: InkWell(
                    onTap: uploading ? null : onPickAvatar,
                    customBorder: const CircleBorder(),
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(
                        Icons.photo_camera_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              if (onRemoveAvatar != null && !uploading)
                Positioned(
                  right: -2,
                  top: -2,
                  child: ImageRemoveButton(
                    onRemove: onRemoveAvatar!,
                    padding: 5,
                    iconSize: 14,
                    title: 'حذف الصورة الشخصية؟',
                    message: 'سيتم إزالة صورتك الحالية ويمكنك اختيار صورة أخرى.',
                  ),
                ),
            ],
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
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF152024),
                  ),
                ),
                if (phone.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    phone,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _muted,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    'زبون تكسي الغيث',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'الصورة اختيارية — تظهر للكابتن عند طلبك',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF8A9699),
                    height: 1.35,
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

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: _muted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _line, width: 1.5),
          ),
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
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF152024),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _muted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left_rounded, color: Colors.grey.shade400),
            ],
          ),
        ),
      ),
    );
  }
}
