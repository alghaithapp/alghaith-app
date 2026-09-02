/// أنواع منشآت قسم المطاعم والكوفيات في السوق.
/// (دُمجت «المرطبات» مع «الكوفيات» — النوعان المعتمدان: مطاعم + كوفيات)
class FoodVenueTypes {
  FoodVenueTypes._();

  static const String sectionTitleAr = 'مطاعم وكافيهات';
  /// تسمية العرض في الواجهة — القيمة المخزنة [cafes] تبقى «كوفيات» للتوافق.
  static const String cafesDisplayAr = 'كافيهات';
  static const String sectionTitleEn = 'Restaurants & Cafés';
  static const String sectionSubtitleAr = '';
  static const String sectionSubtitleEn = '';

  static const String filterAll = 'الكل';
  static const String restaurants = 'مطاعم';
  static const String cafes = 'كوفيات';

  /// قيمة قديمة مخزنة قبل الدمج — تُعرض وتُحفظ كـ «كوفيات».
  static const String beverages = 'مرطبات';

  static const String grills = 'مشويات';
  static const String fastFood = 'وجبات سريعة';

  static const List<String> venueFilterOptions = [
    filterAll,
    restaurants,
    cafes,
  ];

  static const List<String> merchantVenueOptions = [
    restaurants,
    cafes,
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

  /// يوحّد القيم المخزنة: «مرطبات» القديمة تصبح «كوفيات».
  static String normalizeVenue(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return '';
    if (isLegacyCuisineValue(trimmed)) return restaurants;
    if (trimmed == beverages) return cafes;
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
    return parsed.venue;
  }

  static String displayFilterLabel(String value) {
    if (value == cafes) return cafesDisplayAr;
    return value;
  }

  /// فلاتر شاشة المطاعم كما في الموكاب المعتمد (نوعان: مطاعم + كافيهات).
  static const String filterOpenNow = 'مفتوح الآن';
  static const String filterGrillsChip = 'مشاوي';

  static const List<String> restaurantsScreenFilterChips = [
    filterAll,
    filterOpenNow,
    filterGrillsChip,
    cafes,
  ];
}
