import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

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

  const ShopBackButton({super.key, this.hide = false});

  @override
  Widget build(BuildContext context) {
    if (hide) return const SizedBox.shrink();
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
          child: Center(
            child: Icon(
              Icons.arrow_forward_ios_rounded,
              size: 20,
              color: const Color(0xFFE84A3A),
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
  final VoidCallback onTap;
  final bool isFavorite;
  final VoidCallback? onFavorite;

  /// البرتقالي الأساسي للتطبيق.
  static const Color _brandOrange = Color(0xFFF5A01D);

  /// برتقالي أفتح بنسبة ~50% (مزج مع الأبيض).
  static const Color _softOrange = Color(0xFFFAD08E);

  /// خلفية كريمية برتقالية خفيفة.
  static const Color _cardFill = Color(0xFFFFF6EB);

  const ShopRestaurantCard({
    super.key,
    required this.data,
    required this.isRestaurant,
    this.contactOnly = false,
    this.providerTitleAr,
    required this.onTap,
    this.isFavorite = false,
    this.onFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final profile = Map<String, dynamic>.from(data['profile'] as Map);
    final isOpenNow = MerchantProfileFields.isAcceptingCustomerCalls(profile);
    final storeName = MerchantProfileFields.name(profile);
    final description = profile['description']?.toString().trim() ?? '';
    final logo = ImageStorageService.merchantUploadedImageRef(
      profile['logo_image_url'] ??
          profile['logoImageBase64'] ??
          profile['profile_image_base64'] ??
          profile['cover_image_url'],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            _cardFill,
            Color(0xFFFFFBF6),
            Colors.white,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _softOrange.withValues(alpha: 0.85)),
        boxShadow: [
          BoxShadow(
            color: _brandOrange.withValues(alpha: 0.12),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          splashColor: _brandOrange.withValues(alpha: 0.08),
          highlightColor: _brandOrange.withValues(alpha: 0.04),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // الاسم على اليمين
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        storeName.isNotEmpty
                            ? storeName
                            : (isRestaurant ? 'مطعم' : 'متجر'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: Color(0xFF2A1A10),
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isOpenNow
                                  ? const Color(0xFFE8F5E9)
                                  : const Color(0xFFF0F0F0),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: isOpenNow
                                        ? const Color(0xFF43A047)
                                        : Colors.grey,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  isOpenNow ? 'مفتوح الآن' : 'مغلق',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: isOpenNow
                                        ? const Color(0xFF2E7D32)
                                        : Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!contactOnly && onFavorite != null) ...[
                            const Spacer(),
                            Material(
                              color: Colors.white.withValues(alpha: 0.9),
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: onFavorite,
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Icon(
                                    isFavorite
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    color: isFavorite
                                        ? const Color(0xFFE53935)
                                        : _brandOrange.withValues(alpha: 0.7),
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            color: const Color(0xFF6B4E2E).withValues(alpha: 0.75),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // الشعار على اليسار بإطار برتقالي فاتح
                Container(
                  width: 76,
                  height: 76,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        _softOrange,
                        _brandOrange.withValues(alpha: 0.55),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _brandOrange.withValues(alpha: 0.18),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: ColoredBox(
                      color: Colors.white,
                      child: AppImage(
                        imageData: logo,
                        fit: BoxFit.cover,
                      ),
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
