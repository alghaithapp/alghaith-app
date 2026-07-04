/// أحجام البيتزا عند نشر وجبات المطاعم.
class PizzaSize {
  PizzaSize._();

  static const String small = 'pizza_small';
  static const String medium = 'pizza_medium';
  static const String large = 'pizza_large';

  static const List<({String id, String labelAr})> options = [
    (id: small, labelAr: 'صغير'),
    (id: medium, labelAr: 'وسط'),
    (id: large, labelAr: 'كبير'),
  ];

  static bool isPizzaSizeId(String? value) {
    final id = value?.trim() ?? '';
    return id == small || id == medium || id == large;
  }

  static String? labelAr(String? value) {
    final id = value?.trim() ?? '';
    for (final option in options) {
      if (option.id == id) return option.labelAr;
    }
    return null;
  }

  /// هل الاسم أو قسم القائمة يشيران إلى بيتزا؟
  static bool looksLikePizza({
    required String name,
    String? sectionName,
  }) {
    final haystack = '${name.trim()} ${sectionName?.trim() ?? ''}'.toLowerCase();
    return haystack.contains('بيتزا') || haystack.contains('pizza');
  }
}
