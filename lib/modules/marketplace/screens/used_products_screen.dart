import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/extensions.dart';
import '../../../utils/guest_gate.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/catalog_contact_buttons.dart';
import '../providers/customer_provider_context.dart';
import '../services/customer_service.dart';
import 'customer_used_form_screen.dart';
import 'my_customer_used_screen.dart';
import 'product_details_screen.dart';
import 'shopping_shared_widgets.dart';

class UsedProductsScreen extends StatefulWidget {
  final String? initialSubCategoryId;
  final bool hideBack;

  const UsedProductsScreen({
    super.key,
    this.initialSubCategoryId,
    this.hideBack = false,
  });

  @override
  State<UsedProductsScreen> createState() => _UsedProductsScreenState();
}

class _UsedProductsScreenState extends State<UsedProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  late Future<List<ListItem>> _futureProducts;
  String? _selectedSubCategoryId;
  bool _searchOpen = false;
  String _query = '';

  List<MarketplaceSubCategory> get _subs {
    final def = MarketplaceCatalog.find('used');
    return def?.subCategories ?? const [];
  }

  @override
  void initState() {
    super.initState();
    _selectedSubCategoryId = widget.initialSubCategoryId;
    _futureProducts = _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<ListItem>> _loadProducts() async {
    final rows = await SupabaseService.loadCatalog(
      category: 'used',
      subCategoryId: _selectedSubCategoryId,
    );
    if (!mounted) return const [];
    final customer = context.read<CustomerService>();
    return rows.map(customer.catalogItemFromRow).toList();
  }

  void _reload() {
    setState(() {
      _futureProducts = _loadProducts();
    });
  }

  void _setSubCategory(String? id) {
    if (_selectedSubCategoryId == id) return;
    setState(() {
      _selectedSubCategoryId = id;
      _futureProducts = _loadProducts();
    });
  }

  List<ListItem> _filter(List<ListItem> items) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return items;
    return items
        .where(
          (item) =>
              item.nameAr.toLowerCase().contains(q) ||
              item.descriptionAr.toLowerCase().contains(q) ||
              (item.merchantStoreName ?? '').toLowerCase().contains(q),
        )
        .toList();
  }

  String _chipLabel(MarketplaceSubCategory sub) {
    switch (sub.id) {
      case 'used_home_goods':
        return 'منزلية';
      case 'used_electrical_appliances':
        return 'أجهزة';
      case 'used_construction':
        return 'إنشائية';
      case 'used_shoes_bags':
        return 'أحذية';
      case 'used_kids_clothing':
        return 'أطفال';
      case 'used_women_clothing':
        return 'نسائية';
      case 'used_men_clothing':
        return 'رجالية';
      case 'used_other':
        return 'متنوعات';
      default:
        return sub.titleAr.replaceAll(' مستعملة', '').replaceAll('مستعملة', '');
    }
  }

  String _typeLine(ListItem item) {
    final subTitle = _subs
        .where((s) => s.id == item.subCategory)
        .map((s) => s.titleAr)
        .firstOrNull;
    final short = (subTitle ?? item.categoryLabelAr)
        .replaceAll(' مستعملة', '')
        .replaceAll('مستعملة', '')
        .trim();
    return '${short.isEmpty ? 'منتج' : short} • المستعمل';
  }

  @override
  Widget build(BuildContext context) {
    final customer = context.watchCustomerProvider();

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          ColoredBox(
            color: AppColors.primary,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: SizedBox(
                  height: 52,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 52),
                        child: Text(
                          'المنتجات المستعملة',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          ShopBackButton(
                            hide: widget.hideBack,
                            onPrimary: true,
                          ),
                          const Spacer(),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                if (!GuestGate.requireAccount(
                                  context,
                                  message: 'سجّل دخولك لإدارة إعلاناتك.',
                                )) {
                                  return;
                                }
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const MyCustomerUsedScreen(),
                                  ),
                                );
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: const SizedBox(
                                width: 48,
                                height: 48,
                                child: Icon(
                                  Icons.inventory_2_outlined,
                                  color: AppColors.accent,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => setState(() {
                                _searchOpen = !_searchOpen;
                                if (!_searchOpen) {
                                  _searchController.clear();
                                  _query = '';
                                }
                              }),
                              borderRadius: BorderRadius.circular(16),
                              child: SizedBox(
                                width: 48,
                                height: 48,
                                child: Icon(
                                  _searchOpen
                                      ? CupertinoIcons.xmark
                                      : CupertinoIcons.search,
                                  color: AppColors.accent,
                                  size: 22,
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
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: () async {
                  if (!GuestGate.requireAccount(
                    context,
                    message: 'سجّل دخولك لنشر منتج مستعمل.',
                  )) {
                    return;
                  }
                  final saved = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => const CustomerUsedFormScreen(),
                    ),
                  );
                  if (saved == true && mounted) _reload();
                },
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text(
                  'انشر منتجك المستعمل',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ),
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (value) => setState(() => _query = value),
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'ابحث في المنتجات المستعملة',
                  hintStyle: const TextStyle(
                    fontFamily: 'Cairo',
                    color: Color(0xFF9CA3AF),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  prefixIcon: const Icon(
                    CupertinoIcons.search,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE8EEF0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.primary),
                  ),
                ),
              ),
            ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              children: [
                _chip(
                  label: 'الكل',
                  selected: _selectedSubCategoryId == null,
                  onTap: () => _setSubCategory(null),
                ),
                ..._subs.map(
                  (sub) => _chip(
                    label: _chipLabel(sub),
                    selected: _selectedSubCategoryId == sub.id,
                    onTap: () => _setSubCategory(sub.id),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<ListItem>>(
              future: _futureProducts,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CupertinoActivityIndicator());
                }
                if (snapshot.hasError) {
                  return _MessageState(
                    title: 'تعذّر تحميل المنتجات',
                    actionLabel: 'إعادة المحاولة',
                    onAction: _reload,
                  );
                }

                final items = _filter(snapshot.data ?? const []);
                if (items.isEmpty) {
                  return _MessageState(
                    title: _query.trim().isNotEmpty
                        ? 'لا توجد نتائج مطابقة'
                        : 'لا توجد منتجات مستعملة بعد',
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    final next = _loadProducts();
                    setState(() => _futureProducts = next);
                    await next;
                  },
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return _UsedProductCard(
                        item: item,
                        typeLine: _typeLine(item),
                        onOpen: () => Navigator.of(context).push(
                          CupertinoPageRoute(
                            builder: (_) => ProductDetailsScreen(
                              item: item,
                              onPrimaryAction: null,
                              primaryActionLabel: item.actionLabelAr,
                              footer: CatalogContactButtons(item: item),
                            ),
                          ),
                        ),
                        onToggleFavorite: () =>
                            customer.toggleFavoriteItem(item),
                      );
                    },
                  ),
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
            color: selected ? AppColors.accent : AppColors.primary,
            width: selected ? 1 : 1.2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: selected ? Colors.white : AppColors.primary,
          ),
        ),
      ),
    );
  }
}

class _UsedProductCard extends StatelessWidget {
  final ListItem item;
  final String typeLine;
  final VoidCallback onOpen;
  final VoidCallback onToggleFavorite;

  const _UsedProductCard({
    required this.item,
    required this.typeLine,
    required this.onOpen,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    final store = (item.merchantStoreName ?? '').trim();
    final address = (item.address ?? '').trim();
    final storeLine = [
      if (store.isNotEmpty) store,
      if (address.isNotEmpty) address,
    ].join(' — ');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onOpen,
            borderRadius: BorderRadius.circular(12),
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
                          GestureDetector(
                            onTap: onToggleFavorite,
                            child: Padding(
                              padding:
                                  const EdgeInsetsDirectional.only(start: 4),
                              child: Icon(
                                item.isFavorite
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                color: AppColors.accent,
                                size: 22,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        typeLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF7A8A8D),
                        ),
                      ),
                      if (storeLine.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          storeLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF5A6B6E),
                          ),
                        ),
                      ],
                      if (item.price > 0) ...[
                        const SizedBox(height: 10),
                        Text(
                          '${item.price.toLocaleString()} د.ع',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: ColoredBox(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          child: AppImage(
                            imageData: item.image,
                            width: 96,
                            height: 96,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      Positioned(
                        left: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'مستعمل',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          CatalogContactButtons(item: item),
        ],
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _MessageState({
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.inventory_2_outlined,
              size: 48,
              color: Colors.grey,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                color: Colors.grey,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: onAction,
                child: Text(
                  actionLabel!,
                  style: const TextStyle(fontFamily: 'Cairo'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
