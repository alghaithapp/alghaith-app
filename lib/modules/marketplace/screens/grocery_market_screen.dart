import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/theme/app_colors.dart';
import '../../../services/supabase_service.dart';
import 'shopping_shared_widgets.dart';
import 'shopping_store_menu_screen.dart';

/// «مواد غذائية»: منتجات ماركت الغيث مباشرة — بلا قائمة متاجر قبلها.
class GroceryMarketScreen extends StatefulWidget {
  final MarketplaceSubCategory subCategory;

  const GroceryMarketScreen({super.key, required this.subCategory});

  @override
  State<GroceryMarketScreen> createState() => _GroceryMarketScreenState();
}

class _GroceryMarketData {
  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> products;

  const _GroceryMarketData(this.profile, this.products);
}

class _GroceryMarketScreenState extends State<GroceryMarketScreen> {
  late Future<_GroceryMarketData?> _future = _load();

  Future<_GroceryMarketData?> _load() async {
    // الخادم يعيد في هذا القسم متجر ماركت الغيث وحده.
    final stores = await SupabaseService.loadShoppingStores(
      subCategoryId: widget.subCategory.id,
    );
    if (stores.isEmpty) return null;
    final store = stores.first;
    final raw = store['profile'];
    final profile = raw is Map
        ? Map<String, dynamic>.from(raw)
        : Map<String, dynamic>.from(store);
    final phone =
        profile['phone']?.toString() ?? profile['Phone']?.toString() ?? '';
    if (phone.trim().isEmpty) return null;
    final products = await SupabaseService.loadStoreProducts(
      merchantPhone: phone,
      productCategory: 'product',
      subCategoryId: widget.subCategory.id,
      marketplaceCategory: 'product',
    );
    return _GroceryMarketData(profile, products);
  }

  void _retry() {
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_GroceryMarketData?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _frame(const CupertinoActivityIndicator(radius: 16));
        }
        if (snapshot.hasError) {
          return _frame(_message('تعذر تحميل المنتجات.', retry: true));
        }
        final data = snapshot.data;
        if (data == null || data.products.isEmpty) {
          return _frame(_message('لا توجد منتجات حالياً.'));
        }
        return ShoppingStoreMenuScreen(
          profile: data.profile,
          products: data.products,
          subCategory: widget.subCategory,
          storeKind: MerchantStoreKind.shopping,
        );
      },
    );
  }

  Widget _frame(Widget child) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        title: Text(
          widget.subCategory.titleAr,
          style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
      ),
      body: Center(child: child),
    );
  }

  Widget _message(String text, {bool retry = false}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 16),
        ),
        if (retry) ...[
          const SizedBox(height: 12),
          TextButton(
            onPressed: _retry,
            child: const Text(
              'إعادة المحاولة',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ],
    );
  }
}
