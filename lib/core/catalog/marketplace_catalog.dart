import '../../services/app_config_service.dart';
import '../../services/feature_config.dart';
import '../../models/app_models.dart';
import '../../models/home_category_platform_override.dart';
import 'food_venue_types.dart';

/// كيف يُتصفّح القسم الفرعي.
enum SubCategoryBrowseMode {
  /// متاجر/مطاعم → ServiceStoresScreen
  stores,

  /// منتجات من API catalog
  catalog,

  /// بروفايلات مهنيين / مزودي خدمة → ProfessionalsDirectoryScreen
  professionals,

  /// لوازم مكتبية ومدرسية → شبكة فئات فرعية
  schoolHub,
}

/// نقطة دخول القسم الرئيسي.
enum CategoryEntryMode {
  /// مباشرة لقائمة المتاجر (مطاعم)
  directStores,

  /// شبكة أقسام فرعية ثم تصفح
  subCategoryHub,

  /// كatalog مباشر بدون أقسام فرعية
  directCatalog,

  /// عروض وخصومات
  offers,

  /// عقارات
  realEstate,

  /// مهنيون
  professionals,

  /// سيارات (مع استثناءات تكسي/طلب سيارة)
  cars,

  /// صرف مستحقات الرواتب وشحن بطاقة
  salaryCashout,
}

class MarketplaceSubCategory extends ServiceCategory {
  final SubCategoryBrowseMode browseMode;

  const MarketplaceSubCategory({
    required super.id,
    required super.titleAr,
    required super.titleEn,
    required super.image,
    this.browseMode = SubCategoryBrowseMode.stores,
  });
}

class MarketplaceCategoryDefinition {
  final String id;
  final String titleAr;
  final String titleEn;
  final String image;
  final CategoryEntryMode entryMode;
  final String apiServiceId;
  final String apiProductCategory;
  final String hubTitleAr;
  final String hubSubtitleAr;
  final String storeTitleAr;
  final String storeSubtitleAr;
  final SubCategoryBrowseMode defaultSubBrowseMode;
  final List<MarketplaceSubCategory> subCategories;
  final bool showCuisineFilters;

  const MarketplaceCategoryDefinition({
    required this.id,
    required this.titleAr,
    required this.titleEn,
    required this.image,
    required this.entryMode,
    required this.apiServiceId,
    required this.apiProductCategory,
    required this.hubTitleAr,
    required this.hubSubtitleAr,
    required this.storeTitleAr,
    required this.storeSubtitleAr,
    this.defaultSubBrowseMode = SubCategoryBrowseMode.stores,
    this.subCategories = const [],
    this.showCuisineFilters = false,
  });

  ServiceCategory get asServiceCategory => ServiceCategory(
        id: id,
        titleAr: titleAr,
        titleEn: titleEn,
        image: image,
      );
}

class MarketplaceCatalog {
  const MarketplaceCatalog._();

  static const List<MarketplaceCategoryDefinition> categories = [
    MarketplaceCategoryDefinition(
      id: 'bazar_ghaith',
      titleAr: 'بازار ومطاعم الغيث',
      titleEn: 'Al-Ghaith Bazaar',
      image: 'assets/images/bazar_ghaith_banner.png',
      entryMode: CategoryEntryMode.directStores,
      apiServiceId: 'bazar_ghaith',
      apiProductCategory: 'bazar_ghaith',
      hubTitleAr: 'بازار ومطاعم الغيث',
      hubSubtitleAr: 'كل احتياجاتك في سلة واحدة وبكلفة توصيل 1000 دينار فقط',
      storeTitleAr: 'بازار ومطاعم الغيث',
      storeSubtitleAr: '',
      showCuisineFilters: true,
    ),
    MarketplaceCategoryDefinition(
      id: alghaithMarketCategoryId,
      titleAr: 'هايبر ماركت الغيث',
      titleEn: 'Alghaith Hypermarket',
      image: 'assets/images/cat_alghaith_market.png',
      entryMode: CategoryEntryMode.subCategoryHub,
      apiServiceId: 'product',
      apiProductCategory: 'product',
      hubTitleAr: 'هايبر ماركت الغيث',
      hubSubtitleAr: '',
      storeTitleAr: 'هايبر ماركت الغيث',
      storeSubtitleAr: '',
      defaultSubBrowseMode: SubCategoryBrowseMode.catalog,
      subCategories: _alghaithMarketSubCategories,
    ),
    MarketplaceCategoryDefinition(
      id: 'cars',
      titleAr: 'السيارات',
      titleEn: 'Cars',
      image: 'assets/images/cat_cars.png',
      entryMode: CategoryEntryMode.cars,
      apiServiceId: 'cars',
      apiProductCategory: 'cars',
      hubTitleAr: 'قسم السيارات',
      hubSubtitleAr: 'شراء وخدمات السيارات',
      storeTitleAr: 'السيارات',
      storeSubtitleAr: 'تصفح إعلانات السيارات',
      defaultSubBrowseMode: SubCategoryBrowseMode.catalog,
      subCategories: _carsSubCategories,
    ),
    MarketplaceCategoryDefinition(
      id: 'restaurant',
      titleAr: FoodVenueTypes.sectionTitleAr,
      titleEn: FoodVenueTypes.sectionTitleEn,
      image: 'assets/images/cat_restaurant_home.png',
      entryMode: CategoryEntryMode.subCategoryHub,
      apiServiceId: 'restaurant',
      apiProductCategory: 'restaurant',
      hubTitleAr: FoodVenueTypes.sectionTitleAr,
      hubSubtitleAr: FoodVenueTypes.sectionSubtitleAr,
      storeTitleAr: FoodVenueTypes.sectionTitleAr,
      storeSubtitleAr: FoodVenueTypes.sectionSubtitleAr,
      showCuisineFilters: false,
      defaultSubBrowseMode: SubCategoryBrowseMode.stores,
      subCategories: _restaurantSubCategories,
    ),
    MarketplaceCategoryDefinition(
      id: 'product',
      titleAr: 'التسوق',
      titleEn: 'Shopping',
      image: 'assets/images/cat_shopping.png',
      entryMode: CategoryEntryMode.subCategoryHub,
      apiServiceId: 'product',
      apiProductCategory: 'product',
      hubTitleAr: 'أقسام التسوق',
      hubSubtitleAr: 'تصفح المتاجر حسب القسم',
      storeTitleAr: 'المتاجر',
      storeSubtitleAr: 'اختر متجرك واطلب',
      defaultSubBrowseMode: SubCategoryBrowseMode.stores,
      subCategories: _shoppingSubCategories,
    ),
    MarketplaceCategoryDefinition(
      id: 'real_estate',
      titleAr: 'العقارات',
      titleEn: 'Real Estate',
      image: 'assets/images/cat_real_estate.png',
      entryMode: CategoryEntryMode.realEstate,
      apiServiceId: 'real_estate',
      apiProductCategory: 'real_estate',
      hubTitleAr: 'العقارات',
      hubSubtitleAr: 'شراء وإيجار',
      storeTitleAr: 'العقارات',
      storeSubtitleAr: 'تصفح العروض العقارية',
      subCategories: _realEstateSubCategories,
    ),
    MarketplaceCategoryDefinition(
      id: 'eden_printing',
      titleAr: 'مطابع وإعلانات',
      titleEn: 'Printing & Advertising',
      image: 'assets/images/cat_eden_printing.png',
      entryMode: CategoryEntryMode.directStores,
      apiServiceId: 'eden_printing',
      apiProductCategory: 'eden_printing',
      hubTitleAr: 'مطابع وإعلانات',
      hubSubtitleAr: 'مطابع ودعاية وإعلان',
      storeTitleAr: 'مطابع وإعلانات',
      storeSubtitleAr: 'اختر المطبعة أو متجر الإعلانات',
      subCategories: [],
    ),
    MarketplaceCategoryDefinition(
      id: 'used',
      titleAr: 'المنتجات المستعملة',
      titleEn: 'Used Products',
      image: 'assets/images/cat_used.png',
      entryMode: CategoryEntryMode.subCategoryHub,
      apiServiceId: 'used',
      apiProductCategory: 'used',
      hubTitleAr: 'المنتجات المستعملة',
      hubSubtitleAr: 'منتجات مستعملة بحالة جيدة',
      storeTitleAr: 'مستعمل',
      storeSubtitleAr: 'تصفح المنتجات المستعملة',
      defaultSubBrowseMode: SubCategoryBrowseMode.catalog,
      subCategories: _usedSubCategories,
    ),
    MarketplaceCategoryDefinition(
      id: 'beauty',
      titleAr: 'الصحة والجمال',
      titleEn: 'Health & Beauty',
      image: 'assets/images/cat_beauty.png',
      entryMode: CategoryEntryMode.subCategoryHub,
      apiServiceId: 'beauty',
      apiProductCategory: 'beauty',
      hubTitleAr: 'الصحة والجمال',
      hubSubtitleAr: 'صالونات، عيادات تجميل، وصيدليات',
      storeTitleAr: 'الصحة والجمال',
      storeSubtitleAr: 'اختر مزود الخدمة',
      defaultSubBrowseMode: SubCategoryBrowseMode.catalog,
      subCategories: _healthSubCategories,
    ),
    MarketplaceCategoryDefinition(
      id: 'professionals',
      titleAr: 'المهنيين والعمال',
      titleEn: 'Professionals & Workers',
      image: 'assets/images/cat_professionals.png',
      entryMode: CategoryEntryMode.professionals,
      apiServiceId: 'professionals',
      apiProductCategory: 'professionals',
      hubTitleAr: 'المهنيين والعمال',
      hubSubtitleAr: 'تواصل مع مهنيين وعمال موثوقين',
      storeTitleAr: 'المهنيين والعمال',
      storeSubtitleAr: 'اختر المهنة المناسبة',
      subCategories: _professionalsSubCategories,
    ),
    MarketplaceCategoryDefinition(
      id: 'tourism',
      titleAr: 'السياحة والسفر',
      titleEn: 'Tourism & Travel',
      image: 'assets/images/cat_tourism.png',
      entryMode: CategoryEntryMode.subCategoryHub,
      apiServiceId: 'tourism',
      apiProductCategory: 'tourism',
      hubTitleAr: 'السياحة والسفر',
      hubSubtitleAr: 'فنادق، طيران، وكروبات سياحية',
      storeTitleAr: 'السياحة والسفر',
      storeSubtitleAr: 'استكشف العروض السياحية',
      defaultSubBrowseMode: SubCategoryBrowseMode.catalog,
      subCategories: _tourismSubCategories,
    ),
    MarketplaceCategoryDefinition(
      id: 'salary_cashout',
      titleAr: 'صرف مستحقات الرواتب وشحن بطاقة',
      titleEn: 'Salary Cashout & Card Top-up',
      image: 'assets/images/cat_salary_cashout.png',
      entryMode: CategoryEntryMode.salaryCashout,
      apiServiceId: 'salary_cashout',
      apiProductCategory: 'salary_cashout',
      hubTitleAr: 'صرف مستحقات الرواتب وشحن بطاقة',
      hubSubtitleAr: '',
      storeTitleAr: 'صرف مستحقات الرواتب',
      storeSubtitleAr: 'حدد موقعك والمبلغ التقريبي',
      subCategories: _salaryCashoutSubCategories,
    ),
    MarketplaceCategoryDefinition(
      id: 'global_shopping',
      titleAr: 'التسوق من الخارج',
      titleEn: 'International Shopping',
      image: 'assets/images/cat_global.png',
      entryMode: CategoryEntryMode.subCategoryHub,
      apiServiceId: 'product',
      apiProductCategory: 'product',
      hubTitleAr: 'التسوق من الخارج',
      hubSubtitleAr: 'انشر أو تواصل مع من يعرض منتجات من خارج العراق',
      storeTitleAr: 'التسوق من الخارج',
      storeSubtitleAr: 'إعلانات تواصل — بدون شراء مباشر',
      subCategories: const [],
    ),
    MarketplaceCategoryDefinition(
      id: 'offers',
      titleAr: 'العروض والخصومات',
      titleEn: 'Offers',
      image: 'assets/images/cat_offers.png',
      entryMode: CategoryEntryMode.offers,
      apiServiceId: 'offers',
      apiProductCategory: 'offers',
      hubTitleAr: 'العروض والخصومات',
      hubSubtitleAr: 'أفضل الأسعار من التجار',
      storeTitleAr: 'العروض',
      storeSubtitleAr: 'منتجات مخفّضة من المتاجر',
      subCategories: _offersSubCategories,
    ),
  ];

  static MarketplaceCategoryDefinition? find(String id) {
    for (final category in categories) {
      if (category.id == id) return category;
    }
    return null;
  }

  /// الأقسام الظاهرة للزبون في الصفحة الرئيسية (شبكة الأقسام).
  /// البازار يُعرض عبر البانر العلوي وليس ضمن هذه القائمة.
  static const Set<String> customerHomeCategoryIds = {
    'product',
    'cars',
    alghaithMarketCategoryId,
    'restaurant',
    'real_estate',
    'eden_printing',
    'used',
    'beauty',
    'professionals',
    'tourism',
    'salary_cashout',
    'global_shopping',
    'offers',
  };

  /// الأقسام القابلة للتحكّم من لوحة الأدمن (تُستثنى البازار لأنه بانر علوي).
  static List<MarketplaceCategoryDefinition> get toggleableHomeCategories =>
      categories.where((entry) => entry.id != 'bazar_ghaith').toList();

  static List<ServiceCategory> get homeCategories => categories
      .where((entry) => customerHomeCategoryIds.contains(entry.id))
      .map((entry) => entry.asServiceCategory)
      .toList();

  /// الأقسام الظاهرة للزبون بعد تطبيق إعداد الأدمن عن بُعد.
  static List<ServiceCategory> homeCategoriesWithOverrides(
    Map<String, HomeCategoryPlatformOverride> overrides, {
    required String platform,
  }) =>
      toggleableHomeCategories
          .where(
            (entry) => isHomeCategoryEnabled(
              entry.id,
              overrides: overrides,
              platform: platform,
            ),
          )
          .map((entry) => entry.asServiceCategory)
          .toList();

  /// هل القسم مفعّل على المنصة المحددة؟
  /// بدون إعداد من الأدمن: يُعتبر القسم ظاهراً (true) لتفادي وميض الأقسام عند التحميل.
  static bool isHomeCategoryEnabled(
    String categoryId, {
    required Map<String, HomeCategoryPlatformOverride> overrides,
    required String platform,
  }) {
    final override = overrides[categoryId];
    if (override != null) {
      final platformValue = override.isEnabledOn(platform);
      if (platformValue != null) return platformValue;
    }
    return true;
  }

  /// أقسام لا يختارها التاجر عند التسجيل (إدارية أو مُدارة من المنصة).
  /// لا يحذف بيانات/منتجات موجودة — يمنع الاختيار الجديد فقط.
  static Set<String> get merchantExcludedCategoryIds =>
      Set<String>.from(AppConfigService.instance.professionalExcludedCategoryIds)
        ..add('professionals')
        ..add('bazar_ghaith')
        ..add('taxi_delivery')
        ..add('phone_taxi')
        ..add('salary_cashout')
        ..add('real_estate')
        ..add('used')
        ..add('offers')
        ..add('beauty') // نشر من حساب الزبون داخل أقسام الصحة والجمال
        ..add('restaurant') // نشر من حساب الزبون داخل قسم المطاعم والكوفيات
        ..add('cars') // بيع وطلب السيارات من حساب الزبون
        ..add('product') // تسوق: نشر/إدارة من حساب الزبون
        ..add(alghaithMarketCategoryId) // هايبر ماركت الغيث: منتجاته من برنامج الكاشير
        ..add('tourism') // السياحة تبقى في الرئيسية للزبون فقط
        ..add('global_shopping') // نشر من حساب الزبون داخل قسم التسوق من الخارج
        ..add('eden_printing'); // مطابع: نشر/إدارة من قسم الزبون

  /// الأقسام المتاحة للتجار للتسجيل فيها (باستثناء الأقسام الإدارية أو الخاصة).
  static List<ServiceCategory> get merchantAvailableCategories => categories
      .where((entry) => !merchantExcludedCategoryIds.contains(entry.id))
      .map((entry) => entry.asServiceCategory)
      .toList();

  /// أقسام التسوق — مصدر واحد للزبون والتاجر.
  static List<MarketplaceSubCategory> get shoppingSubCategories =>
      _shoppingSubCategories;

  /// أقسام المطاعم والكافيهات والمخابز.
  static const List<MarketplaceSubCategory> _restaurantSubCategories = [
    MarketplaceSubCategory(
      id: FoodVenueTypes.restaurants,
      titleAr: FoodVenueTypes.restaurantsDisplayAr,
      titleEn: 'Restaurants',
      image: 'assets/images/cat_restaurant.png',
      browseMode: SubCategoryBrowseMode.stores,
    ),
    MarketplaceSubCategory(
      id: FoodVenueTypes.cafes,
      titleAr: FoodVenueTypes.cafesDisplayAr,
      titleEn: 'Cafés',
      image: 'assets/images/shop_cafes.png',
      browseMode: SubCategoryBrowseMode.stores,
    ),
    MarketplaceSubCategory(
      id: FoodVenueTypes.bakeries,
      titleAr: FoodVenueTypes.bakeriesDisplayAr,
      titleEn: 'Bakeries',
      image: 'assets/images/shop_bakery.png',
      browseMode: SubCategoryBrowseMode.stores,
    ),
  ];

  /// هايبر ماركت الغيث (متجر برنامج الكاشير): قسما الغذائية والمنزلية.
  static const String alghaithMarketCategoryId = 'alghaith_market';

  static const List<MarketplaceSubCategory> _alghaithMarketSubCategories = [
    MarketplaceSubCategory(
      id: 'food_items',
      titleAr: 'الغذائية',
      titleEn: 'Food',
      image: 'assets/images/shop_food_items.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
    MarketplaceSubCategory(
      id: 'home_goods',
      titleAr: 'المنزلية',
      titleEn: 'Household',
      image: 'assets/images/shop_home_goods.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
  ];

  static const List<MarketplaceSubCategory> _shoppingSubCategories = [
    MarketplaceSubCategory(id: 'food_items', titleAr: 'مواد غذائية', titleEn: 'Food Items', image: 'assets/images/shop_food_items.png'),
    MarketplaceSubCategory(id: 'home_goods', titleAr: 'مواد منزلية', titleEn: 'Home Goods', image: 'assets/images/shop_home_goods.png'),
    MarketplaceSubCategory(id: 'grocery', titleAr: 'بقالة', titleEn: 'Grocery', image: 'assets/images/shop_grocery.png'),
    MarketplaceSubCategory(id: 'meat', titleAr: 'لحوم', titleEn: 'Meat', image: 'assets/images/shop_meat.png'),
    MarketplaceSubCategory(id: 'electrical_appliances', titleAr: 'أجهزة كهربائية', titleEn: 'Electrical Appliances', image: 'assets/images/shop_electronics.png'),
    MarketplaceSubCategory(id: 'clothing', titleAr: 'الملابس', titleEn: 'Clothing', image: 'assets/images/shop_clothing.png'),
    MarketplaceSubCategory(id: 'shoes_bags', titleAr: 'أحذية وحقائب', titleEn: 'Shoes & Bags', image: 'assets/images/shop_shoes_bags.png'),
    MarketplaceSubCategory(id: 'cosmetics', titleAr: 'كوزمتك', titleEn: 'Cosmetics', image: 'assets/images/shop_cosmetics.png'),
    MarketplaceSubCategory(id: 'gifts', titleAr: 'زهور وهدايا', titleEn: 'Flowers & Gifts', image: 'assets/images/shop_gifts.png'),
    MarketplaceSubCategory(id: 'construction', titleAr: 'مواد إنشائية', titleEn: 'Construction', image: 'assets/images/shop_construction.png'),
    MarketplaceSubCategory(
      id: 'hookah_cigarettes',
      titleAr: 'الأراكيل والسجائر',
      titleEn: 'Hookahs & Cigarettes',
      image: 'assets/images/shop_hookah_cigarettes.png',
    ),
  ];

  /// أقسام تتطلب تأكيد عمر +18 قبل الفتح.
  static const Set<String> adultOnlyShoppingSubCategoryIds = {
    'hookah_cigarettes',
  };

  static bool isAdultOnlyShoppingSubCategory(String? id) {
    final value = id?.trim() ?? '';
    return value.isNotEmpty && adultOnlyShoppingSubCategoryIds.contains(value);
  }

  /// معرّفات قديمة لفئات اللوازم (للتوافق مع منتجات منشورة سابقاً).
  static const Set<String> schoolSuppliesSubCategoryIds = {
    'school_books_magazines',
    'school_pens',
    'school_notebooks',
    'school_colors',
    'school_erasers',
    'books_magazines',
  };

  static bool isSchoolSuppliesSubCategory(String? id) {
    final value = id?.trim();
    if (value == null || value.isEmpty) return false;
    return value == 'school' || schoolSuppliesSubCategoryIds.contains(value);
  }

  static String? schoolSuppliesSubCategoryTitle(String? id) {
    final value = id?.trim();
    if (value == null || value.isEmpty) return null;
    if (value == 'school' || schoolSuppliesSubCategoryIds.contains(value)) {
      return 'لوازم مكتبية ومدرسية';
    }
    return null;
  }

  static String? shoppingSubCategoryTitle(String? id) {
    final schoolTitle = schoolSuppliesSubCategoryTitle(id);
    if (schoolTitle != null) return schoolTitle;
    final value = normalizeShoppingSubCategoryId(id);
    if (value.isEmpty) return null;
    for (final sub in _shoppingSubCategories) {
      if (sub.id == value) return sub.titleAr;
    }
    return null;
  }

  static String normalizeShoppingSubCategoryId(String? id) {
    final value = id?.trim();
    if (value == null || value.isEmpty) return '';
    if (value == 'books_magazines' || schoolSuppliesSubCategoryIds.contains(value)) {
      return 'school';
    }
    // اكسسوارات دُمجت داخل كوزمتك.
    if (value == 'accessories') return 'cosmetics';
    if (value == 'used_accessories') return 'used_cosmetics';
    // ملابس رجالية/نسائية/أطفال دُمجت داخل الملابس.
    if (value == 'women_clothing' ||
        value == 'men_clothing' ||
        value == 'kids_clothing') {
      return 'clothing';
    }
    if (value == 'used_women_clothing' ||
        value == 'used_men_clothing' ||
        value == 'used_kids_clothing') {
      return 'used_clothing';
    }
    return value;
  }

  static bool shoppingSubCategoryMatches(String? productSub, String? filterSub) {
    final filter = normalizeShoppingSubCategoryId(filterSub);
    if (filter.isEmpty) return true;
    final rawProduct = productSub?.trim() ?? '';
    // منتج قديم بلا قسم فرعي — يظهر ضمن قسم المتجر (الخادم يصفّي المتجر مسبقاً).
    if (rawProduct.isEmpty) return true;
    final product = normalizeShoppingSubCategoryId(productSub);
    if (product == filter) return true;
    // قسم لوازم مكتبية: أي منتج قديم ضمن فئات school_* يظهر مع متاجر القسم.
    if (filter == 'school' && isSchoolSuppliesSubCategory(productSub)) {
      return true;
    }
    return false;
  }

  static const List<MarketplaceSubCategory> _salaryCashoutSubCategories = [
    MarketplaceSubCategory(
      id: 'salary_cashout',
      titleAr: 'صرف مستحقات رواتب',
      titleEn: 'Salary Cashout',
      image: 'assets/images/cat_salary_cashout_inner.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
    MarketplaceSubCategory(
      id: 'card_topup',
      titleAr: 'شحن بطاقات',
      titleEn: 'Card Top-up',
      image: 'assets/images/cat_card_topup.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
  ];

  static const List<MarketplaceSubCategory> _carsSubCategories = [
    MarketplaceSubCategory(id: 'taxi_request', titleAr: 'طلب تكسي', titleEn: 'Taxi Request', image: 'assets/images/car_taxi_request.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(
      id: 'phone_taxi',
      titleAr: 'طلب سيارة هاتفياً',
      titleEn: 'Phone Car Request',
      image: 'assets/images/car_phone_taxi.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
    MarketplaceSubCategory(
      id: 'taxi_delivery',
      titleAr: 'تكسي البازار',
      titleEn: 'Bazaar Taxi',
      image: 'assets/images/cat_taxi_bazaar_delivery.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
    MarketplaceSubCategory(id: 'car_cargo_request', titleAr: 'طلب سيارة حمل', titleEn: 'Cargo Truck Request', image: 'assets/images/car_cargo_request.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(
      id: 'car_machinery_request',
      titleAr: 'طلبات آليات ومعدات إنشائية وزراعية',
      titleEn: 'Machinery & Equipment Requests',
      image: 'assets/images/car_machinery_request.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
    MarketplaceSubCategory(id: 'car_buy', titleAr: 'شراء سيارة', titleEn: 'Buy Car', image: 'assets/images/car_buy.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'car_sell', titleAr: 'بيع سيارة', titleEn: 'Sell Car', image: 'assets/images/car_sell.png', browseMode: SubCategoryBrowseMode.catalog),
  ];

  /// أنواع «طلب سيارة أجرة» فقط: 4 راكب / 11 / باص.
  static const List<MarketplaceSubCategory> _carTaxiRequestTypes = [
    MarketplaceSubCategory(id: 'car_4seat', titleAr: 'سيارة 4 راكب', titleEn: '4-Seat Car', image: 'assets/images/car_req_4seat.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'car_starx11', titleAr: 'سيارة 11 راكب', titleEn: '11-Seat Car', image: 'assets/images/car_starx11.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'car_bus', titleAr: 'باص', titleEn: 'Bus', image: 'assets/images/car_bus.png', browseMode: SubCategoryBrowseMode.catalog),
  ];

  static const List<MarketplaceSubCategory> _carCargoRequestTypes = [
    MarketplaceSubCategory(id: 'car_truck', titleAr: 'سيارة حمل', titleEn: 'Truck', image: 'assets/images/car_cargo_request.png', browseMode: SubCategoryBrowseMode.catalog),
  ];

  static const List<MarketplaceSubCategory> _carMachineryRequestTypes = [
    MarketplaceSubCategory(
      id: 'car_machinery_construction',
      titleAr: 'معدات إنشائية',
      titleEn: 'Construction Equipment',
      image: 'assets/images/car_machinery_request.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
    MarketplaceSubCategory(
      id: 'car_machinery_agriculture',
      titleAr: 'معدات زراعية',
      titleEn: 'Agricultural Equipment',
      image: 'assets/images/car_machinery_request.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
  ];

  /// توافق قديم — كانت تشمل الحمل أيضاً.
  static const List<MarketplaceSubCategory> _carRequestSubCategories = [
    ..._carCargoRequestTypes,
    ..._carMachineryRequestTypes,
  ];

  static const List<MarketplaceSubCategory> _tourismSubCategories = [
    MarketplaceSubCategory(id: 'flights', titleAr: 'تذاكر طيران', titleEn: 'Flight Tickets', image: 'assets/images/tour_flights.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'hotels', titleAr: 'حجز فنادق', titleEn: 'Hotel Booking', image: 'assets/images/tour_hotels.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'groups', titleAr: 'كروبات سياحية', titleEn: 'Tour Groups', image: 'assets/images/tour_groups.png', browseMode: SubCategoryBrowseMode.catalog),
  ];

  static const List<MarketplaceSubCategory> _healthSubCategories = [
    MarketplaceSubCategory(id: 'أطباء وعيادات', titleAr: 'أطباء وعيادات', titleEn: 'Doctors & Clinics', image: 'assets/images/health_doctors.png', browseMode: SubCategoryBrowseMode.stores),
    MarketplaceSubCategory(id: 'صيدلية', titleAr: 'صيدلية', titleEn: 'Pharmacy', image: 'assets/images/health_pharmacies.png', browseMode: SubCategoryBrowseMode.stores),
    // مختبرات طبية / صورة مستشفيات — مخفي مؤقتاً حتى يتوفر مسجّلون.
    // MarketplaceSubCategory(id: 'مختبرات طبية', titleAr: 'مختبرات طبية', titleEn: 'Medical Labs', image: 'assets/images/health_hospitals.png', browseMode: SubCategoryBrowseMode.stores),
    MarketplaceSubCategory(id: 'صالون نسائي', titleAr: 'صالون نسائي', titleEn: 'Female Salon', image: 'assets/images/health_salon.png', browseMode: SubCategoryBrowseMode.stores),
    MarketplaceSubCategory(id: 'صالون رجالي', titleAr: 'صالون رجالي', titleEn: 'Male Salon', image: 'assets/images/cat_pharmacy.png', browseMode: SubCategoryBrowseMode.stores),
  ];

  static const List<({String id, String labelAr})> doctorWorkingDays = [
    (id: 'saturday', labelAr: 'السبت'),
    (id: 'sunday', labelAr: 'الأحد'),
    (id: 'monday', labelAr: 'الاثنين'),
    (id: 'tuesday', labelAr: 'الثلاثاء'),
    (id: 'wednesday', labelAr: 'الأربعاء'),
    (id: 'thursday', labelAr: 'الخميس'),
    (id: 'friday', labelAr: 'الجمعة'),
  ];

  static const List<String> doctorSpecialties = [
    'طب القلب',
    'طب الأطفال',
    'طب حديثي الولادة',
    'الطب الباطني',
    'طب عام',
    'الجراحة العامة',
    'طب النساء والتوليد',
    'طب العيون',
    'طب الأنف والأذن والحنجرة',
    'طب الأسنان',
    'تقويم وتجميل الأسنان',
    'الأمراض الجلدية',
    'جراحة العظام',
    'جراحة الدماغ',
    'العمود الفقري',
    'رعاية حوامل',
    'الأمراض الصدرية والتنفسية',
    'الأمراض العصبية',
    'الجهاز الهضمي والمناظير',
    'أمراض المسالك البولية',
    'أمراض الكلى',
    'أمراض الدم',
    'الأمراض الروماتيزمية',
    'الغدد الصماء والسكري',
    'الأمراض المعدية',
    'علاج الأورام',
    'الطب النفسي',
    'العلاج الطبيعي والتأهيل',
    'الطب الرياضي',
    'الطب التجميلي والليزر',
    'التغذية العلاجية',
    'طب العقم والإنجاب',
    'الأشعة والتصوير',
    'الطب المخبري',
    'جراحة الأوعية الدموية',
    'طب الطوارئ',
  ];

  static const List<MarketplaceSubCategory> _realEstateSubCategories = [
    MarketplaceSubCategory(id: 'house', titleAr: 'دار', titleEn: 'House', image: 'assets/images/re_house.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'land', titleAr: 'أرض', titleEn: 'Land', image: 'assets/images/re_land.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'shops', titleAr: 'محلات تجارية', titleEn: 'Commercial Shops', image: 'assets/images/re_shops.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'apartment', titleAr: 'شقة', titleEn: 'Apartment', image: 'assets/images/re_apartment.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'building', titleAr: 'بناية سكنية تجارية', titleEn: 'Building', image: 'assets/images/re_building.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'farm', titleAr: 'مزرعة', titleEn: 'Farm', image: 'assets/images/re_farm.png', browseMode: SubCategoryBrowseMode.catalog),
  ];

  static const List<MarketplaceSubCategory> _edenPrintingSubCategories = [
    MarketplaceSubCategory(id: 'printing', titleAr: 'طباعة', titleEn: 'Printing', image: 'assets/images/cat_eden_printing.png'),
  ];

  /// أقسام المهنيين — مصدر واحد للزبون والتاجر (+ تخصيص من لوحة الأدمن).
  static const Set<String> _legacyProfessionIds = {
    'cleaner',
    'loading_worker',
    'carpenter',
    'aluminum_glass',
  };

  static List<MarketplaceSubCategory> get professionalsSubCategories {
    final dynamicItems = AppConfigService.instance.professionalCategoryItems;
    if (dynamicItems.isEmpty) return _professionalsSubCategories;

    final staticById = {
      for (final item in _professionalsSubCategories) item.id: item,
    };

    final merged = <MarketplaceSubCategory>[];
    for (final entry in dynamicItems) {
      final id = entry['id']?.toString().trim() ?? '';
      if (id.isEmpty || _legacyProfessionIds.contains(id)) continue;
      final existing = staticById[id];
      if (existing != null) {
        final labelAr = entry['labelAr']?.toString().trim();
        merged.add(MarketplaceSubCategory(
          id: existing.id,
          titleAr: (labelAr != null && labelAr.isNotEmpty) ? labelAr : existing.titleAr,
          titleEn: entry['labelEn']?.toString() ?? existing.titleEn,
          image: existing.image,
          browseMode: existing.browseMode,
        ));
        continue;
      }
      final labelAr = entry['labelAr']?.toString().trim() ?? id;
      merged.add(MarketplaceSubCategory(
        id: id,
        titleAr: labelAr,
        titleEn: entry['labelEn']?.toString() ?? labelAr,
        image: 'assets/images/cat_professionals.png',
        browseMode: SubCategoryBrowseMode.catalog,
      ));
    }
    return merged.isEmpty ? _professionalsSubCategories : merged;
  }

  static const List<MarketplaceSubCategory> _professionalsSubCategories = [
    MarketplaceSubCategory(id: 'plumber', titleAr: 'سباك', titleEn: 'Plumber', image: 'assets/images/prof_plumber.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'electrician', titleAr: 'كهربائي', titleEn: 'Electrician', image: 'assets/images/prof_electrician.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'ac_tech', titleAr: 'فني تكييف', titleEn: 'AC Technician', image: 'assets/images/prof_ac.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(
      id: 'carpenter_aluminum_pvc',
      titleAr: 'نجار والمنيوم و PVC',
      titleEn: 'Carpenter, Aluminum & PVC',
      image: 'assets/images/prof_carpenter.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
    MarketplaceSubCategory(id: 'jobs_workers', titleAr: 'الوظائف والعمال', titleEn: 'Jobs & Workers', image: 'assets/images/prof_jobs_workers.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'blacksmith', titleAr: 'حداد', titleEn: 'Blacksmith', image: 'assets/images/prof_blacksmith.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'painter', titleAr: 'صباغ', titleEn: 'Painter', image: 'assets/images/prof_painter.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'builder', titleAr: 'بناء', titleEn: 'Builder', image: 'assets/images/prof_builder.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'cctv_tech', titleAr: 'فني كاميرات مراقبة', titleEn: 'CCTV Technician', image: 'assets/images/prof_cctv.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'network_tech', titleAr: 'فني إنترنت وشبكات', titleEn: 'Network Technician', image: 'assets/images/prof_network.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'gardener', titleAr: 'عامل حدائق', titleEn: 'Gardener', image: 'assets/images/prof_gardener.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'scaffolding', titleAr: 'سكلات - عدد - أليات', titleEn: 'Scaffolding, Tools & Machinery', image: 'assets/images/prof_scaffolding.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'car_services', titleAr: 'خدمات سيارات', titleEn: 'Car Services', image: 'assets/images/prof_car_services.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'home_appliance_repair', titleAr: 'صيانة أجهزة المنزل والعدد اليدوي', titleEn: 'Home Appliance & Hand Tools Repair', image: 'assets/images/prof_home_appliance_repair.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'photography', titleAr: 'استوديوهات تصوير', titleEn: 'Photography Studio', image: 'assets/images/prof_photography.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'wedding', titleAr: 'تجهيز الأعراس والمناسبات', titleEn: 'Wedding & Events', image: 'assets/images/prof_wedding.png', browseMode: SubCategoryBrowseMode.catalog),
  ];

  /// اختصاصات فرعية لخدمات السيارات (تُختار عند تسجيل مهني "خدمات سيارات").
  static const List<MarketplaceSubCategory> carServiceSpecialties = [
    MarketplaceSubCategory(id: 'vitre', titleAr: 'فيتر', titleEn: 'Glass & Windshield', image: 'assets/images/prof_car_services.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'tinsmith', titleAr: 'سمكري', titleEn: 'Body & Tinsmith', image: 'assets/images/prof_car_services.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'car_painter', titleAr: 'صباغ', titleEn: 'Car Painter', image: 'assets/images/prof_car_services.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'car_electrician', titleAr: 'كهربائي', titleEn: 'Car Electrician', image: 'assets/images/prof_car_services.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'welding_underbody', titleAr: 'حدادة وصدر', titleEn: 'Welding & Underbody', image: 'assets/images/prof_car_services.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'oil_filters', titleAr: 'تبديل زيوت وفلاتر', titleEn: 'Oil & Filters', image: 'assets/images/prof_car_services.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'car_wash', titleAr: 'غسل وحمام سيارات', titleEn: 'Car Wash', image: 'assets/images/prof_car_services.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'car_accessories', titleAr: 'كماليات', titleEn: 'Accessories', image: 'assets/images/prof_car_services.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'car_polish', titleAr: 'بوليش', titleEn: 'Polish', image: 'assets/images/prof_car_services.png', browseMode: SubCategoryBrowseMode.catalog),
  ];

  static const List<MarketplaceSubCategory> _usedSubCategories = [
    MarketplaceSubCategory(id: 'used_home_goods', titleAr: 'مواد منزلية مستعملة', titleEn: 'Used Home Goods', image: 'assets/images/shop_home_goods.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'used_electrical_appliances', titleAr: 'أجهزة كهربائية مستعملة', titleEn: 'Used Electrical Appliances', image: 'assets/images/shop_electronics.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'used_construction', titleAr: 'مواد إنشائية مستعملة', titleEn: 'Used Construction', image: 'assets/images/shop_construction.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'used_shoes_bags', titleAr: 'أحذية وحقائب مستعملة', titleEn: 'Used Shoes & Bags', image: 'assets/images/shop_shoes_bags.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'used_clothing', titleAr: 'ملابس مستعملة', titleEn: 'Used Clothing', image: 'assets/images/shop_clothing.png', browseMode: SubCategoryBrowseMode.catalog),
    MarketplaceSubCategory(id: 'used_other', titleAr: 'متنوعات مستعملة', titleEn: 'Other Used Items', image: 'assets/images/cat_used.png', browseMode: SubCategoryBrowseMode.catalog),
  ];

  static const List<MarketplaceSubCategory> _offersSubCategories = [
    MarketplaceSubCategory(
      id: 'discount',
      titleAr: 'خصم',
      titleEn: 'Discount',
      image: 'assets/images/cat_offers.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
    MarketplaceSubCategory(
      id: 'daily_deal',
      titleAr: 'عرض يومي',
      titleEn: 'Daily Deal',
      image: 'assets/images/cat_offers.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
  ];

  /// فئات العروض عند النشر من حساب التاجر.
  static List<MarketplaceSubCategory> get offersPublishSubCategories =>
      _offersSubCategories;

  /// الخدمات التي تدعم الطلب عبر السلة (مطاعم + تسوق فقط).
  static Set<String> get cartEnabledCategoryIds => Set<String>.from(AppConfigService.instance.cartEnabledCategoryIds);

  static bool usesShoppingCart(String? categoryId) {
    final id = categoryId?.trim();
    if (id == null || id.isEmpty) return false;
    return cartEnabledCategoryIds.contains(id);
  }

  /// كل ما عدا المطاعم والتسوق = إعلان/تواصل (واتساب واتصال).
  static bool isContactListingCategory(String? categoryId) =>
      !usesShoppingCart(categoryId);

  static const Set<String> carTaxiRequestTypeIds = {
    'car_4seat',
    'car_starx11',
    'car_bus',
  };

  static const Set<String> carCargoRequestTypeIds = {
    'car_truck',
  };

  static const Set<String> carMachineryRequestTypeIds = {
    'car_machinery_construction',
    'car_machinery_agriculture',
  };

  /// كل أنواع طلب المركبات/الآليات القابلة للنشر.
  static const Set<String> carServiceSubCategoryIds = {
    ...carTaxiRequestTypeIds,
    ...carCargoRequestTypeIds,
    ...carMachineryRequestTypeIds,
  };

  static const Set<String> carRequestHubIds = {
    'car_cargo_request',
    'car_machinery_request',
  };

  static bool isCarRequestHub(String? id) =>
      carRequestHubIds.contains((id ?? '').trim());

  /// بيع أو شراء سيارة — يظهر فيها السعر وطريقة البيع.
  /// التاجر ينشر تحت «بيع سيارة» فقط؛ الزبون يتصفح «شراء سيارة».
  static bool isCarSaleOrBuySubCategory(String? id) {
    final key = (id ?? '').trim();
    return key == 'car_sell' || key == 'car_buy';
  }

  /// طلب مركبة/آلية (أجرة / حمل / معدات) — بدون سعر أو طريقة بيع.
  static bool isCarRequestSubCategory(String? id) {
    return carServiceSubCategoryIds.contains((id ?? '').trim());
  }

  static List<MarketplaceSubCategory> publishTypesForCarRequestHub(
    String? hubId,
  ) {
    switch ((hubId ?? '').trim()) {
      case 'car_cargo_request':
        return carsCargoRequestPublishSubCategories;
      case 'car_machinery_request':
        return carsMachineryRequestPublishSubCategories;
      case 'car_request':
      default:
        return carsRequestPublishSubCategories;
    }
  }

  static String titleForCarRequestHub(String? hubId) {
    final id = (hubId ?? '').trim();
    for (final sub in _carsSubCategories) {
      if (sub.id == id) return sub.titleAr;
    }
    return 'طلب سيارة أجرة';
  }

  /// أقسام السيارات للزبون.
  /// «بيع سيارة» مخفي — النشر يتم من داخل «شراء سيارة» (مكان المشترين).
  static List<MarketplaceSubCategory> get carsCustomerSubCategories =>
      _carsSubCategories
          .where((sub) => sub.id != 'car_sell')
          .where((sub) => FeatureConfig().isSubCategoryEnabled(sub.id))
          .where((sub) {
            if (sub.id == 'phone_taxi') {
              return AppConfigService.instance.phoneTaxiServiceEnabled;
            }
            return true;
          })
          .toList(growable: false);

  /// نشر معرض السيارات: بيع فقط.
  static List<MarketplaceSubCategory> get carsSellPublishSubCategories => const [
    MarketplaceSubCategory(
      id: 'car_sell',
      titleAr: 'بيع سيارة',
      titleEn: 'Sell Car',
      image: 'assets/images/car_sell.png',
      browseMode: SubCategoryBrowseMode.catalog,
    ),
  ];

  /// نشر «طلب سيارة أجرة»: 4 راكب / 11 / باص فقط.
  static List<MarketplaceSubCategory> get carsRequestPublishSubCategories =>
      _carTaxiRequestTypes;

  static List<MarketplaceSubCategory> get carsCargoRequestPublishSubCategories =>
      _carCargoRequestTypes;

  static List<MarketplaceSubCategory>
      get carsMachineryRequestPublishSubCategories =>
          _carMachineryRequestTypes;

  /// كل أنواع الطلب (أجرة + حمل + آليات) — لنماذج التاجر وإدارة المنشورات.
  static List<MarketplaceSubCategory> get carsAllRequestPublishSubCategories =>
      _carRequestSubCategories;

  /// توافق قديم — لا تستخدم للنشر المختلط.
  @Deprecated('Use carsSellPublishSubCategories or carsRequestPublishSubCategories')
  static List<MarketplaceSubCategory> get carsPublishSubCategories => [
    ...carsAllRequestPublishSubCategories,
    ...carsSellPublishSubCategories,
  ];

  /// خدمة تاجر معرض (بيع) أو خدمة طلب سيارة.
  static bool isCarsMerchantService(String? serviceId) {
    final id = (serviceId ?? '').trim();
    return id == 'cars' || id == 'cars_request';
  }

  /// منتجات كلا الحسابين تُحفظ تحت فئة كتالوج السيارات للزبون.
  static String carsCatalogCategoryId(String? merchantServiceId) {
    return isCarsMerchantService(merchantServiceId) ? 'cars' : (merchantServiceId ?? '');
  }

  /// رسالة فارغة مناسبة لكل قسم (بدل «متاجر» في الصيدليات والعيادات وغيرها).
  static String emptyStoresMessage({
    String? serviceId,
    String? subCategoryId,
    String? subCategoryTitleAr,
    bool isRestaurant = false,
  }) {
    final subId = subCategoryId?.trim() ?? '';
    switch (subId) {
      case 'صيدلية':
        return 'لا توجد صيدليات متاحة حالياً';
      case 'مختبرات طبية':
        return 'لا توجد مختبرات طبية متاحة حالياً';
      case 'أطباء وعيادات':
        return 'لا يوجد أطباء أو عيادات متاحة حالياً';
      case 'صالون رجالي':
      case 'صالون نسائي':
        return 'لا توجد صالونات متاحة حالياً';
      case 'photography':
        return 'لا توجد استوديوهات تصوير متاحة حالياً';
      case 'wedding':
        return 'لا يوجد مزودو تجهيز أعراس ومناسبات حالياً';
    }

    final title = subCategoryTitleAr?.trim() ?? '';
    if (title.isNotEmpty) {
      return 'لا توجد نتائج في $title حالياً';
    }

    if (isRestaurant) return 'لا توجد مطاعم متاحة حالياً';

    switch (serviceId?.trim() ?? '') {
      case 'beauty':
        return 'لا توجد خدمات متاحة في الصحة والجمال حالياً';
      case 'tourism':
        return 'لا توجد عروض سياحية متاحة حالياً';
      case 'professionals':
        return 'لا توجد خدمات مهنية متاحة حالياً';
      case 'restaurant':
        return 'لا توجد مطاعم متاحة حالياً';
      case 'product':
        return 'لا توجد متاجر متاحة حالياً';
      case 'eden_printing':
        return 'لا توجد مطابع أو متاجر إعلانات متاحة حالياً';
      default:
        return 'لا توجد نتائج متاحة حالياً';
    }
  }
}
