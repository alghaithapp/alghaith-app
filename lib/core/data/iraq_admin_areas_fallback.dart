import 'iraq_admin_area_models.dart';

/// Fallback when remote config is unavailable (Wasit → Suwayra branch).
const List<IraqGovernorateOption> kIraqAdminAreasFallback = [
  IraqGovernorateOption(
    id: 'wasit',
    nameAr: 'واسط',
    districts: [
      IraqDistrict(
        id: 'suwayra',
        nameAr: 'الصويرة',
        selectable: true,
        localities: [
          IraqLocality(id: 'suwayra_center', nameAr: 'الصويرة'),
          IraqLocality(id: 'suwayra_mazraa', nameAr: 'المزرعة'),
          IraqLocality(id: 'suwayra_tanmiya', nameAr: 'التنمية'),
        ],
      ),
    ],
  ),
];
