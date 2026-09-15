/// أنواع منشآت قسم المطاعم والكافيهات والمخابز في السوق.
class FoodVenueTypes {
  FoodVenueTypes._();

  static const String sectionTitleAr = 'مطاعم وكافيهات ومخابز';
  /// تسمية العرض في الواجهة — القيمة المخزنة [cafes] تبقى «كوفيات» للتوافق.
  static const String cafesDisplayAr = 'كافيهات';
  static const String bakeriesDisplayAr = 'المخابز والمعجنات';
  static const String restaurantsDisplayAr = 'المطاعم';
  static const String sectionTitleEn = 'Restaurants, Cafés & Bakeries';
  static const String sectionSubtitleAr = 'مطاعم · كافيهات · مخابز ومعجنات';
  static const String sectionSubtitleEn = '';

  static const String filterAll = 'الكل';
  static const String restaurants = 'مطاعم';
  static const String cafes = 'كوفيات';
  /// قيمة مخزنة لـ restaurant_category بعد نقل القسم من التسوق.
  static const String bakeries = 'مخابز ومعجنات';

  /// قيمة قديمة مخزنة قبل الدمج — تُعرض وتُحفظ كـ «كوفيات».
  static const String beverages = 'مرطبات';

  static const String grills = 'مشويات';
  static const String fastFood = 'وجبات سريعة';

  static const List<String> venueFilterOptions = [
    filterAll,
    restaurants,
    cafes,
    bakeries,
  ];

  static const List<String> merchantVenueOptions = [
    restaurants,
    cafes,
    bakeries,
  ];

  static const List<String> restaurantCuisineOptions = [
    grills,
    fastFood,
  ];

  static const List<String> restaurantCuisineFilterOptions = [
    filterAll,
    grills,
    fastFood,
  ];

  static bool isLegacyCuisineValue(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed == grills || trimmed == fastFood;
  }

  /// يوحّد القيم المخزنة: «مرطبات» القديمة تصبح «كوفيات»، وbakery → مخابز.
  static String normalizeVenue(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return '';
    if (isLegacyCuisineValue(trimmed)) return restaurants;
    if (trimmed == beverages) return cafes;
    if (trimmed == 'bakery') return bakeries;
    if (merchantVenueOptions.contains(trimmed)) return trimmed;
    return trimmed;
  }

  static String normalizeCuisine(String? value) {
    return value?.trim() ?? '';
  }

  /// يفك القيم القديمة المخزّنة في restaurant_category.
  static ({String venue, String cuisine}) parseStoredVenue({
    String? restaurantCategory,
    String? serviceSubCategory,
  }) {
    final rawCategory = restaurantCategory?.trim() ?? '';
    if (isLegacyCuisineValue(rawCategory)) {
      return (venue: restaurants, cuisine: rawCategory);
    }
    final venue = normalizeVenue(rawCategory);
    final cuisine = normalizeCuisine(serviceSubCategory);
    if (venue == restaurants && isLegacyCuisineValue(cuisine)) {
      return (venue: restaurants, cuisine: cuisine);
    }
    if (venue == restaurants &&
        restaurantCuisineOptions.contains(cuisine)) {
      return (venue: restaurants, cuisine: cuisine);
    }
    // المخابز قد تُحفظ كـ bakery في service_sub_category قديماً.
    if (venue.isEmpty && (cuisine == 'bakery' || cuisine == bakeries)) {
      return (venue: bakeries, cuisine: '');
    }
    return (
      venue: venue,
      cuisine: venue == restaurants ? cuisine : '',
    );
  }

  /// يطابق قسم المطاعم/الكافيهات/المخابز — نفس منطق الخادم في
  /// `merchantMatchesSubCategoryFilter` / `listCustomerRestaurantStores`.
  static bool matchesRestaurantSubHub({
    required String? restaurantCategory,
    String? serviceSubCategory,
    required String subHubId,
  }) {
    final target = normalizeVenue(subHubId);
    if (target.isEmpty) return true;

    final venue = restaurantCategory?.trim() ?? '';
    final cuisine = serviceSubCategory?.trim() ?? '';

    if (target == restaurants) {
      const nonRestaurant = {
        cafes,
        beverages,
        bakeries,
        'bakery',
        'مخابز',
      };
      if (venue.isEmpty) return true;
      if (isLegacyCuisineValue(venue)) return true;
      final normalizedVenue = normalizeVenue(venue);
      if (normalizedVenue == restaurants) return true;
      if (!nonRestaurant.contains(venue)) return true;
      return false;
    }

    if (target == cafes) {
      return venue == cafes || venue == beverages;
    }

    if (target == bakeries) {
      return venue == bakeries ||
          venue == 'bakery' ||
          cuisine == 'bakery';
    }

    final parsed = parseStoredVenue(
      restaurantCategory: restaurantCategory,
      serviceSubCategory: serviceSubCategory,
    );
    return parsed.venue == target;
  }

  static bool matchesVenueFilter(
    String? restaurantCategory,
    String filter, {
    String? serviceSubCategory,
  }) {
    if (filter == filterAll) return true;
    return matchesRestaurantSubHub(
      restaurantCategory: restaurantCategory,
      serviceSubCategory: serviceSubCategory,
      subHubId: filter,
    );
  }

  static bool matchesCuisineFilter({
    required String? restaurantCategory,
    required String? serviceSubCategory,
    required String venueFilter,
    required String cuisineFilter,
  }) {
    if (venueFilter != filterAll &&
        !matchesRestaurantSubHub(
          restaurantCategory: restaurantCategory,
          serviceSubCategory: serviceSubCategory,
          subHubId: venueFilter,
        )) {
      return false;
    }
    if (cuisineFilter == filterAll) return true;
    final parsed = parseStoredVenue(
      restaurantCategory: restaurantCategory,
      serviceSubCategory: serviceSubCategory,
    );
    if (parsed.venue != restaurants && parsed.venue.isNotEmpty) return false;
    return parsed.cuisine == cuisineFilter;
  }

  static String displayVenueLabel({
    String? restaurantCategory,
    String? serviceSubCategory,
  }) {
    final parsed = parseStoredVenue(
      restaurantCategory: restaurantCategory,
      serviceSubCategory: serviceSubCategory,
    );
    if (parsed.venue.isEmpty) return '—';
    if (parsed.venue == restaurants && parsed.cuisine.isNotEmpty) {
      return parsed.cuisine == grills ? 'مشاوي' : parsed.cuisine;
    }
    if (parsed.venue == restaurants) return 'مطعم';
    if (parsed.venue == cafes) return 'كوفي';
    if (parsed.venue == bakeries) return bakeriesDisplayAr;
    return parsed.venue;
  }

  static String displayFilterLabel(String value) {
    if (value == cafes) return cafesDisplayAr;
    if (value == bakeries) return bakeriesDisplayAr;
    if (value == restaurants) return restaurantsDisplayAr;
    return value;
  }

  /// فلاتر شاشة المطاعم كما في الموكاب المعتمد.
  static const String filterOpenNow = 'مفتوح الآن';
  static const String filterGrillsChip = 'مشاوي';

  static const List<String> restaurantsScreenFilterChips = [
    filterAll,
    filterOpenNow,
    filterGrillsChip,
    cafes,
    bakeries,
  ];
}
