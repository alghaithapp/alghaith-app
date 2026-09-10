import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../models/app_models.dart';
import '../providers/customer_checkout_context.dart';
import '../providers/customer_provider_context.dart';
import '../../../utils/extensions.dart';
import '../../../utils/guest_gate.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/service_navigation_buttons.dart';
import 'product_details_screen.dart';

class CatalogSearchScreen extends StatefulWidget {
  const CatalogSearchScreen({super.key});

  @override
  State<CatalogSearchScreen> createState() => _CatalogSearchScreenState();
}

class _CatalogSearchScreenState extends State<CatalogSearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      context.customerProvider.refreshCustomerCatalog();
    });
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customer = context.watchCustomerProvider();
    final checkout = context.watchCheckoutProvider();
    final results = customer.searchCatalogItems(_query);

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: ServiceNavigationBar(title: 'بحث المنتجات'),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: CupertinoSearchTextField(
                controller: _queryController,
                placeholder: 'ابحث عن منتج أو متجر...',
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: results.isEmpty
                  ? Center(
                      child: Text(
                        _query.trim().isEmpty
                            ? 'اكتب اسم المنتج أو المتجر'
                            : 'لا توجد نتائج',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          color: Colors.grey,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        return _CatalogResultCard(
                          item: results[index],
                          onAdd: () {
                            if (!GuestGate.requireAccount(
                              context,
                              message:
                                  'سجّل دخولك لإضافة المنتجات إلى السلة والتسوق.',
                            )) {
                              return;
                            }
                            final item = results[index];
                            final added = checkout.addToCart(item);
                            if (!added && context.mounted) {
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
                          },
                          onToggleFavorite: () =>
                              customer.toggleFavoriteItem(results[index]),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogResultCard extends StatelessWidget {
  final ListItem item;
  final VoidCallback onAdd;
  final VoidCallback onToggleFavorite;

  const _CatalogResultCard({
    required this.item,
    required this.onAdd,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    void openDetails() {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ProductDetailsScreen(
            item: item,
            onPrimaryAction: (_) => onAdd(),
            primaryActionLabel: item.actionLabelAr,
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: openDetails,
            child: AppImage(
              imageData: item.imageBase64 ?? item.image,
              width: 56,
              height: 56,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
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
                    ),
                  ),
                ),
                if ((item.merchantStoreName ?? '').isNotEmpty)
                  Text(
                    item.merchantStoreName!,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: Colors.grey,
                    ),
                  ),
                Text(
                  '${item.price.toPrice()} د.ع',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFFF01008),
                  ),
                ),
              ],
            ),
          ),
          CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: onToggleFavorite,
            child: Icon(
              item.isFavorite
                  ? CupertinoIcons.heart_fill
                  : CupertinoIcons.heart,
              color: item.isFavorite ? Colors.red : Colors.grey,
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            color: const Color(0xFFF01008),
            minimumSize: const Size(82, 44),
            onPressed: onAdd,
            child: const Text(
              'إضافة',
              style: TextStyle(
                fontSize: 13,
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontFamily: 'Cairo',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
