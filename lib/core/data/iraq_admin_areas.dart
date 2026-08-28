// التقسيم الإداري العراقي لاختيار منطقة تواجد الكابتن عند التسجيل.
// حالياً: محافظة واسط — المتاح للاختيار: الصويرة، المزرعة، التنمية.

class IraqLocality {
  final String id;
  final String nameAr;
  final bool selectable;

  const IraqLocality({
    required this.id,
    required this.nameAr,
    this.selectable = true,
  });
}

class IraqDistrict {
  final String id;
  final String nameAr;
  final bool selectable;
  final List<IraqLocality> localities;

  const IraqDistrict({
    required this.id,
    required this.nameAr,
    required this.localities,
    this.selectable = true,
  });
}

class IraqGovernorateOption {
  final String id;
  final String nameAr;
  final List<IraqDistrict> districts;

  const IraqGovernorateOption({
    required this.id,
    required this.nameAr,
    required this.districts,
  });
}

class IraqAdminAreas {
  const IraqAdminAreas._();

  static const String wasitId = 'wasit';

  static const List<IraqGovernorateOption> governorates = [
    IraqGovernorateOption(
      id: wasitId,
      nameAr: 'واسط',
      districts: [
        IraqDistrict(
          id: 'kut',
          nameAr: 'الكوت',
          selectable: false,
          localities: [
            IraqLocality(
              id: 'kut_center',
              nameAr: 'مركز القضاء',
              selectable: false,
            ),
            IraqLocality(
              id: 'kut_sheikh_saad',
              nameAr: 'ناحية الشيخ سعد',
              selectable: false,
            ),
            IraqLocality(
              id: 'kut_wasit',
              nameAr: 'ناحية واسط',
              selectable: false,
            ),
            IraqLocality(
              id: 'kut_rural',
              nameAr: 'أرياف الكوت',
              selectable: false,
            ),
          ],
        ),
        IraqDistrict(
          id: 'suwayra',
          nameAr: 'الصويرة',
          selectable: true,
          localities: [
            IraqLocality(id: 'suwayra_center', nameAr: 'الصويرة'),
            IraqLocality(id: 'suwayra_mazraa', nameAr: 'المزرعة'),
            IraqLocality(id: 'suwayra_tanmiya', nameAr: 'التنمية'),
            IraqLocality(
              id: 'suwayra_zubaydiya',
              nameAr: 'ناحية الزبيدية',
              selectable: false,
            ),
            IraqLocality(
              id: 'suwayra_shahimiya',
              nameAr: 'ناحية الشحيمية',
              selectable: false,
            ),
            IraqLocality(
              id: 'suwayra_rural',
              nameAr: 'أرياف الصويرة',
              selectable: false,
            ),
          ],
        ),
        IraqDistrict(
          id: 'aziziya',
          nameAr: 'العزيزية',
          selectable: false,
          localities: [
            IraqLocality(
              id: 'aziziya_center',
              nameAr: 'مركز القضاء',
              selectable: false,
            ),
            IraqLocality(
              id: 'aziziya_hafriya',
              nameAr: 'ناحية الحفرية',
              selectable: false,
            ),
            IraqLocality(
              id: 'aziziya_dabuni',
              nameAr: 'ناحية الدبوني',
              selectable: false,
            ),
            IraqLocality(
              id: 'aziziya_rural',
              nameAr: 'أرياف العزيزية',
              selectable: false,
            ),
          ],
        ),
        IraqDistrict(
          id: 'numaniya',
          nameAr: 'النعمانية',
          selectable: false,
          localities: [
            IraqLocality(
              id: 'numaniya_center',
              nameAr: 'مركز القضاء',
              selectable: false,
            ),
            IraqLocality(
              id: 'numaniya_ahrar',
              nameAr: 'ناحية الأحرار',
              selectable: false,
            ),
            IraqLocality(
              id: 'numaniya_rural',
              nameAr: 'أرياف النعمانية',
              selectable: false,
            ),
          ],
        ),
        IraqDistrict(
          id: 'hai',
          nameAr: 'الحي',
          selectable: false,
          localities: [
            IraqLocality(
              id: 'hai_center',
              nameAr: 'مركز القضاء',
              selectable: false,
            ),
            IraqLocality(
              id: 'hai_muwaffaqiya',
              nameAr: 'ناحية الموفقية',
              selectable: false,
            ),
            IraqLocality(
              id: 'hai_bashair',
              nameAr: 'ناحية البشائر',
              selectable: false,
            ),
            IraqLocality(
              id: 'hai_rural',
              nameAr: 'أرياف الحي',
              selectable: false,
            ),
          ],
        ),
        IraqDistrict(
          id: 'badra',
          nameAr: 'بدرة',
          selectable: false,
          localities: [
            IraqLocality(
              id: 'badra_center',
              nameAr: 'مركز القضاء',
              selectable: false,
            ),
            IraqLocality(
              id: 'badra_jassan',
              nameAr: 'ناحية جصان',
              selectable: false,
            ),
            IraqLocality(
              id: 'badra_zurbatiya',
              nameAr: 'ناحية زرباطية',
              selectable: false,
            ),
            IraqLocality(
              id: 'badra_rural',
              nameAr: 'أرياف بدرة',
              selectable: false,
            ),
          ],
        ),
      ],
    ),
  ];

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
