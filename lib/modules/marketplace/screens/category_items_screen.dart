import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../marketplace_router.dart';
import '../../../models/app_models.dart';
import '../../merchant/providers/merchant_provider_context.dart';

class CategoryItemsScreen extends StatelessWidget {
  final ServiceCategory category;
  final bool hideBack;

  const CategoryItemsScreen({
    super.key,
    required this.category,
    this.hideBack = false,
  });

  @override
  Widget build(BuildContext context) {
    final def = MarketplaceCatalog.find(category.id);

    if (def == null) {
      return const _UnsupportedCategoryScreen();
    }

    if (def.id == 'real_estate' && context.watchMerchantProvider().isMerchant) {
      return MarketplaceRouter.realEstateMerchantScreen();
    }

    return MarketplaceRouter.screenForCategory(def, hideBack: hideBack);
  }
}

class _UnsupportedCategoryScreen extends StatelessWidget {
  const _UnsupportedCategoryScreen();

  @override
  Widget build(BuildContext context) {
    return const CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: Text(
          'غير متاح',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
        ),
      ),
      child: Center(
        child: Text(
          'هذا القسم غير مدعوم حاليًا',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
      ),
    );
  }
}
