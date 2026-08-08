import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../providers/app_provider.dart';
import '../../../utils/extensions.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/app_state_views.dart';
import '../providers/customer_provider_context.dart';
import 'product_details_screen.dart';

enum _FavoritesFilter { all, products, stores }

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  _FavoritesFilter _filter = _FavoritesFilter.all;

  bool _isStoreFavorite(ListItem item) {
    return item.price <= 0 &&
        (item.category == 'restaurant' ||
            item.id.startsWith('restaurant_') ||
            item.id.startsWith('store_'));
  }

  bool _isRestaurantFavorite(ListItem item) {
    return item.category == 'restaurant' || item.id.startsWith('restaurant_');
  }

  List<ListItem> _filtered(List<ListItem> items) {
    switch (_filter) {
      case _FavoritesFilter.products:
        return items.where((item) => !_isStoreFavorite(item)).toList();
      case _FavoritesFilter.stores:
        return items.where(_isStoreFavorite).toList();
      case _FavoritesFilter.all:
        return items;
    }
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final customer = context.watchCustomerProvider();
    final favoriteItems =
        appProvider.items.where((item) => item.isFavorite).toList();
    final visible = _filtered(favoriteItems);

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          ColoredBox(
            color: AppColors.primary,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 52,
                child: Center(
                  child: Text(
                    'المفضلة',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (favoriteItems.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                children: [
                  _chip(
                    label: 'الكل',
                    selected: _filter == _FavoritesFilter.all,
                    onTap: () =>
                        setState(() => _filter = _FavoritesFilter.all),
                  ),
                  _chip(
                    label: 'منتجات',
                    selected: _filter == _FavoritesFilter.products,
                    onTap: () =>
                        setState(() => _filter = _FavoritesFilter.products),
                  ),
                  _chip(
                    label: 'مطاعم ومتاجر',
                    selected: _filter == _FavoritesFilter.stores,
                    onTap: () =>
                        setState(() => _filter = _FavoritesFilter.stores),
                  ),
                ],
              ),
            ),
          Expanded(
            child: favoriteItems.isEmpty
                ? const EmptyStateView(
                    icon: CupertinoIcons.heart_slash,
                    title: 'قائمة المفضلة فارغة',
                    message:
                        'أضف المطاعم أو المتاجر أو المنتجات التي تعجبك لتجدها هنا.',
                  )
                : visible.isEmpty
                    ? Center(
                        child: Text(
                          'لا توجد عناصر في هذا التصنيف',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final item = visible[index];
                          final isStore = _isStoreFavorite(item);
                          final typeLabel = isStore
                              ? (_isRestaurantFavorite(item) ? 'مطعم' : 'متجر')
                              : 'منتج';
                          final priceLabel = !isStore && item.price > 0
                              ? '${item.price.toLocaleString()} د.ع'
                              : null;

                          return _FavoriteCard(
                            item: item,
                            typeLabel: typeLabel,
                            priceLabel: priceLabel,
                            onOpen: isStore
                                ? null
                                : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            ProductDetailsScreen(item: item),
                                      ),
                                    );
                                  },
                            onUnfavorite: () =>
                                customer.toggleFavorite(item.id),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.accent : const Color(0xFFD7DEE0),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: selected ? Colors.white : const Color(0xFF1A1A1A),
          ),
        ),
      ),
    );
  }
}

class _FavoriteCard extends StatelessWidget {
  final ListItem item;
  final String typeLabel;
  final String? priceLabel;
  final VoidCallback? onOpen;
  final VoidCallback onUnfavorite;

  const _FavoriteCard({
    required this.item,
    required this.typeLabel,
    required this.priceLabel,
    required this.onOpen,
    required this.onUnfavorite,
  });

  @override
  Widget build(BuildContext context) {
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
          onTap: onOpen,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.nameAr,
                              maxLines: 2,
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
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: onUnfavorite,
                              child: const Padding(
                                padding: EdgeInsetsDirectional.only(start: 4),
                                child: Icon(
                                  Icons.favorite_rounded,
                                  color: Color(0xFFE53935),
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
                      if (priceLabel != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          priceLabel!,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 92,
                    height: 92,
                    child: AppImage(
                      imageData: item.imageBase64 ?? item.image,
                      width: 92,
                      height: 92,
                      fit: BoxFit.cover,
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
