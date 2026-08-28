import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'iraq_admin_area_models.dart';
import 'iraq_admin_areas_fallback.dart';

/// شجرة التقسيم الإداري — تُحمّل من الباكند مع fallback محلي.
class IraqAdminAreasCatalog {
  IraqAdminAreasCatalog._();

  static final ValueNotifier<int> revision = ValueNotifier(0);

  static List<IraqGovernorateOption> _governorates = kIraqAdminAreasFallback;

  static List<IraqGovernorateOption> get governorates => _governorates;

  static Future<void> hydrateFromAsset() async {
    try {
      final raw =
          await rootBundle.loadString('assets/config/iraq_admin_areas.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        hydrateFromRemote(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // fallback صامت
    }
  }

  static void hydrateFromRemote(Map<String, dynamic> config) {
    final raw = config['governorates'];
    if (raw is! List || raw.isEmpty) return;

    final parsed = <IraqGovernorateOption>[];
    for (final govRaw in raw) {
      if (govRaw is! Map) continue;
      final districtsRaw = govRaw['districts'];
      if (districtsRaw is! List) continue;

      final districts = <IraqDistrict>[];
      for (final distRaw in districtsRaw) {
        if (distRaw is! Map) continue;
        final localitiesRaw = distRaw['localities'];
        if (localitiesRaw is! List) continue;

        final localities = localitiesRaw
            .whereType<Map>()
            .map(
              (loc) => IraqLocality(
                id: _s(loc['id'], ''),
                nameAr: _s(loc['nameAr'], ''),
                selectable: loc['selectable'] != false,
              ),
            )
            .where((l) => l.id.isNotEmpty && l.nameAr.isNotEmpty)
            .toList(growable: false);

        if (localities.isEmpty) continue;
        districts.add(
          IraqDistrict(
            id: _s(distRaw['id'], ''),
            nameAr: _s(distRaw['nameAr'], ''),
            selectable: distRaw['selectable'] != false,
            localities: localities,
          ),
        );
      }

      if (districts.isEmpty) continue;
      parsed.add(
        IraqGovernorateOption(
          id: _s(govRaw['id'], ''),
          nameAr: _s(govRaw['nameAr'], ''),
          districts: districts,
        ),
      );
    }

    if (parsed.isNotEmpty) {
      _governorates = parsed;
      revision.value++;
    }
  }

  static String _s(Object? value, String fallback) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }
}
