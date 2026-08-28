import 'iraq_admin_area_models.dart';
import 'iraq_admin_areas_catalog.dart';
import 'iraq_admin_areas_fallback.dart';

export 'iraq_admin_area_models.dart';

// التقسيم الإداري العراقي لاختيار منطقة تواجد الكابتن عند التسجيل.
// حالياً: محافظة واسط — المتاح للاختيار: الصويرة، المزرعة، التنمية.

class IraqAdminAreas {
  const IraqAdminAreas._();

  static const String wasitId = 'wasit';

  static List<IraqGovernorateOption> get fallbackGovernorates =>
      kIraqAdminAreasFallback;

  static List<IraqGovernorateOption> get governorates =>
      IraqAdminAreasCatalog.governorates;

  static IraqGovernorateOption? governorateById(String? id) {
    final key = (id ?? '').trim();
    if (key.isEmpty) return null;
    for (final g in governorates) {
      if (g.id == key || g.nameAr == key) return g;
    }
    return null;
  }

  static IraqGovernorateOption? governorateByName(String? nameAr) {
    final key = (nameAr ?? '').trim();
    if (key.isEmpty) return null;
    for (final g in governorates) {
      if (g.nameAr == key || g.id == key) return g;
    }
    return null;
  }

  static IraqDistrict? districtById(
    IraqGovernorateOption governorate,
    String? id,
  ) {
    final key = (id ?? '').trim();
    if (key.isEmpty) return null;
    for (final d in governorate.districts) {
      if (d.id == key || d.nameAr == key) return d;
    }
    return null;
  }

  static IraqLocality? localityById(IraqDistrict district, String? id) {
    final key = (id ?? '').trim();
    if (key.isEmpty) return null;
    for (final l in district.localities) {
      if (l.id == key || l.nameAr == key) return l;
    }
    return null;
  }

  /// نص موحّد لحقل area للتوافق مع النظام الحالي.
  static String formatWorkArea({
    required String districtNameAr,
    required String localityNameAr,
  }) {
    if (districtNameAr.trim() == localityNameAr.trim()) {
      return districtNameAr.trim();
    }
    return '$districtNameAr — $localityNameAr';
  }

  /// يستنتج اختياراً متاحاً من نص عنوان محفوظ سابقاً.
  static ({String? governorate, String? district, String? locality})?
      inferSelectableFromText(String? raw) {
    final text = (raw ?? '').trim();
    if (text.isEmpty) return null;
    for (final gov in governorates) {
      for (final district in gov.districts) {
        if (!district.selectable) continue;
        for (final locality in district.localities) {
          if (!locality.selectable) continue;
          if (text.contains(locality.nameAr)) {
            return (
              governorate: gov.nameAr,
              district: district.nameAr,
              locality: locality.nameAr,
            );
          }
        }
        if (text.contains(district.nameAr)) {
          for (final locality in district.localities) {
            if (!locality.selectable) continue;
            return (
              governorate: gov.nameAr,
              district: district.nameAr,
              locality: locality.nameAr,
            );
          }
        }
      }
    }
    return null;
  }
}
