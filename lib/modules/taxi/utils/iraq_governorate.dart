import 'dart:math' as math;

/// استخراج محافظة العراق من عنوان أو إحداثيات — لتمييز أجرة المدينة عن أجرة المحافظات.
class IraqGovernorate {
  static const double defaultMinKm = 50;

  static const Map<String, List<String>> _governorateAliases = {
    'بغداد': ['بغداد', 'baghdad'],
    'البصرة': ['البصرة', 'البصره', 'basra', 'basrah'],
    'نينوى': ['نينوى', 'nineveh', 'ninawa'],
    'أربيل': ['أربيل', 'اربيل', 'هولير', 'erbil', 'hawler'],
    'السليمانية': ['السليمانية', 'السليمانيه', 'sulaymaniyah', 'slemani'],
    'دهوك': ['دهوك', 'duhok', 'dahuk'],
    'كركوك': ['كركوك', 'kirkuk'],
    'ديالى': ['ديالى', 'ديالي', 'diyala'],
    'صلاح الدين': ['صلاح الدين', 'saladin'],
    'الأنبار': ['الأنبار', 'الانبار', 'anbar'],
    'بابل': ['بابل', 'babil', 'babylon'],
    'كربلاء': ['كربلاء', 'karbala'],
    'النجف': ['النجف', 'najaf'],
    'واسط': ['واسط', 'wasit'],
    'ذي قار': ['ذي قار', 'dhi qar', 'dhiqar'],
    'ميسان': ['ميسان', 'maysan', 'misan'],
    'المثنى': ['المثنى', 'muthanna'],
  };

  static const List<Map<String, Object>> _cities = [
    {'gov': 'واسط', 'names': ['الصويرة', 'الصويره', 'الكوت', 'النعمانية', 'الحي', 'العزيزية', 'بدرة']},
    {'gov': 'كربلاء', 'names': ['كربلاء', 'الهندية']},
    {'gov': 'بابل', 'names': ['الحلة', 'حلة', 'المحاويل', 'المسيب', 'الهاشمية']},
    {'gov': 'النجف', 'names': ['النجف', 'الكوفة', 'المناذرة']},
    {'gov': 'بغداد', 'names': ['بغداد', 'الكاظمية', 'الأعظمية', 'الكرخ', 'الرصافة']},
    {'gov': 'البصرة', 'names': ['البصرة']},
    {'gov': 'نينوى', 'names': ['الموصل']},
    {'gov': 'أربيل', 'names': ['أربيل', 'اربيل']},
    {'gov': 'السليمانية', 'names': ['السليمانية']},
    {'gov': 'دهوك', 'names': ['دهوك']},
    {'gov': 'كركوك', 'names': ['كركوك']},
    {'gov': 'ديالى', 'names': ['بعقوبة']},
    {'gov': 'صلاح الدين', 'names': ['تكريت', 'سامراء']},
    {'gov': 'الأنبار', 'names': ['الرمادي', 'الفلوجة']},
    {'gov': 'ذي قار', 'names': ['الناصرية']},
    {'gov': 'ميسان', 'names': ['العمارة']},
    {'gov': 'المثنى', 'names': ['السماوة']},
    {'gov': 'القادسية', 'names': ['الديوانية']},
  ];

  static const List<Map<String, Object>> _coords = [
    {'gov': 'واسط', 'lat': 32.9256, 'lng': 44.7766, 'r': 20.0},
    {'gov': 'واسط', 'lat': 32.5055, 'lng': 45.819, 'r': 22.0},
    {'gov': 'واسط', 'lat': 32.548, 'lng': 45.408, 'r': 12.0},
    {'gov': 'واسط', 'lat': 32.174, 'lng': 46.048, 'r': 12.0},
    {'gov': 'واسط', 'lat': 32.91, 'lng': 44.53, 'r': 12.0},
    {'gov': 'كربلاء', 'lat': 32.616, 'lng': 44.025, 'r': 20.0},
    {'gov': 'كربلاء', 'lat': 32.543, 'lng': 44.219, 'r': 10.0},
    {'gov': 'بابل', 'lat': 32.479, 'lng': 44.433, 'r': 18.0},
    {'gov': 'بابل', 'lat': 32.649, 'lng': 44.653, 'r': 12.0},
    {'gov': 'بابل', 'lat': 32.503, 'lng': 44.347, 'r': 10.0},
    {'gov': 'النجف', 'lat': 32.025, 'lng': 44.336, 'r': 18.0},
    {'gov': 'النجف', 'lat': 32.03, 'lng': 44.4, 'r': 10.0},
    {'gov': 'بغداد', 'lat': 33.315, 'lng': 44.366, 'r': 32.0},
    {'gov': 'البصرة', 'lat': 30.508, 'lng': 47.78, 'r': 22.0},
    {'gov': 'نينوى', 'lat': 36.335, 'lng': 43.118, 'r': 22.0},
    {'gov': 'أربيل', 'lat': 36.191, 'lng': 44.009, 'r': 18.0},
    {'gov': 'السليمانية', 'lat': 35.561, 'lng': 45.431, 'r': 18.0},
    {'gov': 'دهوك', 'lat': 36.867, 'lng': 43.008, 'r': 16.0},
    {'gov': 'كركوك', 'lat': 35.468, 'lng': 44.392, 'r': 16.0},
    {'gov': 'ديالى', 'lat': 33.746, 'lng': 44.644, 'r': 16.0},
    {'gov': 'صلاح الدين', 'lat': 34.596, 'lng': 43.678, 'r': 16.0},
    {'gov': 'صلاح الدين', 'lat': 34.198, 'lng': 43.873, 'r': 12.0},
    {'gov': 'الأنبار', 'lat': 33.426, 'lng': 43.3, 'r': 16.0},
    {'gov': 'الأنبار', 'lat': 33.35, 'lng': 43.786, 'r': 12.0},
    {'gov': 'ذي قار', 'lat': 31.058, 'lng': 46.257, 'r': 16.0},
    {'gov': 'ميسان', 'lat': 31.838, 'lng': 47.151, 'r': 16.0},
    {'gov': 'المثنى', 'lat': 31.309, 'lng': 45.28, 'r': 14.0},
    {'gov': 'القادسية', 'lat': 31.989, 'lng': 44.925, 'r': 14.0},
  ];

  static String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp('[إأآ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll('\u0640', '')
        .trim();
  }

  static double _haversineKm(double lat1, double lng1, double lat2, double lng2) {
    const earth = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLng = _degToRad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return 2 * earth * math.asin(math.sqrt(a.clamp(0.0, 1.0)));
  }

  static double _degToRad(double deg) => deg * math.pi / 180;

  static String extractFromText(String address) {
    final raw = address.trim();
    if (raw.isEmpty) return '';
    final prefixed = RegExp(r'محافظة\s+([^\s،,]+(?:\s+[^\s،,]+)?)').firstMatch(raw);
    if (prefixed != null) {
      final fromPrefix = extractFromText(prefixed.group(1) ?? '');
      if (fromPrefix.isNotEmpty) return fromPrefix;
    }

    final normalized = _normalize(raw).replaceAll(RegExp(r'باب\s*بغداد'), ' ');

    for (final row in _cities) {
      final gov = row['gov'] as String;
      final names = row['names'] as List<String>;
      for (final name in names) {
        if (normalized.contains(_normalize(name))) return gov;
      }
    }

    for (final entry in _governorateAliases.entries) {
      for (final alias in entry.value) {
        if (normalized.contains(_normalize(alias))) return entry.key;
      }
    }
    return '';
  }

  static String extractFromCoords(double? lat, double? lng) {
    if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) return '';
    var best = '';
    var bestKm = double.infinity;
    for (final city in _coords) {
      final km = _haversineKm(
        lat,
        lng,
        city['lat'] as double,
        city['lng'] as double,
      );
      final radius = city['r'] as double;
      if (km <= radius && km < bestKm) {
        bestKm = km;
        best = city['gov'] as String;
      }
    }
    return best;
  }

  static String resolve({
    String address = '',
    double? lat,
    double? lng,
  }) {
    final fromText = extractFromText(address);
    if (fromText.isNotEmpty) return fromText;
    return extractFromCoords(lat, lng);
  }

  static bool shouldUseInterGovernorateRate({
    required double oneWayDistanceKm,
    String pickupAddress = '',
    String dropoffAddress = '',
    double? pickupLat,
    double? pickupLng,
    double? dropoffLat,
    double? dropoffLng,
    double minKm = defaultMinKm,
  }) {
    if (!oneWayDistanceKm.isFinite || oneWayDistanceKm <= minKm) return false;

    final pickup = resolve(address: pickupAddress, lat: pickupLat, lng: pickupLng);
    final dropoff = resolve(
      address: dropoffAddress,
      lat: dropoffLat,
      lng: dropoffLng,
    );

    if (pickup.isNotEmpty && dropoff.isNotEmpty && pickup == dropoff) return false;
    if (pickup.isNotEmpty && dropoff.isNotEmpty && pickup != dropoff) return true;
    return true;
  }
}
