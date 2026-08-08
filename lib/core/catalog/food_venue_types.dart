/// أنواع منشآت قسم المطاعم/الكوفيات/المرطبات في السوق.
class FoodVenueTypes {
  FoodVenueTypes._();

  static const String sectionTitleAr = 'مطاعم - كوفيات - مرطبات';
  static const String sectionTitleEn = 'Restaurants - Cafés - Beverages';
  static const String sectionSubtitleAr = '';
  static const String sectionSubtitleEn = '';

  static const String filterAll = 'الكل';
  static const String restaurants = 'مطاعم';
  static const String cafes = 'كوفيات';
  static const String beverages = 'مرطبات';

  static const String grills = 'مشويات';
  static const String fastFood = 'وجبات سريعة';

  static const List<String> venueFilterOptions = [
    filterAll,
    restaurants,
    cafes,
    beverages,
  ];

  static const List<String> merchantVenueOptions = [
    restaurants,
    cafes,
    beverages,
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

  static String normalizeVenue(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return '';
    if (isLegacyCuisineValue(trimmed)) return restaurants;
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
    return (venue: venue, cuisine: venue == restaurants ? cuisine : '');
  }

  static bool matchesVenueFilter(String? restaurantCategory, String filter) {
    if (filter == filterAll) return true;
    final parsed = parseStoredVenue(restaurantCategory: restaurantCategory);
    return parsed.venue == filter;
  }

  static bool matchesCuisineFilter({
    required String? restaurantCategory,
    required String? serviceSubCategory,
    required String venueFilter,
    required String cuisineFilter,
  }) {
    if (cuisineFilter == filterAll) return true;
    final parsed = parseStoredVenue(
      restaurantCategory: restaurantCategory,
      serviceSubCategory: serviceSubCategory,
    );
    if (parsed.venue != restaurants) return true;
    if (venueFilter != filterAll && venueFilter != restaurants) return true;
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
    if (parsed.venue == beverages) return 'مرطبات';
    return parsed.venue;
  }

  /// فلاتر شاشة المطاعم كما في الموكاب المعتمد.
  static const String filterOpenNow = 'مفتوح الآن';
  static const String filterGrillsChip = 'مشاوي';

  static const List<String> restaurantsScreenFilterChips = [
    filterAll,
    filterOpenNow,
    filterGrillsChip,
    cafes,
    beverages,
  ];
}
