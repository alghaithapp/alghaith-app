import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../core/catalog/marketplace_catalog.dart';
import '../../../core/eden_printing.dart';
import '../../../services/feature_config.dart';
import 'screens/eden_printing_screen.dart';
import 'screens/professionals_directory_screen.dart';
import '../real_estate/screens/real_estate_deal_hub_screen.dart';
import '../taxi/screens/customer/taxi_customer_shell.dart';
import '../taxi/screens/customer/taxi_bazaar_delivery_screen.dart';
import '../taxi/screens/customer/phone_taxi_directory_screen.dart';
import '../salary_cashout/models/salary_cashout_request.dart';
import '../salary_cashout/screens/customer/salary_cashout_request_screen.dart';
import 'screens/catalog_products_screen.dart';
import 'screens/category_hub_screen.dart';
import 'screens/grocery_market_screen.dart';
import 'screens/offers_catalog_screen.dart';
import 'screens/shopping_stores_screen.dart';
import 'screens/shopping_shared_widgets.dart';
import 'screens/used_products_screen.dart';
import 'screens/global_shopping_screen.dart';
import 'screens/customer_car_sell_screen.dart';
import 'screens/customer_car_request_screen.dart';

class MarketplaceRouter {
  const MarketplaceRouter._();

  static Widget screenForCategory(MarketplaceCategoryDefinition def,
      {bool hideBack = true}) {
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
        if (def.id == 'used') {
          return UsedProductsScreen(hideBack: hideBack);
        }
        if (def.id == 'global_shopping') {
          return GlobalShoppingScreen(hideBack: hideBack);
        }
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
    // العقارات أصبحت نشراً مباشراً للزبون — نفس واجهة القسم للجميع.
    return const RealEstateDealHubScreen(hideBack: false);
  }

  static Future<void> openSubCategory(
    BuildContext context,
    MarketplaceCategoryDefinition category,
    MarketplaceSubCategory sub,
  ) async {
    if (category.id == 'product' &&
        MarketplaceCatalog.isAdultOnlyShoppingSubCategory(sub.id)) {
      final confirmed = await _confirmAdultAccess(context, sub.titleAr);
      if (!confirmed || !context.mounted) return;
    }

    if (category.id == 'salary_cashout') {
      final serviceKind = sub.id == 'card_topup'
          ? SalaryCashoutServiceKind.cardTopup
          : SalaryCashoutServiceKind.salaryCashout;
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => SalaryCashoutRequestScreen(
            serviceKind: serviceKind,
          ),
        ),
      );
      return;
    }

    if (category.id == 'global_shopping') {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => const GlobalShoppingScreen(),
        ),
      );
      return;
    }

    if (category.id == 'cars') {
      if (sub.id == 'taxi_request') {
        if (!FeatureConfig().taxiCustomerEnabled) return;
        TaxiCustomerShell.open(context);
        return;
      }
      if (sub.id == 'taxi_delivery') {
        if (!FeatureConfig().taxiDeliveryEnabled) return;
        Navigator.of(context, rootNavigator: true).push(
          CupertinoPageRoute(
            builder: (_) => const TaxiBazaarDeliveryScreen(),
          ),
        );
        return;
      }
      if (sub.id == 'phone_taxi') {
        if (!FeatureConfig().phoneTaxiEnabled) return;
        Navigator.of(context, rootNavigator: true).push(
          CupertinoPageRoute(
            builder: (_) => const PhoneTaxiDirectoryScreen(),
          ),
        );
        return;
      }
      if (sub.id == 'car_buy' || sub.id == 'car_sell') {
        Navigator.of(context).push(
          CupertinoPageRoute(
            builder: (_) => const CustomerCarSellScreen(),
          ),
        );
        return;
      }
      if (MarketplaceCatalog.isCarRequestHub(sub.id)) {
        Navigator.of(context).push(
          CupertinoPageRoute(
            builder: (_) => CustomerCarRequestScreen(hubId: sub.id),
          ),
        );
        return;
      }
    }

    if (category.id == 'professionals') {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => ProfessionalsDirectoryScreen(profession: sub),
        ),
      );
      return;
    }

    if (category.id == 'tourism' &&
        (sub.id == 'hotels' || sub.id == 'flights')) {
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
      } else if (sub.id == 'abdullah_library') {
        store = EdenPrinting.abdullahLibrary;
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

    if (category.id == 'used') {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => UsedProductsScreen(
            initialSubCategoryId: sub.id,
            hideBack: false,
          ),
        ),
      );
      return;
    }

    // هايبر ماركت الغيث: قسم الغذائية أو المنزلية من منتجات برنامج الكاشير.
    if (category.id == MarketplaceCatalog.alghaithMarketCategoryId) {
      Navigator.of(context).push(
        CupertinoPageRoute(
          builder: (_) => GroceryMarketScreen(subCategory: sub),
        ),
      );
      return;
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

  static Future<bool> _confirmAdultAccess(
    BuildContext context,
    String sectionTitle,
  ) async {
    final result = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text(
          'تنبيه +18',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: Text(
          'قسم «$sectionTitle» مخصص لمن أتمّ 18 عاماً فأكثر.\nهل تؤكد أنك تبلغ 18 سنة أو أكثر؟',
          style: const TextStyle(fontFamily: 'Cairo', height: 1.45),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(
              'إلغاء',
              style: TextStyle(fontFamily: 'Cairo'),
            ),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'نعم، أبلغ 18+',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    return result == true;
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: CupertinoColors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  CupertinoIcons.time,
                  size: 40,
                  color: Color(0xFF25D366),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'قريباً',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1C1C1E),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  height: 1.6,
                  color: CupertinoColors.systemGrey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
