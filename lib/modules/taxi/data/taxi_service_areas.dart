import '../../../core/data/taxi_catalog.dart';
import '../../../core/data/taxi_service_area.dart';

export '../../../core/data/taxi_service_area.dart';

// مناطق خدمة طلب التكسي — تُحمّل من الباكند.

class TaxiServiceAreas {
  const TaxiServiceAreas._();

  static const String suwayraId = 'suwayra';

  /// المنطقة الافتراضية النشطة حالياً في التطبيق.
  static const String defaultAreaId = suwayraId;

  static const TaxiServiceArea suwayra = TaxiServiceArea(
    id: suwayraId,
    nameAr: 'الصويرة',
    governorateNameAr: 'واسط',
    centerLat: 32.9256,
    centerLng: 44.7766,
  );

  /// أضف مناطق جديدة من لوحة الأدمن — تُحمّل هنا تلقائياً.
  static List<TaxiServiceArea> get all =>
      TaxiCatalog.serviceAreas.isNotEmpty
          ? TaxiCatalog.serviceAreas
          : const [suwayra];

  static TaxiServiceArea byId(String? id) {
    final key = (id ?? '').trim();
    if (key.isEmpty) return suwayra;
    for (final area in all) {
      if (area.id == key || area.nameAr == key) return area;
    }
    return suwayra;
  }

  static TaxiServiceArea get active => byId(defaultAreaId);

  static bool isKnownAreaId(String? id) {
    final key = (id ?? '').trim();
    if (key.isEmpty) return false;
    return all.any((area) => area.id == key || area.nameAr == key);
  }

  /// يطبّع معرّف المنطقة؛ الأماكن القديمة بلا حقل تُعدّ للصويرة.
  static String normalizeAreaId(String? raw) {
    final key = (raw ?? '').trim();
    if (key.isEmpty) return suwayraId;
    return byId(key).id;
  }
}
