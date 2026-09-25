import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../models/global_store.dart';
import '../../../services/supabase_service.dart';
import '../../../utils/extensions.dart';
import '../../../utils/guest_gate.dart';
import '../../../widgets/app_image.dart';
import '../providers/customer_provider_context.dart';
import '../services/customer_service.dart';
import '../widgets/global_store_contact_buttons.dart';
import 'global_store_phone_verification_screen.dart';
import 'global_store_product_form_screen.dart';
import 'product_details_screen.dart';
import 'shopping_shared_widgets.dart';

/// منتجات متجر واحد في «التسوق من الخارج».
/// الزائر يرى المنتجات المعتمدة فقط ويتواصل مع المتجر مباشرة.
/// صاحب المتجر يدير المنتجات من هنا، وكل تعديل يعيد المنتج للمراجعة.
class GlobalStoreProductsScreen extends StatefulWidget {
  final GlobalStore store;
  final bool isOwner;

  const GlobalStoreProductsScreen({
    super.key,
    required this.store,
    this.isOwner = false,
  });

  @override
  State<GlobalStoreProductsScreen> createState() =>
      _GlobalStoreProductsScreenState();
}

class _GlobalStoreProductsScreenState extends State<GlobalStoreProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  late Future<List<ListItem>> _futureProducts;
  bool _searchOpen = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _futureProducts = _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<ListItem>> _loadProducts() async {
    final rows = widget.isOwner
        ? await SupabaseService.loadMyGlobalStoreProducts()
        : await SupabaseService.loadGlobalStoreProducts(widget.store.id);
    if (!mounted) return const [];
    final customer = context.read<CustomerService>();
    return rows.map(customer.catalogItemFromRow).toList(growable: false);
  }

  void _reload() => setState(() => _futureProducts = _loadProducts());

  List<ListItem> _filtered(List<ListItem> items) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return items;
    return items
        .where(
          (item) =>
              item.nameAr.toLowerCase().contains(query) ||
              item.descriptionAr.toLowerCase().contains(query),
        )
        .toList(growable: false);
  }

  Future<void> _openVerification() async {
    final verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => GlobalStorePhoneVerificationScreen(store: widget.store),
      ),
    );
    if (verified == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _openProductForm([Map<String, dynamic>? existing]) async {
    if (!GuestGate.requireAccount(
      context,
      message: 'سجّل دخولك لإدارة منتجات متجرك.',
    )) {
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      CupertinoPageRoute(
        builder: (_) => GlobalStoreProductFormScreen(
          storeId: widget.store.id,
          storeName: widget.store.storeName,
          existing: existing,
        ),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  Future<void> _deleteProduct(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف المنتج؟', style: TextStyle(fontFamily: 'Cairo')),
        content: const Text(
          'سيُحذف المنتج من المتجر نهائياً.',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await SupabaseService.deleteGlobalStoreProduct(id);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('تم حذف المنتج.', style: TextStyle(fontFamily: 'Cairo')),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final customer = context.watchCustomerProvider();

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          _StoreHeader(
            store: widget.store,
            isOwner: widget.isOwner,
            searchOpen: _searchOpen,
            onBack: () => Navigator.of(context).maybePop(),
            onSearch: () => setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) {
                _searchController.clear();
                _query = '';
              }
            }),
            onAddProduct: _openProductForm,
          ),
          if (widget.isOwner &&
              widget.store.phoneVerificationStatus != 'verified')
            Container(
              margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFE082)),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'وثّق رقم المتجر أولاً حتى تتمكن من إضافة المنتجات.',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w700,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _openVerification,
                    child: const Text('توثيق',
                        style: TextStyle(fontFamily: 'Cairo')),
                  ),
                ],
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
                decoration: const InputDecoration(
                  hintText: 'ابحث في منتجات المتجر',
                  hintStyle: TextStyle(fontFamily: 'Cairo'),
                  prefixIcon: Icon(CupertinoIcons.search, size: 18),
                ),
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

                final products = _filtered(snapshot.data ?? const <ListItem>[]);
                if (products.isEmpty) {
                  return _MessageState(
                    title: _query.trim().isNotEmpty
                        ? 'لا توجد نتائج مطابقة.'
                        : widget.isOwner
                            ? 'لا توجد منتجات بعد. أضف أول منتج لمتجرك.'
                            : 'لا توجد منتجات معتمدة في هذا المتجر حالياً.',
                    actionLabel: widget.isOwner ? 'إضافة منتج' : null,
                    onAction: widget.isOwner ? _openProductForm : null,
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    final next = _loadProducts();
                    setState(() => _futureProducts = next);
                    await next;
                  },
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                    itemCount: products.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final item = products[index];
                      return _ProductCard(
                        item: item,
                        store: widget.store,
                        isOwner: widget.isOwner,
                        onOpen: () => Navigator.of(context).push(
                          CupertinoPageRoute(
                            builder: (_) => ProductDetailsScreen(
                              item: item,
                              onPrimaryAction: null,
                              primaryActionLabel: item.actionLabelAr,
                              footer: GlobalStoreContactButtons(
                                  store: widget.store),
                            ),
                          ),
                        ),
                        onFavorite: () => customer.toggleFavoriteItem(item),
                        onEdit: () => _openProductForm(item.toMap()),
                        onDelete: () => _deleteProduct(item.id),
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
}

class _StoreHeader extends StatelessWidget {
  final GlobalStore store;
  final bool isOwner;
  final bool searchOpen;
  final VoidCallback onBack;
  final VoidCallback onSearch;
  final VoidCallback onAddProduct;

  const _StoreHeader({
    required this.store,
    required this.isOwner,
    required this.searchOpen,
    required this.onBack,
    required this.onSearch,
    required this.onAddProduct,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.primary,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
          child: Row(
            children: [
              ShopBackButton(onPrimary: true, onPressed: onBack),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store.storeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      isOwner ? 'إدارة منتجات المتجر' : 'التسوق من الخارج',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              if (isOwner)
                IconButton(
                  onPressed: onAddProduct,
                  tooltip: 'إضافة منتج',
                  icon: const Icon(Icons.add_rounded, color: Colors.white),
                ),
              IconButton(
                onPressed: onSearch,
                tooltip: 'بحث',
                icon: Icon(
                  searchOpen ? CupertinoIcons.xmark : CupertinoIcons.search,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final ListItem item;
  final GlobalStore store;
  final bool isOwner;
  final VoidCallback onOpen;
  final VoidCallback onFavorite;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ProductCard({
    required this.item,
    required this.store,
    required this.isOwner,
    required this.onOpen,
    required this.onFavorite,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
                      Text(
                        item.nameAr,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${item.price.toLocaleString()} د.ع',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primary,
                        ),
                      ),
                      if (isOwner) ...[
                        const SizedBox(height: 8),
                        _ApprovalBadge(item: item),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 96,
                        height: 96,
                        child:
                            AppImage(imageData: item.image, fit: BoxFit.cover),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      child: GestureDetector(
                        onTap: onFavorite,
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            item.isFavorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: AppColors.accent,
                            size: 19,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (isOwner) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('تعديل',
                        style: TextStyle(fontFamily: 'Cairo')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: const Text('حذف',
                        style: TextStyle(fontFamily: 'Cairo')),
                    style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red.shade700),
                  ),
                ),
              ],
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: GlobalStoreContactButtons(store: store),
            ),
          if (isOwner && item.isContentRejected) ...[
            const SizedBox(height: 8),
            Text(
              'سبب الرفض: ${item.contentRejectionMessage}',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                height: 1.4,
                color: Colors.red.shade700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ApprovalBadge extends StatelessWidget {
  final ListItem item;
  const _ApprovalBadge({required this.item});

  @override
  Widget build(BuildContext context) {
    late final Color color;
    late final String label;
    if (!item.isAvailable) {
      color = Colors.grey;
      label = 'مخفي';
    } else if (item.isContentRejected) {
      color = Colors.red.shade700;
      label = 'مرفوض';
    } else if (item.isContentPendingApproval) {
      color = const Color(0xFFB57A00);
      label = 'بانتظار موافقة الإدارة';
    } else {
      color = const Color(0xFF2E7D32);
      label = 'معتمد';
    }

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _MessageState extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _MessageState({required this.title, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.storefront_outlined, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'Cairo', color: Colors.grey),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 12),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
