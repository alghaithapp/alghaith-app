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
    merchantOpenTime:
        MerchantProfileFields.timeFromMap(profile, isOpen: true),
    merchantCloseTime:
        MerchantProfileFields.timeFromMap(profile, isOpen: false),
    merchantIsOpen: profile['is_open'] is bool
        ? profile['is_open'] as bool
        : null,
    avgPriceLabelAr: '',
    avgPriceLabelEn: '',
    actionLabelAr: isRestaurant ? 'عرض القائمة' : 'عرض المتجر',
    actionLabelEn: isRestaurant ? 'View menu' : 'View store',
  );
}

// ── Back Button ────────────────────────────────────────────

class ShopBackButton extends StatelessWidget {
  final bool hide;
  final bool onPrimary;

  const ShopBackButton({super.key, this.hide = false, this.onPrimary = false});

  @override
  Widget build(BuildContext context) {
    if (hide) return const SizedBox.shrink();
    if (onPrimary) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.of(context).maybePop(),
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
        onTap: () => Navigator.of(context).maybePop(),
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

// ── بطاقة متجر/مطعم عصرية (برتقالي فاتح ~50%) ─────────────

class ShopRestaurantCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool isRestaurant;
  final bool contactOnly;
  final String? providerTitleAr;
  final bool showHours;
  final bool healthBeautySubtitle;
  final bool printingAdsSubtitle;
  final bool showDoctorSpecialty;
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
    required this.onTap,
    this.isFavorite = false,
    this.onFavorite,
  });

  static String _printingKindLabel(Map<String, dynamic> profile) {
    final pinned = EdenPrinting.storeForProfile(profile);
    if (pinned != null) {
      if (pinned.id == EdenPrinting.alghaithAds.id) return 'دعاية وإعلان';
      return 'مطبعة';
    }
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

  @override
  Widget build(BuildContext context) {
    final profile = Map<String, dynamic>.from(data['profile'] as Map);
    final isOpenNow = MerchantProfileFields.isAcceptingCustomerCalls(profile);
    final storeName = MerchantProfileFields.name(profile);
    final description = profile['description']?.toString().trim() ?? '';
    final address = MerchantProfileFields.addressFromMap(profile);
    final hours = MerchantProfileFields.workingHoursLabel(profile);
    final specialty = MerchantProfileFields.specialty(profile);
    final providerTitle = (providerTitleAr ?? '').trim();
    final String typeLabel;
    if (isRestaurant) {
      typeLabel = FoodVenueTypes.displayVenueLabel(
        restaurantCategory: profile['restaurantCategory'] ??
            profile['restaurant_category']?.toString(),
        serviceSubCategory: profile['serviceSubCategory'] ??
            profile['service_sub_category']?.toString(),
      );
    } else if (printingAdsSubtitle) {
      final section =
          providerTitle.isNotEmpty ? providerTitle : 'مطابع وإعلانات';
      typeLabel = '${_printingKindLabel(profile)} · $section';
    } else if (contactOnly) {
      if (providerTitle.isEmpty) {
        typeLabel = 'خدمة';
      } else if (showDoctorSpecialty && specialty.isNotEmpty) {
        typeLabel = '$specialty · $providerTitle';
      } else if (healthBeautySubtitle) {
        typeLabel = '$providerTitle · صحة وجمال';
      } else {
        typeLabel = providerTitle;
      }
    } else {
      typeLabel = 'متجر';
    }
    final logo = ImageStorageService.merchantUploadedImageRef(
      profile['logo_image_url'] ??
          profile['logoImageBase64'] ??
          profile['profile_image_base64'] ??
          profile['cover_image_url'],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EEF0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x10000000),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          splashColor: AppColors.primary.withValues(alpha: 0.06),
          highlightColor: AppColors.primary.withValues(alpha: 0.03),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // التفاصيل على اليمين (RTL)، الصورة على اليسار
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              storeName.isNotEmpty
                                  ? storeName
                                  : typeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                                color: AppColors.textPrimary,
                                height: 1.25,
                              ),
                            ),
                          ),
                          if (!contactOnly && onFavorite != null)
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: onFavorite,
                                child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    start: 4,
                                  ),
                                  child: Icon(
                                    isFavorite
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    color: isFavorite
                                        ? const Color(0xFFE53935)
                                        : AppColors.accent,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        typeLabel,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      if (description.isNotEmpty &&
                          !((contactOnly || printingAdsSubtitle) &&
                              showHours)) ...[
                        const SizedBox(height: 8),
                        Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12.5,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                      if (address.isNotEmpty) ...[
                        const SizedBox(height: 8),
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
                      if (showHours && hours != 'غير محدد') ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.access_time_rounded,
                              size: 15,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'الدوام: $hours',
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
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // صورة مربعة على يسار الشاشة + حالة الفتح أسفل المنتصف
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 92,
                    height: 92,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        logo != null && logo.toString().trim().isNotEmpty
                            ? AppImage(
                                imageData: logo,
                                width: 92,
                                height: 92,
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
                                                  ? Icons
                                                      .medical_services_outlined
                                                  : providerTitle
                                                          .contains('صيدل')
                                                      ? Icons
                                                          .local_pharmacy_outlined
                                                      : Icons
                                                          .storefront_rounded,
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
                              child: Text(
                                isOpenNow ? 'مفتوح الآن' : 'مغلق',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  height: 1.1,
                                ),
                              ),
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
        ),
      ),
    );
  }
}

// ── Stat Item ──────────────────────────────────────────────

class ShopStatItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? color;

  const ShopStatItem({super.key, required this.label, required this.value, required this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 16, color: color ?? Colors.grey.shade600),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, height: 1),
        ),
        Text(
          label,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 10, color: Colors.grey, height: 1.2),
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

  const ShopActionBtn({super.key, required this.label, required this.icon, required this.color, required this.onTap});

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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            padding: EdgeInsets.zero,
          ),
          onPressed: onTap,
          icon: Icon(icon, color: color, size: 20),
          label: Text(
            label,
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900, color: color, fontSize: 13),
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
                color: Color(0xFFF5A01D), size: 32),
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
                backgroundColor: const Color(0xFFF5A01D),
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
  const ShopErrorState({super.key, required this.onRetry, this.label = 'المحتوى'});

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
