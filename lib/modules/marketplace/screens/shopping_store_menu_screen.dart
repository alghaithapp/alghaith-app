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
import '../../../widgets/merchant_store_location_block.dart';
import '../../../widgets/product_image_preview.dart';
import '../../../widgets/service_navigation_buttons.dart';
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
  final GlobalKey _cartIconKey = GlobalKey();
  int _cartPulseTick = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  List<({String label, List<Map<String, dynamic>> items})> _productGroups(
    List<Map<String, dynamic>> allProducts,
  ) {
    final filtered = _filterProducts(allProducts);
    final sections = MerchantProductSections.parseFromProfile(widget.profile);
    final query = _searchController.text.trim();

    if (sections.isEmpty || query.isNotEmpty) {
      return [
        (
          label: widget.storeKind == MerchantStoreKind.restaurant
              ? 'قائمة الطعام'
              : 'المنتجات',
          items: filtered,
        ),
      ];
    }

    final groups = <({String label, List<Map<String, dynamic>> items})>[];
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
      groups.add((label: section.nameAr, items: items));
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
      groups.add((label: 'أخرى', items: otherItems));
    }

    if (groups.isEmpty) {
      return [
        (
          label: widget.storeKind == MerchantStoreKind.restaurant
              ? 'قائمة الطعام'
              : 'المنتجات',
          items: filtered,
        ),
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

    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        leadingWidth: 56,
        leading: const Center(child: ServiceBackButton()),
        title: Text(
          widget.profile['store_name']?.toString() ?? 'المحل',
          style:
              const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w900),
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: Selector<CustomerCheckoutService, int>(
              selector: (_, checkout) => checkout.cartCount,
              builder: (context, cartCount, _) => ShopStoreCartNavButton(
                key: _cartIconKey,
                count: cartCount,
                pulseTick: _cartPulseTick,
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
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ShopStoreHeader(
              profile: widget.profile,
              merchantPhone: customerPhone,
              chatLabel: isRestaurant ? 'مراسلة المطعم' : 'مراسلة المتجر',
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
                  storeName: MerchantProfileFields.name(widget.profile),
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
            const SizedBox(height: 12),
            CupertinoSearchTextField(
              controller: _searchController,
              placeholder:
                  isRestaurant ? 'ابحث داخل قائمة الطعام' : 'ابحث داخل المتجر',
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            if (groups.every((group) => group.items.isEmpty))
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(40.0),
                  child: Text(
                    isRestaurant
                        ? 'لا توجد وجبات متاحة حالياً'
                        : 'لا توجد منتجات متاحة حالياً',
                    style: const TextStyle(fontFamily: 'Cairo'),
                  ),
                ),
              )
            else
              ...groups.expand((group) {
                if (group.items.isEmpty) return <Widget>[];
                return [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
                    child: Text(
                      group.label,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                        color: Color(0xFF1A1A1A),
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
                          storeName: MerchantProfileFields.name(widget.profile),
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

  @override
  Widget build(BuildContext context) {
    final description = profile['description']?.toString().trim() ?? '';
    final contactPhone = merchantPhone.trim();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            profile['store_name']?.toString() ?? '',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 18,
            ),
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              description,
              style: const TextStyle(
                fontFamily: 'Cairo',
                color: Colors.grey,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 12),
          MerchantStoreLocationBlock.fromProfile(profile),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ShopStoreInfoChip(
                icon: CupertinoIcons.time,
                label: MerchantProfileFields.workingHoursLabel(profile),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (contactPhone.isEmpty)
            const Text(
              'لا يتوفر تواصل مع هذا المتجر حالياً.',
              style: TextStyle(
                fontFamily: 'Cairo',
                color: Colors.grey,
                fontSize: 12,
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: onMessage,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF5A01D),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.chat_bubble_rounded, size: 20),
                      label: Text(
                        chatLabel,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: onCall,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF2E7D32),
                        side: const BorderSide(
                          color: Color(0xFF2E7D32),
                          width: 1.4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.phone_rounded, size: 20),
                      label: Text(
                        callLabel,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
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
    final image = AppImage(imageData: productImage);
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

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0x0F000000)),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius:
                    const BorderRadius.horizontal(right: Radius.circular(22)),
                child: SizedBox(
                  width: 110,
                  height: 120,
                  child: GestureDetector(
                    onTap: openDetails,
                    child: image,
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: openDetails,
                        child: Text(
                          item['name_ar']?.toString() ?? '',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        price > 0
                            ? '${price.toPrice()} د.ع'
                            : 'السعر غير متوفر',
                        style: TextStyle(
                          color: price > 0
                              ? const Color(0xFFF5A01D)
                              : const Color(0xFF999999),
                          fontWeight: FontWeight.w900,
                          fontFamily: 'Cairo',
                          fontSize: 17,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item['description_ar']?.toString() ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          color: Colors.grey,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Builder(
                            builder: (buttonContext) => CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                              minimumSize: const Size(82, 44),
                              color: const Color(0xFFF5A01D),
                              borderRadius: BorderRadius.circular(12),
                              onPressed: () => onAdd(buttonContext),
                              child: const Text(
                                'أضف للسلة',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  fontFamily: 'Cairo',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 8,
          left: 8,
          child: ProductFavoriteCornerButton(
            isFavorite: isFavorite,
            onTap: () => context.customerProvider
                .toggleFavoriteStoreProduct(item, profile),
            activeColor: const Color(0xFFF5A01D),
          ),
        ),
      ],
    );
  }
}

// ── Info Chip (used inside StoreHeader) ────────────────────

class ShopStoreInfoChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const ShopStoreInfoChip({
    super.key,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F9),
        borderRadius: BorderRadius.circular(999),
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
              fontWeight: FontWeight.w700,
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

  const ShopStoreCartNavButton({
    super.key,
    required this.count,
    required this.pulseTick,
    required this.onTap,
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
            width: 40,
            height: 40,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                const Center(
                  child: Icon(
                    CupertinoIcons.cart_fill,
                    size: 24,
                    color: AppColors.accent,
                  ),
                ),
                if (count > 0)
                  Positioned(
                    top: -2,
                    left: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: Colors.white,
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
