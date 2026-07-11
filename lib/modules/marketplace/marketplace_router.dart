import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/eden_printing.dart';
import 'screens/eden_printing_screen.dart';
import 'screens/professionals_directory_screen.dart';
import '../real_estate/screens/real_estate_deal_hub_screen.dart';
import '../taxi/screens/customer/taxi_customer_shell.dart';
import '../salary_cashout/models/salary_cashout_request.dart';
import '../salary_cashout/screens/customer/salary_cashout_request_screen.dart';
import 'screens/catalog_products_screen.dart';
import 'screens/category_hub_screen.dart';
import 'screens/offers_catalog_screen.dart';
import 'screens/shopping_stores_screen.dart';
import 'screens/shopping_shared_widgets.dart';

class MarketplaceRouter {
  const MarketplaceRouter._();

  static Widget screenForCategory(MarketplaceCategoryDefinition def, {bool hideBack = true}) {
    switch (def.entryMode) {
      case CategoryEntryMode.directStores:
        return ShoppingStoresScreen(
          storeKind: def.id == 'restaurant'
              ? MerchantStoreKind.restaurant
              : MerchantStoreKind.shopping,
          serviceId: def.apiServiceId,
          productCategory: def.apiProductCategory,
          marketplaceCategory: def.id,
          titleAr: def.storeTitleAr,
          subtitleAr: def.storeSubtitleAr,
          showCuisineFilters: def.showCuisineFilters,
          bazaarKindFilter: def.id == 'bazar_ghaith' ? 'all' : null,
          hideBack: hideBack,
        );
      case CategoryEntryMode.offers:
        return OffersCatalogScreen(hideBack: hideBack);
      case CategoryEntryMode.realEstate:
        return RealEstateDealHubScreen(hideBack: hideBack);
      case CategoryEntryMode.professionals:
        return CategoryHubScreen(category: def, hideBack: hideBack);
      case CategoryEntryMode.cars:
        return CategoryHubScreen(category: def, hideBack: hideBack);
      case CategoryEntryMode.salaryCashout:
        return CategoryHubScreen(category: def, hideBack: hideBack);
      case CategoryEntryMode.subCategoryHub:
      case CategoryEntryMode.directCatalog:
        if (def.subCategories.isEmpty &&
            def.entryMode == CategoryEntryMode.directCatalog) {
          return CatalogProductsScreen(
            category: def.apiProductCategory,
            titleAr: def.titleAr,
            subtitleAr: def.hubSubtitleAr,
            hideBack: hideBack,
          );
        }
        return CategoryHubScreen(category: def, hideBack: hideBack);
    }
  }

  static Widget realEstateMerchantScreen() {
    return const RealEstateDealHubScreen(merchantMode: true);
  }

  static void openSubCategory(
    BuildContext context,
    MarketplaceCategoryDefinition category,
    MarketplaceSubCategory sub,
  ) {
    if (category.id == 'salary_cashout') {
      final kind = sub.id == 'card_topup'
          ? SalaryCashoutServiceKind.cardTopup
          : SalaryCashoutServiceKind.salaryCashout;
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => SalaryCashoutRequestScreen(serviceKind: kind),
        ),
      );
      return;
    }

    if (category.id == 'cars') {
      if (sub.id == 'taxi_request') {
        Navigator.of(context, rootNavigator: true).push(
          CupertinoPageRoute(
            builder: (_) => const TaxiCustomerShell(),
          ),
        );
        return;
      }
      if (sub.id == 'car_sell') {
        return;
      }
    }

    if (category.id == 'professionals' || category.id == 'gen_services') {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ProfessionalsDirectoryScreen(profession: sub),
        ),
      );
      return;
    }

    if (category.id == 'tourism' && (sub.id == 'hotels' || sub.id == 'flights')) {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => _ComingSoonFeatureScreen(
            title: sub.titleAr,
            subtitle: 'خدمة ${sub.titleAr} قيد التطوير وستكون متاحة قريباً.',
          ),
        ),
      );
      return;
    }

    if (category.id == 'eden_printing') {
      EdenPrintingStore? store;
      if (sub.id == 'jannat_aden' || sub.id == 'printing') {
        store = EdenPrinting.jannatAden;
      } else if (sub.id == 'alghaith_ads') {
        store = EdenPrinting.alghaithAds;
      }
      if (store != null) {
        Navigator.of(context).push(
          CupertinoPageRoute(
            builder: (_) => EdenPrintingScreen(store: store),
          ),
        );
        return;
      }
    }

    final mode = sub.browseMode;

    if (mode == SubCategoryBrowseMode.stores) {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ShoppingStoresScreen(
            subCategory: sub,
            storeKind: category.id == 'restaurant'
                ? MerchantStoreKind.restaurant
                : MerchantStoreKind.shopping,
            serviceId: category.apiServiceId,
            productCategory: category.apiProductCategory,
            marketplaceCategory: category.id,
            titleAr: sub.titleAr,
            subtitleAr: category.storeSubtitleAr,
            showCuisineFilters: category.showCuisineFilters,
            hideBack: false,
          ),
        ),
      );
      return;
    }

    if (mode == SubCategoryBrowseMode.professionals) {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ProfessionalsDirectoryScreen(profession: sub),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => CatalogProductsScreen(
          category: category.apiProductCategory,
          subCategoryId: sub.id,
          titleAr: sub.titleAr,
          subtitleAr: category.hubSubtitleAr,
          hideBack: false,
        ),
      ),
    );
  }

  static void openRealEstateMerchantHub(BuildContext context) {
    Navigator.of(context).push(
      CupertinoPageRoute(builder: (_) => realEstateMerchantScreen()),
    );
  }
}

class _ComingSoonFeatureScreen extends StatelessWidget {
  final String title;
  final String subtitle;

  const _ComingSoonFeatureScreen({
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: CupertinoNavigationBar(
        middle: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontFamily: 'Cairo',
          ),
        ),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              CupertinoIcons.time,
              size: 64,
              color: CupertinoColors.systemGrey3,
            ),
            const SizedBox(height: 16),
            Text(
              subtitle,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 16,
                color: CupertinoColors.systemGrey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
