import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../providers/customer_checkout_context.dart';
import '../services/customer_checkout_service.dart';
import '../providers/customer_provider_context.dart';
import '../services/customer_service.dart';
import '../../../services/image_storage_service.dart';
import '../../../utils/extensions.dart';
import '../../chat/utils/chat_navigation.dart';
import '../../../utils/guest_gate.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_product_sections.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../widgets/app_image.dart';
import 'cart_screen.dart';
import 'product_details_screen.dart';
import 'shopping_shared_widgets.dart';

// ── Store Menu Screen ──────────────────────────────────────

class ShoppingStoreMenuScreen extends StatefulWidget {
  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> products;
  final ServiceCategory? subCategory;
  final MerchantStoreKind storeKind;

  const ShoppingStoreMenuScreen({
    super.key,
    required this.profile,
    required this.products,
    required this.subCategory,
    this.storeKind = MerchantStoreKind.shopping,
  });

  @override
  State<ShoppingStoreMenuScreen> createState() =>
      _ShoppingStoreMenuScreenState();
}

class _ShoppingStoreMenuScreenState extends State<ShoppingStoreMenuScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _cartIconKey = GlobalKey();
  int _cartPulseTick = 0;
  bool _showAppBarTitle = false;
  String? _selectedSectionId;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final show = _scrollController.offset > 100;
    if (show != _showAppBarTitle) {
      setState(() => _showAppBarTitle = show);
    }
  }

  void _animateAddToCart() {
    if (mounted) {
      setState(() {
        _cartPulseTick++;
      });
    }
  }

  List<Map<String, dynamic>> _filterProducts(List<Map<String, dynamic>> rows) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return rows;

    return rows.where((row) {
      final searchable = [
        row['name_ar']?.toString(),
        row['name_en']?.toString(),
        row['description_ar']?.toString(),
        row['description_en']?.toString(),
      ].whereType<String>().join(' ').toLowerCase();
      return searchable.contains(query);
    }).toList();
  }

  List<({String id, String label, List<Map<String, dynamic>> items})>
      _productGroups(List<Map<String, dynamic>> allProducts) {
    final filtered = _filterProducts(allProducts);
    final sections = MerchantProductSections.parseFromProfile(widget.profile);
    final query = _searchController.text.trim();
    final defaultLabel = widget.storeKind == MerchantStoreKind.restaurant
        ? 'قائمة الطعام'
        : 'المنتجات';

    if (sections.isEmpty || query.isNotEmpty) {
      return [
        (id: 'all', label: defaultLabel, items: filtered),
      ];
    }

    final groups =
        <({String id, String label, List<Map<String, dynamic>> items})>[];
    for (final section in sections) {
      final allowedIds = MerchantProductSections.filterProducts(
        products: allProducts,
        sections: sections,
        selectedKey: section.id,
      ).map((row) => row['id']?.toString()).toSet();
      final items = filtered
          .where((row) => allowedIds.contains(row['id']?.toString()))
          .toList();
      if (items.isEmpty) continue;
      groups.add((id: section.id, label: section.nameAr, items: items));
    }

    final otherIds = MerchantProductSections.filterProducts(
      products: allProducts,
      sections: sections,
      selectedKey: MerchantProductSections.otherKey,
    ).map((row) => row['id']?.toString()).toSet();
    final otherItems = filtered
        .where((row) => otherIds.contains(row['id']?.toString()))
        .toList();
    if (otherItems.isNotEmpty) {
      groups.add((
        id: MerchantProductSections.otherKey,
        label: 'أخرى',
        items: otherItems,
      ));
    }

    if (groups.isEmpty) {
      return [
        (id: 'all', label: defaultLabel, items: filtered),
      ];
    }
    return groups;
  }

  void _handleAddProduct(
    CustomerCheckoutService checkout,
    Map<String, dynamic> item,
  ) {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لإضافة المنتجات إلى السلة والتسوق.',
    )) {
      return;
    }
    final added = checkout.addStoreProductToCart(item, widget.profile);
    if (!added) {
      if (!mounted) return;
      final reason = checkout.lastCartBlockReason?.trim();
      showCupertinoDialog(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          content: Text(
            (reason != null && reason.isNotEmpty)
                ? reason
                : 'السلة تحتوي منتجات من قسم آخر (مثل العقارات أو السيارات) لا يمكن دمجها. أكمل طلبك الحالي أو افرغ السلة أولاً.',
          ),
          actions: [
            CupertinoDialogAction(
              child: const Text('حسنًا'),
              onPressed: () => Navigator.pop(dialogContext),
            ),
          ],
        ),
      );
      return;
    }
    _animateAddToCart();
  }

  @override
  Widget build(BuildContext context) {
    final checkout = context.checkoutProvider;
    final allProducts =
        widget.products.map((row) => Map<String, dynamic>.from(row)).toList();
    final groups = _productGroups(allProducts);
    final isRestaurant = widget.storeKind == MerchantStoreKind.restaurant;
    final customerPhone =
        MerchantProfileFields.merchantInternalContactPhone(widget.profile);
    final storeName =
        MerchantProfileFields.name(widget.profile).trim().isNotEmpty
            ? MerchantProfileFields.name(widget.profile).trim()
            : (widget.profile['store_name']?.toString() ?? 'المحل');
    final sections = MerchantProductSections.parseFromProfile(widget.profile);
    final showSectionChips =
        sections.isNotEmpty && _searchController.text.trim().isEmpty;
    final visibleGroups = !showSectionChips ||
            _selectedSectionId == null ||
            _selectedSectionId == 'all'
        ? groups
        : groups.where((g) => g.id == _selectedSectionId).toList();

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leadingWidth: 64,
        leading: Center(
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            elevation: 2,
            shadowColor: Colors.black26,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).maybePop(),
              child: const SizedBox(
                width: 42,
                height: 42,
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
        ),
        title: AnimatedOpacity(
          opacity: _showAppBarTitle ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Text(
            storeName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 17,
              color: Colors.white,
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: Selector<CustomerCheckoutService, int>(
              selector: (_, checkout) => checkout.cartCount,
              builder: (context, cartCount, _) => ShopStoreCartNavButton(
                key: _cartIconKey,
                count: cartCount,
                pulseTick: _cartPulseTick,
                onPrimary: true,
                onTap: () {
                  Navigator.of(context).push(
                    CupertinoPageRoute(builder: (_) => const CartScreen()),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        controller: _scrollController,
        padding: EdgeInsets.zero,
        children: [
          ShopStoreHeader(
            profile: widget.profile,
            merchantPhone: customerPhone,
            chatLabel: 'مراسلة',
            callLabel: 'اتصال',
            onMessage: () {
              if (!GuestGate.requireAccount(
                context,
                message: isRestaurant
                    ? 'سجّل دخولك للتواصل مع المطعم.'
                    : 'سجّل دخولك للتواصل مع المتجر.',
              )) {
                return;
              }
              if (customerPhone.isEmpty) return;
              ChatNavigation.openStoreChat(
                context,
                merchantPhone: customerPhone,
                storeName: storeName,
                merchantProfile: widget.profile,
              );
            },
            onCall: () {
              if (!GuestGate.requireAccount(
                context,
                message: isRestaurant
                    ? 'سجّل دخولك للاتصال بالمطعم.'
                    : 'سجّل دخولك للاتصال بالمتجر.',
              )) {
                return;
              }
              if (customerPhone.isEmpty) return;
              AppHelpers.makePhoneCall(customerPhone);
            },
          ),
          Container(
            color: AppColors.scaffold,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {
                    _selectedSectionId = null;
                  }),
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                  decoration: InputDecoration(
                    hintText: isRestaurant
                        ? 'ابحث داخل قائمة الطعام…'
                        : 'ابحث داخل المتجر…',
                    hintStyle: const TextStyle(
                      fontFamily: 'Cairo',
                      color: Color(0xFF9CA3AF),
                      fontSize: 13,
                    ),
                    prefixIcon: const Icon(
                      CupertinoIcons.search,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.primary),
                    ),
                  ),
                ),
                if (showSectionChips) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _SectionChip(
                          label: 'الكل',
                          selected: _selectedSectionId == null ||
                              _selectedSectionId == 'all',
                          onTap: () =>
                              setState(() => _selectedSectionId = 'all'),
                        ),
                        ...groups.map(
                          (group) => _SectionChip(
                            label: group.label,
                            selected: _selectedSectionId == group.id,
                            onTap: () =>
                                setState(() => _selectedSectionId = group.id),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (visibleGroups.every((group) => group.items.isEmpty))
                  Padding(
                    padding: const EdgeInsets.all(40),
                    child: Text(
                      isRestaurant
                          ? 'لا توجد وجبات متاحة حالياً'
                          : 'لا توجد منتجات متاحة حالياً',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        color: Color(0xFF666666),
                      ),
                    ),
                  )
                else
                  ...visibleGroups.expand((group) {
                    if (group.items.isEmpty) return <Widget>[];
                    return [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 14, 2, 10),
                        child: Text(
                          group.label,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      ...group.items.map((item) {
                        return ShopProductCard(
                          item: item,
                          profile: widget.profile,
                          onWhatsApp: () {
                            if (!GuestGate.requireAccount(
                              context,
                              message: 'سجّل دخولك للتواصل مع المتجر.',
                            )) {
                              return;
                            }
                            if (customerPhone.isEmpty) return;
                            ChatNavigation.openStoreChat(
                              context,
                              merchantPhone: customerPhone,
                              storeName: storeName,
                              merchantProfile: widget.profile,
                            );
                          },
                          onAdd: (_) => _handleAddProduct(checkout, item),
                        );
                      }),
                    ];
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SectionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Material(
        color: selected ? AppColors.primary : Colors.white,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            height: 34,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? AppColors.primary : const Color(0xFFE5E7EB),
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: selected ? Colors.white : const Color(0xFF666666),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Store Header ───────────────────────────────────────────

class ShopStoreHeader extends StatelessWidget {
  final Map<String, dynamic> profile;
  final String merchantPhone;
  final String chatLabel;
  final String callLabel;
  final VoidCallback onMessage;
  final VoidCallback onCall;

  const ShopStoreHeader({
    super.key,
    required this.profile,
    required this.merchantPhone,
    required this.chatLabel,
    required this.callLabel,
    required this.onMessage,
    required this.onCall,
  });

  String get _storeName {
    final name = MerchantProfileFields.name(profile).trim();
    if (name.isNotEmpty) return name;
    return profile['store_name']?.toString().trim() ?? '';
  }

  String get _description =>
      (profile['description'] ?? profile['description_ar'])
          ?.toString()
          .trim() ??
      '';

  String get _locationLabel {
    final locality = (profile['locality'] ?? '').toString().trim();
    final district = (profile['district'] ?? '').toString().trim();
    final governorate = (profile['governorate'] ?? '').toString().trim();
    final parts = <String>[
      if (locality.isNotEmpty) locality,
      if (district.isNotEmpty && district != locality) district,
      if (governorate.isNotEmpty &&
          governorate != district &&
          governorate != locality)
        governorate,
    ];
    if (parts.isNotEmpty) return parts.take(2).join(' · ');
    final address = MerchantProfileFields.addressFromMap(profile).trim();
    if (address.isEmpty) return '';
    return address.length > 36 ? '${address.substring(0, 36)}…' : address;
  }

  String? get _coverImage {
    return ImageStorageService.merchantUploadedImageRef(
          profile['cover_image_url'] ??
              profile['coverImageBase64'] ??
              profile['logo_image_url'] ??
              profile['logoImageBase64'] ??
              profile['profile_image_base64'] ??
              profile['profileImageBase64'],
        ) ??
        profile['image']?.toString();
  }

  String? get _logoImage {
    return ImageStorageService.merchantUploadedImageRef(
          profile['logo_image_url'] ??
              profile['logoImageBase64'] ??
              profile['profile_image_base64'] ??
              profile['profileImageBase64'] ??
              profile['cover_image_url'] ??
              profile['coverImageBase64'],
        ) ??
        profile['image']?.toString();
  }

  bool get _isOpenNow {
    final flaggedOpen =
        MerchantProfileFields.boolValue(profile['isOpen'] ?? profile['is_open'],
            fallback: true);
    return flaggedOpen &&
        MerchantProfileFields.isWithinWorkingHours(profile);
  }

  double? get _rating {
    final raw = profile['rating'] ?? profile['avg_rating'] ?? profile['avgRating'];
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw?.toString() ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final contactPhone = merchantPhone.trim();
    final hours = MerchantProfileFields.workingHoursLabel(profile);
    final location = _locationLabel;
    final rating = _rating;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 118,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: AppColors.primary.withValues(alpha: 0.85),
                child: AppImage(
                  imageData: _coverImage,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: 118,
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x1A081C20),
                      Color(0x38081C20),
                      Color(0xB3081C20),
                      Color(0xE6081C20),
                    ],
                    stops: [0, 0.28, 0.68, 1],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _storeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        color: Colors.white,
                        height: 1.2,
                        shadows: [
                          Shadow(
                            color: Color(0x66000000),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                    if (_description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        _description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w600,
                          fontSize: 11.5,
                          color: Color(0xEBffffff),
                          height: 1.35,
                        ),
                      ),
                    ],
                    if (location.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                location,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (hours.isNotEmpty && hours != 'غير محدد')
                          ShopStoreInfoChip(
                            icon: CupertinoIcons.time,
                            label: hours,
                            tone: ShopStoreChipTone.teal,
                          ),
                        ShopStoreInfoChip(
                          icon: Icons.circle,
                          label: _isOpenNow ? 'مفتوح الآن' : 'مغلق الآن',
                          tone: _isOpenNow
                              ? ShopStoreChipTone.success
                              : ShopStoreChipTone.muted,
                          iconSize: 8,
                        ),
                        if (rating != null && rating > 0)
                          ShopStoreInfoChip(
                            icon: Icons.star_rounded,
                            label: rating.toStringAsFixed(1),
                            tone: ShopStoreChipTone.teal,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  ClipOval(
                    child: Container(
                      width: 56,
                      height: 56,
                      color: const Color(0xFFEEF1F3),
                      foregroundDecoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFEEF1F3),
                          width: 2,
                        ),
                      ),
                      child: AppImage(
                        imageData: _logoImage,
                        fit: BoxFit.cover,
                        width: 56,
                        height: 56,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (contactPhone.isEmpty)
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'لا يتوفر تواصل مع هذا المتجر حالياً.',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: onMessage,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accent,
                            foregroundColor: const Color(0xFF1A1A1A),
                            elevation: 0,
                            shadowColor: AppColors.accent.withValues(alpha: 0.35),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.chat_bubble_rounded, size: 18),
                          label: Text(
                            chatLabel,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton.icon(
                          onPressed: onCall,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.success,
                            side: const BorderSide(
                              color: AppColors.success,
                              width: 1.5,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.phone_rounded, size: 18),
                          label: Text(
                            callLabel,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Product Card ───────────────────────────────────────────

class ShopProductCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final Map<String, dynamic> profile;
  final VoidCallback onWhatsApp;
  final void Function(BuildContext buttonContext) onAdd;

  const ShopProductCard({
    super.key,
    required this.item,
    required this.profile,
    required this.onWhatsApp,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final productId = item['id']?.toString() ?? '';
    final isFavorite = context.select<CustomerService, bool>(
      (customer) => customer.isFavoriteId(productId),
    );
    final price = parseProductPrice(item);
    final productImage = ImageStorageService.resolveDisplayImage(
      imageBase64: item['image_base64']?.toString(),
      image: item['image']?.toString(),
      imageUrl: item['image_url']?.toString(),
    );
    final image = AppImage(imageData: productImage, fit: BoxFit.cover);
    final product =
        context.read<CustomerService>().listItemFromStoreProduct(item, profile);
    void openDetails() {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ProductDetailsScreen(
            item: product,
            onPrimaryAction: onAdd,
            primaryActionLabel: product.actionLabelAr,
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black.withValues(alpha: 0.04)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              onTap: openDetails,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ColoredBox(
                  color: const Color(0xFFEEF1F3),
                  child: SizedBox(
                    width: 78,
                    child: image,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: openDetails,
                          child: Text(
                            item['name_ar']?.toString() ?? '',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: AppColors.textPrimary,
                              height: 1.35,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => context.customerProvider
                            .toggleFavoriteStoreProduct(item, profile),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        icon: Icon(
                          isFavorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 18,
                          color: isFavorite
                              ? const Color(0xFFE53935)
                              : const Color(0xFFC4C4C8),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    item['description_ar']?.toString() ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF666666),
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          price > 0
                              ? '${price.toPrice()} د.ع'
                              : 'السعر غير متوفر',
                          style: TextStyle(
                            color: price > 0
                                ? const Color(0xFFB26A00)
                                : const Color(0xFF999999),
                            fontWeight: FontWeight.w800,
                            fontFamily: 'Cairo',
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Builder(
                        builder: (buttonContext) => Material(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(10),
                          elevation: 0,
                          shadowColor:
                              AppColors.primary.withValues(alpha: 0.22),
                          child: InkWell(
                            onTap: () => onAdd(buttonContext),
                            borderRadius: BorderRadius.circular(10),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.add_rounded,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'أضف للسلة',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      fontFamily: 'Cairo',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Info Chip (used inside StoreHeader) ────────────────────

enum ShopStoreChipTone { teal, success, muted }

class ShopStoreInfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final ShopStoreChipTone tone;
  final double iconSize;

  const ShopStoreInfoChip({
    super.key,
    required this.icon,
    required this.label,
    this.tone = ShopStoreChipTone.muted,
    this.iconSize = 13,
  });

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    switch (tone) {
      case ShopStoreChipTone.teal:
        bg = AppColors.primary.withValues(alpha: 0.08);
        fg = AppColors.primary;
      case ShopStoreChipTone.success:
        bg = AppColors.success.withValues(alpha: 0.12);
        fg = AppColors.success;
      case ShopStoreChipTone.muted:
        bg = const Color(0xFFF7F7F9);
        fg = const Color(0xFF555555);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Cart Nav Button ────────────────────────────────────────

class ShopStoreCartNavButton extends StatelessWidget {
  final int count;
  final int pulseTick;
  final VoidCallback onTap;
  final bool onPrimary;

  const ShopStoreCartNavButton({
    super.key,
    required this.count,
    required this.pulseTick,
    required this.onTap,
    this.onPrimary = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(pulseTick),
          duration: const Duration(milliseconds: 300),
          tween: Tween(begin: pulseTick > 0 ? 1.2 : 1.0, end: 1.0),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) {
            return Transform.scale(
              scale: scale,
              child: child,
            );
          },
          child: SizedBox(
            width: 42,
            height: 42,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Icon(
                    CupertinoIcons.cart_fill,
                    size: 24,
                    color: onPrimary ? Colors.white : AppColors.accent,
                  ),
                ),
                if (count > 0)
                  Positioned(
                    top: 2,
                    left: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.accent.withValues(alpha: 0.45),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: Color(0xFF1A1A1A),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'Cairo',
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
