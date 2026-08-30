import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/app_models.dart';
import '../../../models/merchant_product_section.dart';
import '../providers/customer_checkout_context.dart';
import '../services/customer_checkout_service.dart';
import '../providers/customer_provider_context.dart';
import '../services/customer_service.dart';
import '../../../utils/extensions.dart';
import '../../../utils/guest_gate.dart';
import '../../chat/utils/chat_navigation.dart';
import '../../../utils/helpers.dart';
import '../../../utils/merchant_profile_fields.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/merchant_store_location_block.dart';
import '../../../widgets/product_image_preview.dart';
import '../../../utils/merchant_product_sections.dart';
import '../../../utils/pizza_size.dart';
import 'cart_screen.dart';
import 'product_details_screen.dart';
import 'shopping_shared_widgets.dart';

const _brandRed = AppColors.accent;
const _brandRedDark = AppColors.accentDark;

class RestaurantMenuScreen extends StatefulWidget {
  final Map<String, dynamic> storeProfile;
  final List<Map<String, dynamic>> storeProducts;

  const RestaurantMenuScreen({
    super.key,
    required this.storeProfile,
    required this.storeProducts,
  });

  @override
  State<RestaurantMenuScreen> createState() => _RestaurantMenuScreenState();
}

class _RestaurantMenuScreenState extends State<RestaurantMenuScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final GlobalKey _cartIconKey = GlobalKey();
  final GlobalKey _stackKey = GlobalKey();

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  ListItem get _restaurant => _listItemFromProfile(widget.storeProfile);

  String? get _restaurantImageData {
    final profile = widget.storeProfile;
    return profile['cover_image_url']?.toString() ??
        profile['coverImageBase64']?.toString() ??
        'assets/images/cat_restaurant.png';
  }

  String? get _storeCustomerPhone {
    final phone =
        MerchantProfileFields.merchantInternalContactPhone(widget.storeProfile)
            .trim();
    if (phone.isEmpty) return null;
    return phone;
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  ListItem _listItemFromProfile(Map<String, dynamic> profile) {
    return storeListItemFromProfile(
      Map<String, dynamic>.from(profile),
      isRestaurant: true,
    ).copyWith(
      merchantLatitude: _toDouble(
        profile['latitude'] ?? profile['lat'] ?? profile['merchant_latitude'],
      ),
      merchantLongitude: _toDouble(
        profile['longitude'] ?? profile['lng'] ?? profile['merchant_longitude'],
      ),
      merchantIsFrozen: profile['is_frozen'] is bool
          ? profile['is_frozen'] as bool
          : (profile['is_frozen']?.toString().toLowerCase() == 'true'),
    );
  }

  String? get _storePhoneDigits {
    final phone =
        _restaurant.merchantPhone?.replaceAll(RegExp(r'\D'), '') ?? '';
    return phone.isEmpty ? null : phone;
  }

  List<ListItem> _allMenuItems(CustomerService customer) {
    return widget.storeProducts
        .where((row) => row['is_available'] != false)
        .map((row) =>
            customer.listItemFromStoreProduct(row, widget.storeProfile))
        .toList();
  }

  List<MerchantProductSection> get _storeSections =>
      MerchantProductSections.parseFromProfile(widget.storeProfile);

  List<Map<String, dynamic>> get _rawProducts =>
      widget.storeProducts.cast<Map<String, dynamic>>();

  List<ListItem> _filterMenuItems(List<ListItem> items, String query) {
    if (query.isEmpty) return items;
    return items.where((item) {
      final searchable = [
        item.nameAr,
        item.nameEn,
        item.descriptionAr,
        item.descriptionEn,
        item.subCategory ?? '',
        item.categoryLabelAr,
      ].join(' ').toLowerCase();
      return searchable.contains(query);
    }).toList();
  }

  /// تجميع الوجبات حسب أقسام المطعم (بيتزا، شاورما، …).
  List<({String label, List<ListItem> items})> _menuGroups(
    List<ListItem> allItems,
    String query,
  ) {
    final filtered = _filterMenuItems(allItems, query);
    final sections = _storeSections;
    if (sections.isEmpty || query.isNotEmpty) {
      return [
        (label: 'قائمة الطعام', items: filtered),
      ];
    }

    final groups = <({String label, List<ListItem> items})>[];
    for (final section in sections) {
      final allowedIds = MerchantProductSections.filterProducts(
        products: _rawProducts,
        sections: sections,
        selectedKey: section.id,
      ).map((row) => row['id']?.toString()).toSet();
      final items =
          filtered.where((item) => allowedIds.contains(item.id)).toList();
      if (items.isEmpty) continue;
      groups.add((label: section.nameAr, items: items));
    }

    final otherIds = MerchantProductSections.filterProducts(
      products: _rawProducts,
      sections: sections,
      selectedKey: MerchantProductSections.otherKey,
    ).map((row) => row['id']?.toString()).toSet();
    final otherItems =
        filtered.where((item) => otherIds.contains(item.id)).toList();
    if (otherItems.isNotEmpty) {
      groups.add((label: 'أخرى', items: otherItems));
    }

    if (groups.isEmpty) {
      return [(label: 'قائمة الطعام', items: filtered)];
    }
    return groups;
  }

  bool _cartBelongsToRestaurant(CustomerCheckoutService provider) {
    if (provider.cart.isEmpty) return false;
    final storePhone = _storePhoneDigits;
    final storeName = _restaurant.nameAr.trim();
    return provider.cart.every((item) {
      final itemPhone = item.merchantPhone?.replaceAll(RegExp(r'\D'), '') ?? '';
      if (storePhone != null && storePhone.isNotEmpty && itemPhone.isNotEmpty) {
        return itemPhone == storePhone;
      }
      final itemStore = item.merchantStoreName?.trim() ?? '';
      return itemStore.isNotEmpty && itemStore == storeName;
    });
  }

  int _countInCart(CustomerCheckoutService provider, String id) {
    final match = provider.cart.where((item) => item.id == id);
    if (match.isEmpty) return 0;
    return match.first.count;
  }

  Future<void> _showCartRestrictionDialog([String? message]) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'تنبيه',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w900,
            color: _brandRed,
          ),
        ),
        content: Text(
          message?.trim().isNotEmpty == true
              ? message!.trim()
              : 'لا يمكن الطلب من أكثر من مطعم في نفس الوقت.\n'
                  'يرجى إكمال الطلب الحالي أو إفراغ السلة أولاً.',
          style: TextStyle(fontFamily: 'Cairo', height: 1.5, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          FilledButton(
            style: AppButtonStyles.accentFilled(),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'إفراغ السلة',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
    if (result == true && mounted) {
      context.checkoutProvider.clearCart();
    }
  }

  Future<void> _handleAddItem(ListItem item, BuildContext buttonContext) async {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لإضافة المنتجات إلى السلة والتسوق.',
    )) {
      return;
    }
    final checkout = context.checkoutProvider;
    if (item.merchantIsFrozen == true) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'هذا الحساب مجمّد حالياً ولا يستقبل أي طلبات جديدة.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    final current = _countInCart(checkout, item.id);
    if (current > 0) {
      final ok = checkout.incrementCartItem(item.id);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              checkout.lastCartBlockReason ??
                  'لا يمكن إضافة المنتج إلى السلة حالياً.',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
      }
      return;
    }
    final added = checkout.addToCart(item);
    if (!added) {
      final reason = checkout.lastCartBlockReason?.trim() ?? '';
      if (reason.contains('دوام') || reason.contains('مغلق')) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              reason,
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
          ),
        );
        return;
      }
      await _showCartRestrictionDialog(reason.isEmpty ? null : reason);
      return;
    }
  }

  void _handleDecrement(ListItem item) {
    final checkout = context.checkoutProvider;
    if (_countInCart(checkout, item.id) <= 0) return;
    checkout.decrementCartItem(item.id);
  }

  String get _workingHoursLabel {
    return MerchantProfileFields.workingHoursLabel({
      'openTime': _restaurant.merchantOpenTime,
      'closeTime': _restaurant.merchantCloseTime,
    });
  }

  @override
  Widget build(BuildContext context) {
    final customer = context.watchCustomerProvider();
    final query = _searchController.text.trim().toLowerCase();
    final restaurant = _restaurant;
    final allItems = _allMenuItems(customer);
    final isRestaurantFavorite = customer.isFavoriteId(restaurant.id);
    final menuGroups = _menuGroups(allItems, query);

    // «الأكثر طلباً» — ترتيب حسب عدد الطلبات الحقيقي، وعند التساوي بالتقييم.
    final mostOrdered = [...allItems]..sort((a, b) {
        final byOrders = b.timesOrdered.compareTo(a.timesOrdered);
        if (byOrders != 0) return byOrders;
        return (b.rating ?? 0).compareTo(a.rating ?? 0);
      });
    final topOrdered = mostOrdered
        .where((item) => item.timesOrdered > 0)
        .take(8)
        .toList();

    final restaurantImage = _restaurantImageData;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        key: _stackKey,
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: _HeroSection(
                  restaurant: restaurant,
                  imageData: restaurantImage,
                ),
              ),
              SliverToBoxAdapter(
                child: Transform.translate(
                  offset: const Offset(0, -36),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _RestaurantInfoCard(
                      address: restaurant.address?.trim().isNotEmpty == true
                          ? restaurant.address!
                          : 'العنوان غير متوفر',
                      latitude: restaurant.merchantLatitude,
                      longitude: restaurant.merchantLongitude,
                      hours: _workingHoursLabel,
                      description: restaurant.descriptionAr.trim(),
                      chatLabel: 'مراسلة المطعم',
                      onMessage: () {
                        if (!GuestGate.requireAccount(
                          context,
                          message: 'سجّل دخولك للتواصل مع المطعم.',
                        )) {
                          return;
                        }
                        final phone =
                            MerchantProfileFields.merchantInternalContactPhone(
                          widget.storeProfile,
                        );
                        if (phone.isEmpty) return;
                        ChatNavigation.openStoreChat(
                          context,
                          merchantPhone: phone,
                          storeName: restaurant.nameAr,
                          merchantProfile: widget.storeProfile,
                        );
                      },
                      onCall: () {
                        if (!GuestGate.requireAccount(
                          context,
                          message: 'سجّل دخولك للاتصال بالمطعم.',
                        )) {
                          return;
                        }
                        final phone =
                            MerchantProfileFields.merchantInternalContactPhone(
                          widget.storeProfile,
                        );
                        if (phone.isEmpty) return;
                        AppHelpers.makePhoneCall(phone);
                      },
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: _SearchBar(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
              if (query.isEmpty && topOrdered.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Text(
                      '🔥 الأكثر طلباً',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        color: Color(0xFF1A1A1A),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 210,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      scrollDirection: Axis.horizontal,
                      itemCount: topOrdered.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 14),
                      itemBuilder: (context, index) {
                        final item = topOrdered[index];
                        return Builder(
                          builder: (cardContext) => _MostOrderedCard(
                            item: item,
                            onOpen: () => Navigator.of(context).push(
                              CupertinoPageRoute(
                                builder: (_) => ProductDetailsScreen(
                                  item: item,
                                  onPrimaryAction: (detailsContext) =>
                                      _handleAddItem(item, detailsContext),
                                  primaryActionLabel: item.actionLabelAr,
                                ),
                              ),
                            ),
                            onAdd: () => _handleAddItem(item, cardContext),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
              if (menuGroups.every((group) => group.items.isEmpty))
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptySearchState(hasSearch: query.isNotEmpty),
                )
              else
                ...menuGroups.expand((group) {
                  if (group.items.isEmpty) return <Widget>[];
                  return [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                        child: Text(
                          group.label,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                            color: Color(0xFF1A1A1A),
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      sliver: SliverList.separated(
                        itemCount: group.items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (context, index) {
                          final item = group.items[index];
                          return _MenuItemCard(
                            item: item,
                            onAdd: (ctx) => _handleAddItem(item, ctx),
                            onDecrement: () => _handleDecrement(item),
                            onFavorite: () => customer.toggleFavoriteItem(item),
                          );
                        },
                      ),
                    ),
                  ];
                }),
              const SliverToBoxAdapter(child: SizedBox(height: 120)),
            ],
          ),
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: Row(
              children: [
                const _ModernBackButton(),
                const Spacer(),
                _CircleNavButton(
                  icon: isRestaurantFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  iconColor: isRestaurantFavorite ? _brandRed : Colors.black87,
                  onTap: () => customer.toggleFavoriteItem(restaurant),
                ),
                const SizedBox(width: 8),
                _CartNavButton(
                  key: _cartIconKey,
                  count: context.select<CustomerCheckoutService, int>(
                    (checkout) => checkout.cartCount,
                  ),
                  pulseTick: 0,
                  onTap: () {
                    Navigator.of(context).push(
                      CupertinoPageRoute(builder: (_) => const CartScreen()),
                    );
                  },
                ),
              ],
            ),
          ),
          Selector<CustomerCheckoutService, _RestaurantStickyCartState>(
            selector: (_, checkout) => _RestaurantStickyCartState(
              isVisible: checkout.cart.isNotEmpty &&
                  _cartBelongsToRestaurant(checkout),
              total: checkout.cartTotal,
              itemCount: checkout.cartCount,
            ),
            builder: (context, stickyCart, _) {
              if (!stickyCart.isVisible) {
                return const SizedBox.shrink();
              }
              return Positioned(
                left: 20,
                right: 20,
                bottom: MediaQuery.of(context).padding.bottom + 12,
                child: _StickyCartBar(
                  total: stickyCart.total,
                  itemCount: stickyCart.itemCount,
                  onTap: () {
                    Navigator.of(context).push(
                      CupertinoPageRoute(builder: (_) => const CartScreen()),
                    );
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HeroSection extends StatelessWidget {
  final ListItem restaurant;
  final String? imageData;

  const _HeroSection({
    required this.restaurant,
    required this.imageData,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 320,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          AppImage(imageData: imageData),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.15),
                  Colors.black.withValues(alpha: 0.72),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 52,
            child: Column(
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: AppImage(imageData: imageData),
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    restaurant.nameAr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 26,
                      color: Colors.white,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    restaurant.descriptionAr.trim().isNotEmpty
                        ? restaurant.descriptionAr
                        : 'مشويات عراقية بطعم أصيل',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      color: Colors.white.withValues(alpha: 0.88),
                      height: 1.4,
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

class _RestaurantInfoCard extends StatelessWidget {
  final String address;
  final double? latitude;
  final double? longitude;
  final String hours;
  final String description;
  final String chatLabel;
  final VoidCallback onMessage;
  final VoidCallback onCall;

  const _RestaurantInfoCard({
    required this.address,
    this.latitude,
    this.longitude,
    required this.hours,
    required this.description,
    required this.chatLabel,
    required this.onMessage,
    required this.onCall,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (description.isNotEmpty) ...[
            Text(
              description,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                height: 1.45,
                color: Color(0xFF444444),
              ),
            ),
            const SizedBox(height: 12),
          ],
          MerchantStoreLocationBlock(
            address: address,
            latitude: latitude,
            longitude: longitude,
            compact: true,
          ),
          const SizedBox(height: 12),
          _InfoRow(
            icon: Icons.access_time_rounded,
            label: hours,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: onMessage,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _brandRed,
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
                    label: const Text(
                      'اتصال',
                      style: TextStyle(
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

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: _brandRed),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              height: 1.45,
              color: Color(0xFF444444),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                    color: color,
                    fontSize: 13,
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

class _SearchBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _SearchBar({
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F8),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEDEDED)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          const Icon(Icons.search_rounded, color: Color(0xFF9E9E9E), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'ابحث داخل المنيو...',
                hintStyle: TextStyle(
                  fontFamily: 'Cairo',
                  color: Color(0xFFAAAAAA),
                  fontSize: 14,
                ),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MostOrderedCard extends StatelessWidget {
  final ListItem item;
  final VoidCallback onOpen;
  final VoidCallback onAdd;

  const _MostOrderedCard({
    required this.item,
    required this.onOpen,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final image =
        item.imageBase64?.isNotEmpty == true ? item.imageBase64 : item.image;

    return Container(
      width: 160,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: onOpen,
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(22)),
              child: SizedBox(
                height: 118,
                width: double.infinity,
                child: AppImage(imageData: image),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onOpen,
                  child: Text(
                    item.nameAr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${item.price.toPrice()} د.ع',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                          color: _brandRed,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: item.isAvailable ? onAdd : null,
                      child: Icon(
                        CupertinoIcons.add_circled_solid,
                        size: 25,
                        color: item.isAvailable
                            ? _brandRed
                            : CupertinoColors.systemGrey3,
                      ),
                    ),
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

class _MenuItemCard extends StatelessWidget {
  final ListItem item;
  final void Function(BuildContext) onAdd;
  final VoidCallback onDecrement;
  final VoidCallback onFavorite;

  const _MenuItemCard({
    required this.item,
    required this.onAdd,
    required this.onDecrement,
    required this.onFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final isFavorite = context.select<CustomerService, bool>(
      (customer) => customer.isFavoriteId(item.id),
    );
    final quantity = context.select<CustomerCheckoutService, int>((checkout) {
      final match = checkout.cart.where((cartItem) => cartItem.id == item.id);
      if (match.isEmpty) return 0;
      return match.first.count;
    });
    final image =
        item.imageBase64?.isNotEmpty == true ? item.imageBase64 : item.image;
    void openDetails() {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ProductDetailsScreen(
            item: item,
            onPrimaryAction: onAdd,
            primaryActionLabel: item.actionLabelAr,
          ),
        ),
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius:
                    const BorderRadius.horizontal(right: Radius.circular(24)),
                child: SizedBox(
                  width: 118,
                  height: 132,
                  child: GestureDetector(
                    onTap: openDetails,
                    child: AppImage(imageData: image),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: openDetails,
                        child: Text(
                          item.nameAr,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: Color(0xFF1A1A1A),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.price > 0
                            ? '${item.price.toPrice()} د.ع'
                            : 'السعر غير متوفر',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                          color: item.price > 0
                              ? _brandRed
                              : const Color(0xFF999999),
                        ),
                      ),
                      if (PizzaSize.labelAr(item.subCategory) != null) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF0E6),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'الحجم: ${PizzaSize.labelAr(item.subCategory)}',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFC45F00),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        item.descriptionAr.trim().isNotEmpty
                            ? item.descriptionAr
                            : 'طبق شهي من ${item.merchantStoreName ?? 'المطعم'}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          height: 1.45,
                          color: Color(0xFF777777),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          SizedBox(
                            width: 116,
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: quantity == 0
                                  ? Builder(
                                      builder: (buttonContext) => _AddButton(
                                        onTap: item.isAvailable
                                            ? () => onAdd(buttonContext)
                                            : null,
                                      ),
                                    )
                                  : _QuantityControls(
                                      quantity: quantity,
                                      onAdd: () => onAdd(context),
                                      onRemove: onDecrement,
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
          top: 10,
          left: 10,
          child: ProductFavoriteCornerButton(
            isFavorite: isFavorite,
            onTap: onFavorite,
            activeColor: _brandRed,
          ),
        ),
      ],
    );
  }
}

class _RestaurantStickyCartState {
  final bool isVisible;
  final int total;
  final int itemCount;

  const _RestaurantStickyCartState({
    required this.isVisible,
    required this.total,
    required this.itemCount,
  });

  @override
  bool operator ==(Object other) {
    return other is _RestaurantStickyCartState &&
        other.isVisible == isVisible &&
        other.total == total &&
        other.itemCount == itemCount;
  }

  @override
  int get hashCode => Object.hash(isVisible, total, itemCount);
}

class _AddButton extends StatelessWidget {
  final VoidCallback? onTap;

  const _AddButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _brandRed,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            'إضافة',
            style: TextStyle(
              fontFamily: 'Cairo',
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuantityControls extends StatelessWidget {
  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  const _QuantityControls({
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _QtyButton(icon: Icons.remove_rounded, onTap: onRemove),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            '$quantity',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 15,
            ),
          ),
        ),
        _QtyButton(icon: Icons.add_rounded, onTap: onAdd),
      ],
    );
  }
}

class _QtyButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _QtyButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _brandRed,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(icon, color: Colors.white, size: 18),
        ),
      ),
    );
  }
}

class _StickyCartBar extends StatelessWidget {
  final int total;
  final int itemCount;
  final VoidCallback onTap;

  const _StickyCartBar({
    required this.total,
    required this.itemCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 0,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_brandRed, _brandRedDark],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: _brandRed.withValues(alpha: 0.35),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${total.toPrice()} د.ع',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                    Text(
                      '$itemCount ${itemCount == 1 ? 'صنف' : 'أصناف'}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'عرض السلة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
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

class _CircleNavButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color? iconColor;

  const _CircleNavButton({
    required this.icon,
    required this.onTap,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.94),
      shape: const CircleBorder(),
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.15),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(icon, size: 20, color: iconColor ?? Colors.black87),
        ),
      ),
    );
  }
}

class _CartNavButton extends StatelessWidget {
  final int count;
  final int pulseTick;
  final VoidCallback onTap;

  const _CartNavButton({
    super.key,
    required this.count,
    required this.pulseTick,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scale = count > 0 && pulseTick.isOdd ? 1.14 : 1.0;
    return Material(
      color: Colors.white.withValues(alpha: 0.94),
      shape: const CircleBorder(),
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.15),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                const Center(
                  child: Icon(
                    Icons.shopping_cart_rounded,
                    size: 22,
                    color: _brandRed,
                  ),
                ),
                if (count > 0)
                  Positioned(
                    top: 2,
                    left: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _brandRed,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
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

class _EmptySearchState extends StatelessWidget {
  final bool hasSearch;

  const _EmptySearchState({required this.hasSearch});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF0F0),
              borderRadius: BorderRadius.circular(32),
            ),
            child: const Icon(
              Icons.search_off_rounded,
              size: 56,
              color: _brandRed,
            ),
          ),
          const SizedBox(height: 22),
          Text(
            hasSearch ? 'لم يتم العثور على نتائج' : 'لا توجد وجبات مضافة بعد',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            hasSearch
                ? 'جرّب كلمة بحث مختلفة أو اختر فئة أخرى'
                : 'سيظهر المنيو هنا عندما يضيف التاجر وجباته',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              color: Color(0xFF777777),
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// زر رجوع عصري وجميل مع تأثيرات بصرية
class _ModernBackButton extends StatelessWidget {
  final bool hide;

  const _ModernBackButton({this.hide = false});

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
            color: Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _brandRed.withValues(alpha: 0.15),
            ),
            boxShadow: [
              BoxShadow(
                color: _brandRed.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Center(
            child: Icon(
              Icons.arrow_forward_ios_rounded,
              size: 20,
              color: _brandRed,
            ),
          ),
        ),
      ),
    );
  }
}
