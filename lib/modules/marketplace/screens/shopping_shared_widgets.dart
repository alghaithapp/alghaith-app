import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/catalog/food_venue_types.dart';
import '../../../core/eden_printing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../services/image_storage_service.dart';
import '../../../utils/extensions.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../utils/extensions.dart';
import '../../chat/utils/chat_navigation.dart';
import '../../../utils/guest_gate.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/internal_contact_buttons.dart';
import '../../../widgets/whatsapp_icon.dart';
import 'shopping_store_menu_screen.dart';

// ── Store Kind Enum ────────────────────────────────────────

enum MerchantStoreKind { shopping, restaurant }

/// معرّف ثابت لمفضلة المطعم/المتجر (مشترك بين القائمة وصفحة التفاصيل).
String storeFavoriteId(
  Map<String, dynamic> profile, {
  required bool isRestaurant,
}) {
  final phone = MerchantProfileFields.merchantInternalContactPhone(profile);
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) {
    final fallback = profile['user_id']?.toString() ??
        profile['id']?.toString() ??
        profile['store_name']?.toString() ??
        'unknown';
    return isRestaurant ? 'restaurant_$fallback' : 'store_$fallback';
  }
  return isRestaurant ? 'restaurant_$digits' : 'store_$digits';
}

ListItem storeListItemFromProfile(
  Map<String, dynamic> profile, {
  required bool isRestaurant,
}) {
  final phone = MerchantProfileFields.merchantInternalContactPhone(profile);
  final name = MerchantProfileFields.name(profile);
  final image = ImageStorageService.merchantUploadedImageRef(
        profile['logo_image_url'] ??
            profile['logoImageBase64'] ??
            profile['profile_image_base64'] ??
            profile['cover_image_url'] ??
            profile['coverImageBase64'],
      )?.trim() ??
      '';
  return ListItem(
    id: storeFavoriteId(profile, isRestaurant: isRestaurant),
    nameAr: name.isNotEmpty ? name : (isRestaurant ? 'مطعم' : 'متجر'),
    nameEn: name,
    descriptionAr: profile['description']?.toString() ?? '',
    descriptionEn: profile['description_en']?.toString() ?? '',
    price: 0,
    rating: (profile['rating'] as num?)?.toDouble(),
    category: isRestaurant ? 'restaurant' : 'product',
    categoryLabelAr: isRestaurant ? 'مطعم' : 'متجر',
    categoryLabelEn: isRestaurant ? 'Restaurant' : 'Store',
    image: image.isNotEmpty
        ? image
        : (isRestaurant
            ? 'assets/images/cat_restaurant.png'
            : 'assets/images/cat_shopping.png'),
    address: MerchantProfileFields.addressFromMap(profile),
    merchantPhone: phone,
    merchantStoreName: name,
    merchantOpenTime: MerchantProfileFields.timeFromMap(profile, isOpen: true),
    merchantCloseTime:
        MerchantProfileFields.timeFromMap(profile, isOpen: false),
    merchantIsOpen:
        profile['is_open'] is bool ? profile['is_open'] as bool : null,
    avgPriceLabelAr: '',
    avgPriceLabelEn: '',
    actionLabelAr: isRestaurant ? 'عرض القائمة' : 'عرض المتجر',
    actionLabelEn: isRestaurant ? 'View menu' : 'View store',
  );
}

/// يعيد رقم/معرّف التاجر من عنصر مفضلة متجر/مطعم.
String? merchantPhoneFromStoreFavorite(ListItem item) {
  final direct = item.merchantPhone?.trim();
  if (direct != null && direct.isNotEmpty) return direct;
  for (final prefix in ['restaurant_', 'store_']) {
    if (!item.id.startsWith(prefix)) continue;
    final suffix = item.id.substring(prefix.length).trim();
    if (suffix.isNotEmpty && suffix != 'unknown') return suffix;
  }
  return null;
}

/// ملف متجر أدنى لفتح القائمة من المفضلة (عكس [storeListItemFromProfile]).
Map<String, dynamic> storeProfileFromListItem(ListItem item) {
  final phone = merchantPhoneFromStoreFavorite(item) ?? '';
  final imageRef = (item.imageBase64 ?? item.image).trim();
  final profile = <String, dynamic>{
    'store_name': (item.merchantStoreName ?? item.nameAr).trim(),
    'phone': phone,
    'description': item.descriptionAr,
    'address': item.address ?? '',
    'rating': item.rating,
    'is_open': item.merchantIsOpen,
    'open_time': item.merchantOpenTime,
    'close_time': item.merchantCloseTime,
  };
  if (imageRef.isNotEmpty && !imageRef.startsWith('assets/')) {
    profile['logo_image_url'] = imageRef;
    profile['cover_image_url'] = imageRef;
  }
  if (item.merchantLatitude != null) {
    profile['latitude'] = item.merchantLatitude;
  }
  if (item.merchantLongitude != null) {
    profile['longitude'] = item.merchantLongitude;
  }
  if (item.merchantIsFrozen != null) {
    profile['is_frozen'] = item.merchantIsFrozen;
  }
  return profile;
}

// ── Back Button ────────────────────────────────────────────

class ShopBackButton extends StatelessWidget {
  final bool hide;
  final bool onPrimary;
  final VoidCallback? onPressed;

  const ShopBackButton({
    super.key,
    this.hide = false,
    this.onPrimary = false,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    if (hide) return const SizedBox.shrink();
    final effectiveOnPressed =
        onPressed ?? () => Navigator.of(context).maybePop();
    if (onPrimary) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: effectiveOnPressed,
          borderRadius: BorderRadius.circular(16),
          child: const SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 20,
                color: AppColors.accent,
              ),
            ),
          ),
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: effectiveOnPressed,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFFE84A3A).withValues(alpha: 0.15),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFE84A3A).withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Center(
            child: Icon(
              Icons.arrow_forward_ios_rounded,
              size: 20,
              color: Color(0xFFE84A3A),
            ),
          ),
        ),
      ),
    );
  }
}

// ── بطاقة متجر/مطعم مطابقة لموكابات القائمة الأفقية ─────────────

enum ShopCardTrailingStyle { favorite, chevron, none }

enum ShopHoursRowStyle {
  none,

  /// مثل الصيدلية: أيقونة ساعة + الساعات فقط
  plain,

  /// مثل المهنيين: الدوام …
  dutyPrefix,

  /// مثل المطابع: خط منقط + تفتح اليوم + الساعات
  openToday,
}

class ShopRestaurantCard extends StatelessWidget {
  static const double _imageSize = 92;
  static const int _descriptionWordLimit = 12;

  final Map<String, dynamic> data;
  final bool isRestaurant;
  final bool contactOnly;
  final String? providerTitleAr;
  final bool showHours;
  final bool healthBeautySubtitle;
  final bool printingAdsSubtitle;
  final bool showDoctorSpecialty;

  /// أسلوب قائمة الموكاب (عنوان تركوازي، أيقونات تركواز، شارة بقطة)
  final bool directoryMockupStyle;
  final ShopCardTrailingStyle trailingStyle;
  final ShopHoursRowStyle hoursRowStyle;
  final bool showCategory;
  final bool showAddress;
  final bool centerNameAndDescription;
  final VoidCallback onTap;
  final bool isFavorite;
  final VoidCallback? onFavorite;

  const ShopRestaurantCard({
    super.key,
    required this.data,
    required this.isRestaurant,
    this.contactOnly = false,
    this.providerTitleAr,
    this.showHours = false,
    this.healthBeautySubtitle = false,
    this.printingAdsSubtitle = false,
    this.showDoctorSpecialty = false,
    this.directoryMockupStyle = false,
    this.trailingStyle = ShopCardTrailingStyle.favorite,
    this.hoursRowStyle = ShopHoursRowStyle.none,
    this.showCategory = false,
    this.showAddress = false,
    this.centerNameAndDescription = true,
    required this.onTap,
    this.isFavorite = false,
    this.onFavorite,
  });

  static String _printingKindLabel(Map<String, dynamic> profile) {
    final pinned = EdenPrinting.storeForProfile(profile);
    if (pinned != null) return pinned.kindLabel;
    final blob =
        '${MerchantProfileFields.name(profile)} ${profile['description'] ?? ''}'
            .toLowerCase();
    if (blob.contains('دعاي') ||
        blob.contains('اعلان') ||
        blob.contains('إعلان')) {
      return 'دعاية وإعلان';
    }
    return 'مطبعة';
  }

  static String truncateDescriptionWords(
    String text, {
    int maxWords = _descriptionWordLimit,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    final words = trimmed.split(RegExp(r'\s+'));
    if (words.length <= maxWords) return trimmed;
    return '${words.take(maxWords).join(' ')}…';
  }

  static List<String> _typeParts({
    required bool isRestaurant,
    required Map<String, dynamic> profile,
    required bool printingAdsSubtitle,
    required bool contactOnly,
    required bool showDoctorSpecialty,
    required bool healthBeautySubtitle,
    required String providerTitle,
    required String specialty,
  }) {
    if (isRestaurant) {
      return [
        FoodVenueTypes.displayVenueLabel(
          restaurantCategory: profile['restaurantCategory'] ??
              profile['restaurant_category']?.toString(),
          serviceSubCategory: profile['serviceSubCategory'] ??
              profile['service_sub_category']?.toString(),
        ),
      ];
    }
    if (printingAdsSubtitle) {
      final section =
          providerTitle.isNotEmpty ? providerTitle : 'مطابع وإعلانات';
      return [_printingKindLabel(profile), section];
    }
    if (contactOnly) {
      if (providerTitle.isEmpty) return ['خدمة'];
      if (showDoctorSpecialty && specialty.isNotEmpty) {
        return [specialty, providerTitle];
      }
      if (healthBeautySubtitle) {
        return [providerTitle, 'صحة وجمال'];
      }
      return [providerTitle];
    }
    return ['متجر'];
  }

  @override
  Widget build(BuildContext context) {
    final rawProfile = data['profile'];
    final profile = Map<String, dynamic>.from(
      rawProfile is Map ? rawProfile : data,
    );
    final isOpenNow = MerchantProfileFields.isAcceptingCustomerCalls(profile);
    final storeName = MerchantProfileFields.name(profile);
    final description = profile['description']?.toString().trim() ?? '';
    final cardDescription = truncateDescriptionWords(description);
    final address = MerchantProfileFields.addressFromMap(profile);
    final hours = MerchantProfileFields.workingHoursLabel(profile);
    final specialty = MerchantProfileFields.specialtiesLabel(profile);
    final workingDays = showDoctorSpecialty
        ? MerchantProfileFields.workingDaysLabel(profile)
        : '';
    final providerTitle = (providerTitleAr ?? '').trim();
    final typeParts = _typeParts(
      isRestaurant: isRestaurant,
      profile: profile,
      printingAdsSubtitle: printingAdsSubtitle,
      contactOnly: contactOnly,
      showDoctorSpecialty: showDoctorSpecialty,
      healthBeautySubtitle: healthBeautySubtitle,
      providerTitle: providerTitle,
      specialty: specialty,
    );
    final typeLabel = typeParts.join(' · ');
    final logo = ImageStorageService.merchantUploadedImageRef(
      profile['logo_image_url'] ??
          profile['logoImageBase64'] ??
          profile['profile_image_base64'] ??
          profile['cover_image_url'],
    );
    final resolvedHoursStyle = hoursRowStyle != ShopHoursRowStyle.none
        ? hoursRowStyle
        : (showHours ? ShopHoursRowStyle.plain : ShopHoursRowStyle.none);
    final showHoursRow =
        resolvedHoursStyle != ShopHoursRowStyle.none && hours != 'غير محدد';
    final titleColor =
        directoryMockupStyle ? AppColors.primary : AppColors.textPrimary;
    final iconColor =
        directoryMockupStyle ? AppColors.primary : AppColors.textSecondary;
    final effectiveTrailing = trailingStyle;

    Widget? trailingAction;
    if (effectiveTrailing == ShopCardTrailingStyle.favorite &&
        onFavorite != null) {
      trailingAction = Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onFavorite,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 4),
            child: Icon(
              isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: isFavorite ? const Color(0xFFE53935) : AppColors.accent,
              size: 22,
            ),
          ),
        ),
      );
    } else if (effectiveTrailing == ShopCardTrailingStyle.chevron) {
      trailingAction = const Padding(
        padding: EdgeInsetsDirectional.only(start: 2),
        child: Icon(
          Icons.chevron_left_rounded,
          color: AppColors.primary,
          size: 22,
        ),
      );
    }

    final titleFontSize = centerNameAndDescription ? 18.0 : 16.0;
    final titleStyle = TextStyle(
      fontFamily: 'Cairo',
      fontWeight: FontWeight.w900,
      fontSize: titleFontSize,
      color: titleColor,
      height: 1.3,
      letterSpacing: 0.15,
    );
    final descriptionStyle = TextStyle(
      fontFamily: 'Cairo',
      fontSize: centerNameAndDescription ? 14.0 : 12.5,
      height: 1.4,
      fontWeight: FontWeight.w600,
      color: AppColors.textSecondary,
    );
    final showDescription = cardDescription.isNotEmpty &&
        !((contactOnly || printingAdsSubtitle) && showHoursRow);

    Widget buildDescriptionText({required TextAlign align}) {
      return SizedBox(
        width: centerNameAndDescription ? double.infinity : null,
        child: Text(
          cardDescription,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          textScaler: TextScaler.noScaling,
          style: descriptionStyle,
        ),
      );
    }

    Widget buildTitleText() {
      return SizedBox(
        width: double.infinity,
        child: Text(
          storeName.isNotEmpty ? storeName : typeLabel,
          textAlign:
              centerNameAndDescription ? TextAlign.center : TextAlign.start,
          textScaler: TextScaler.noScaling,
          style: titleStyle,
        ),
      );
    }

    Widget buildTitleRow() {
      if (centerNameAndDescription) {
        return buildTitleText();
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: buildTitleText()),
          if (trailingAction != null) trailingAction!,
        ],
      );
    }

    Widget buildTextColumn() {
      if (centerNameAndDescription) {
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            buildTitleRow(),
            if (showDescription) ...[
              const SizedBox(height: 8),
              buildDescriptionText(align: TextAlign.center),
            ],
          ],
        );
      }

      final children = <Widget>[
        buildTitleRow(),
        if (showCategory) ...[
          const SizedBox(height: 4),
          _GoldDotTypeLine(parts: typeParts),
        ],
        if (showDescription) ...[
          const SizedBox(height: 8),
          buildDescriptionText(
            align:
                centerNameAndDescription ? TextAlign.center : TextAlign.start,
          ),
        ],
        if (showAddress && address.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.location_on_rounded,
                size: 15,
                color: iconColor,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  address,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (showDoctorSpecialty && workingDays.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.calendar_month_outlined,
                size: 15,
                color: iconColor,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  workingDays,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (showHoursRow) ...[
          if (resolvedHoursStyle == ShopHoursRowStyle.openToday) ...[
            const SizedBox(height: 8),
            CustomPaint(
              painter: _DottedLinePainter(
                color: const Color(0xFFD5DEE2),
              ),
              child: const SizedBox(
                width: double.infinity,
                height: 1,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.access_time_rounded,
                  size: 15,
                  color: const Color(0xFF2E7D32),
                ),
                const SizedBox(width: 4),
                const Text(
                  'تفتح اليوم',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF2E7D32),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hours,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.access_time_rounded,
                  size: 15,
                  color: iconColor,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    resolvedHoursStyle == ShopHoursRowStyle.dutyPrefix
                        ? 'الدوام $hours'
                        : hours,
                    maxLines: showDoctorSpecialty ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ];

      return Column(
        mainAxisAlignment: centerNameAndDescription
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        crossAxisAlignment: centerNameAndDescription
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: children,
      );
    }

    Widget buildLogoTile() {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: _imageSize,
          height: _imageSize,
          child: Stack(
            fit: StackFit.expand,
            children: [
              logo != null && logo.toString().trim().isNotEmpty
                  ? AppImage(
                      imageData: logo,
                      width: _imageSize,
                      height: _imageSize,
                      fit: BoxFit.cover,
                    )
                  : ColoredBox(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      child: Icon(
                        isRestaurant
                            ? Icons.restaurant_rounded
                            : printingAdsSubtitle ||
                                    providerTitle.contains('مطابع')
                                ? Icons.print_rounded
                                : providerTitle.contains('صالون')
                                    ? Icons.content_cut_rounded
                                    : providerTitle.contains('أطب')
                                        ? Icons.medical_services_outlined
                                        : providerTitle.contains('صيدل')
                                            ? Icons.local_pharmacy_outlined
                                            : Icons.storefront_rounded,
                        color: AppColors.primary,
                        size: 34,
                      ),
                    ),
              Positioned(
                left: 6,
                right: 6,
                bottom: 6,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isOpenNow
                          ? AppColors.primary.withValues(alpha: 0.92)
                          : Colors.black.withValues(alpha: 0.62),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (directoryMockupStyle && isOpenNow) ...[
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: Color(0xFF4CAF50),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          isOpenNow
                              ? (printingAdsSubtitle ? 'مفتوح الآن' : 'مفتوح')
                              : 'مغلق',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget buildContentRow() {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _imageSize),
                child: Align(
                  alignment: Alignment.center,
                  child: buildTextColumn(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: _imageSize,
              child: Center(
                child: buildLogoTile(),
              ),
            ),
          ],
        ),
      );
    }

    final cardBody = Stack(
      clipBehavior: Clip.none,
      children: [
        buildContentRow(),
        if (centerNameAndDescription && trailingAction != null)
          PositionedDirectional(
            top: -2,
            start: -2,
            child: trailingAction!,
          ),
      ],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: AppColors.primary.withValues(alpha: 0.06),
          highlightColor: AppColors.primary.withValues(alpha: 0.03),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: centerNameAndDescription ? cardBody : buildContentRow(),
          ),
        ),
      ),
    );
  }
}

class _GoldDotTypeLine extends StatelessWidget {
  const _GoldDotTypeLine({required this.parts});

  final List<String> parts;

  @override
  Widget build(BuildContext context) {
    if (parts.isEmpty) return const SizedBox.shrink();
    if (parts.length == 1) {
      return Text(
        parts.first,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Colors.grey.shade600,
        ),
      );
    }
    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Colors.grey.shade600,
        ),
        children: [
          for (var i = 0; i < parts.length; i++) ...[
            if (i > 0)
              const TextSpan(
                text: ' • ',
                style: TextStyle(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w900,
                ),
              ),
            TextSpan(text: parts[i]),
          ],
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _DottedLinePainter extends CustomPainter {
  _DottedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    const dash = 3.0;
    const gap = 3.0;
    var x = 0.0;
    final y = size.height / 2;
    while (x < size.width) {
      canvas.drawLine(
          Offset(x, y), Offset(math.min(x + dash, size.width), y), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DottedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

// ── Stat Item ──────────────────────────────────────────────

class ShopStatItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  const ShopStatItem(
      {super.key,
      required this.label,
      required this.value,
      required this.icon,
      this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 16, color: color ?? Colors.grey.shade600),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
              fontWeight: FontWeight.w900, fontSize: 14, height: 1),
        ),
        Text(
          label,
          style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 10,
              color: Colors.grey,
              height: 1.2),
        ),
      ],
    );
  }
}

// ── Action Button ──────────────────────────────────────────

class ShopActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const ShopActionBtn(
      {super.key,
      required this.label,
      required this.icon,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            padding: EdgeInsets.zero,
          ),
          onPressed: onTap,
          icon: Icon(icon, color: color, size: 20),
          label: Text(
            label,
            style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                color: color,
                fontSize: 13),
          ),
        ),
      ),
    );
  }
}

// ── Info Chip ──────────────────────────────────────────────

class ShopInfoChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const ShopInfoChip({super.key, required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.grey.shade700),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF4A4A4A)),
          ),
        ],
      ),
    );
  }
}

// ── Search Bar ─────────────────────────────────────────────

// ── Guest Mode Banner ──────────────────────────────────────

class ShopGuestBanner extends StatelessWidget {
  final VoidCallback onLogin;

  const ShopGuestBanner({super.key, required this.onLogin});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 20,
              offset: const Offset(0, -5))
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            const Icon(CupertinoIcons.lock_shield_fill,
                color: Color(0xFFF01008), size: 32),
            const SizedBox(width: 15),
            const Expanded(
              child: Text(
                'يمكنك التصفح الآن، ولإكمال الطلب يرجى تسجيل الدخول',
                style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    height: 1.4),
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton(
              onPressed: onLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF01008),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              child: const Text('دخول',
                  style: TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.white,
                      fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Error State ────────────────────────────────────────────

class ShopErrorState extends StatelessWidget {
  final VoidCallback onRetry;
  final String label;
  const ShopErrorState(
      {super.key, required this.onRetry, this.label = 'المحتوى'});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 60, color: Colors.red),
          const SizedBox(height: 16),
          Text(
            'تعذر تحميل $label حالياً',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
        ],
      ),
    );
  }
}

// ── No Results State ───────────────────────────────────────

class ShopNoResultsState extends StatelessWidget {
  final bool isBazaar;
  final bool hasStores;
  final bool hasSearch;
  final bool hasCuisineFilter;
  final String? emptyMessage;

  const ShopNoResultsState({
    super.key,
    this.isBazaar = false,
    this.hasStores = false,
    this.hasSearch = false,
    this.hasCuisineFilter = false,
    this.emptyMessage,
  });

  @override
  Widget build(BuildContext context) {
    String message;
    if (hasSearch || hasCuisineFilter) {
      message = 'لا توجد نتائج مطابقة لبحثك أو الفلتر الحالي';
    } else if (isBazaar) {
      message = hasStores
          ? 'لا توجد متاجر مطابقة للفلتر الحالي'
          : 'لا توجد متاجر معتمدة في بازار ومطاعم الغيث حالياً.\n'
              'يظهر المتجر للزبائن بعد موافقة الإدارة على عضوية البازار.';
    } else {
      message = emptyMessage ?? 'لا توجد متاجر متاحة حالياً';
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(CupertinoIcons.search, size: 60, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                color: Colors.grey.shade600,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Bazaar Kind Chip ───────────────────────────────────────

class ShopBazaarKindChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const ShopBazaarKindChip({
    super.key,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(
            color: selected ? color : const Color(0xFFF5F5F5),
            borderRadius: BorderRadius.circular(25),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.28),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: selected ? Colors.white : const Color(0xFF4A4A4A),
            ),
          ),
        ),
      ),
    );
  }
}
