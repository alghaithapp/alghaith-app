import 'package:flutter/material.dart';

import '../core/data/iraq_admin_areas.dart';
import '../core/data/iraq_admin_areas_catalog.dart';

class IraqAdminAreaSelection {
  final String governorateId;
  final String governorateNameAr;
  final String districtId;
  final String districtNameAr;
  final String localityId;
  final String localityNameAr;

  const IraqAdminAreaSelection({
    required this.governorateId,
    required this.governorateNameAr,
    required this.districtId,
    required this.districtNameAr,
    required this.localityId,
    required this.localityNameAr,
  });

  String get areaLabel => IraqAdminAreas.formatWorkArea(
        districtNameAr: districtNameAr,
        localityNameAr: localityNameAr,
      );
}

/// قائمة محافظة / قضاء / ناحية مع تعطيل غير المتاح (قريباً).
class IraqAdminAreaPicker extends StatelessWidget {
  final String? governorateId;
  final String? districtId;
  final String? localityId;
  final ValueChanged<String?> onGovernorateChanged;
  final ValueChanged<String?> onDistrictChanged;
  final ValueChanged<String?> onLocalityChanged;
  final bool showHeading;
  final String heading;
  final String helperText;

  const IraqAdminAreaPicker({
    super.key,
    required this.governorateId,
    required this.districtId,
    required this.localityId,
    required this.onGovernorateChanged,
    required this.onDistrictChanged,
    required this.onLocalityChanged,
    this.showHeading = true,
    this.heading = 'منطقة التواجد',
    this.helperText = '',
  });

  static IraqAdminAreaSelection? resolve({
    String? governorateId,
    String? districtId,
    String? localityId,
  }) {
    final gov = IraqAdminAreas.governorateById(governorateId);
    if (gov == null) return null;
    final district = IraqAdminAreas.districtById(gov, districtId);
    if (district == null || !district.selectable) return null;
    final locality = IraqAdminAreas.localityById(district, localityId);
    if (locality == null || !locality.selectable) return null;
    return IraqAdminAreaSelection(
      governorateId: gov.id,
      governorateNameAr: gov.nameAr,
      districtId: district.id,
      districtNameAr: district.nameAr,
      localityId: locality.id,
      localityNameAr: locality.nameAr,
    );
  }

  static ({String? governorateId, String? districtId, String? localityId})
      idsFromNames({
    String? governorate,
    String? district,
    String? locality,
  }) {
    final gov = IraqAdminAreas.governorateByName(governorate);
    if (gov == null) {
      return (governorateId: null, districtId: null, localityId: null);
    }
    final dist = IraqAdminAreas.districtById(gov, district);
    final loc =
        dist == null ? null : IraqAdminAreas.localityById(dist, locality);
    return (
      governorateId: gov.id,
      districtId: dist?.id,
      localityId: loc?.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: IraqAdminAreasCatalog.revision,
      builder: (context, _, __) => _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final gov = IraqAdminAreas.governorateById(governorateId);
    final district =
        gov == null ? null : IraqAdminAreas.districtById(gov, districtId);
    final districts = gov?.districts ?? const <IraqDistrict>[];
    final localities = district?.localities ?? const <IraqLocality>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeading) ...[
          Text(
            heading,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              fontSize: 16,
              color: Color(0xFF4FA01A),
            ),
          ),
          if (helperText.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              helperText,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF667085),
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 10),
        ],
        _IraqAdminDropdown(
          label: 'المحافظة',
          value: governorateId,
          items: IraqAdminAreas.governorates
              .map(
                (g) => _IraqAdminDropdownItem(
                  id: g.id,
                  nameAr: g.nameAr,
                ),
              )
              .toList(),
          onChanged: onGovernorateChanged,
        ),
        _IraqAdminDropdown(
          label: 'القضاء',
          value: districtId,
          enabled: governorateId != null,
          items: districts
              .map(
                (d) => _IraqAdminDropdownItem(
                  id: d.id,
                  nameAr: d.nameAr,
                  selectable: d.selectable,
                ),
              )
              .toList(),
          onChanged: onDistrictChanged,
        ),
        _IraqAdminDropdown(
          label: 'المنطقة',
          value: localityId,
          enabled: districtId != null,
          items: localities
              .map(
                (l) => _IraqAdminDropdownItem(
                  id: l.id,
                  nameAr: l.nameAr,
                  selectable: l.selectable,
                ),
              )
              .toList(),
          onChanged: onLocalityChanged,
        ),
      ],
    );
  }
}

class _IraqAdminDropdownItem {
  final String id;
  final String nameAr;
  final bool selectable;

  const _IraqAdminDropdownItem({
    required this.id,
    required this.nameAr,
    this.selectable = true,
  });
}

class _IraqAdminDropdown extends StatelessWidget {
  final String label;
  final String? value;
  final List<_IraqAdminDropdownItem> items;
  final ValueChanged<String?> onChanged;
  final bool enabled;

  const _IraqAdminDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = items.any((item) => item.id == value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        value: hasValue ? value : null,
        items: items
            .map(
              (item) => DropdownMenuItem<String>(
                value: item.id,
                enabled: item.selectable,
                child: Text(
                  item.selectable ? item.nameAr : '${item.nameAr} (قريباً)',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    color: item.selectable ? null : const Color(0xFF9CA3AF),
                  ),
                ),
              ),
            )
            .toList(),
        onChanged: enabled ? onChanged : null,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(fontFamily: 'Cairo'),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}
