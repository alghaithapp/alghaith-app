import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import 'taxi_service_area.dart';
import 'place_models.dart';

/// كتالوج أماكن التكسي — يُحمّل من الباكند مع fallback محلي.
class TaxiCatalog {
  TaxiCatalog._();

  static final ValueNotifier<int> revision = ValueNotifier(0);

  static List<SuwayraPlace> _places = const [];
  static List<TaxiServiceArea> _serviceAreas = const [
    TaxiServiceArea(
      id: 'suwayra',
      nameAr: 'الصويرة',
      governorateNameAr: 'واسط',
      centerLat: 32.9256,
      centerLng: 44.7766,
    ),
  ];

  static List<SuwayraPlace> get places => _places;
  static List<TaxiServiceArea> get serviceAreas => _serviceAreas;

  static Future<void> hydrateFromAsset() async {
    try {
      final raw = await rootBundle.loadString('assets/config/taxi_catalog.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        hydrateFromRemote(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // fallback صامت
    }
  }

  static void hydrateFromRemote(Map<String, dynamic> config) {
    final areasRaw = config['serviceAreas'];
    if (areasRaw is List && areasRaw.isNotEmpty) {
      _serviceAreas = areasRaw
          .whereType<Map>()
          .map(
            (item) => TaxiServiceArea(
              id: _s(item['id'], 'suwayra'),
              nameAr: _s(item['nameAr'], 'الصويرة'),
              governorateNameAr: _s(item['governorateNameAr'], 'واسط'),
              centerLat: _d(item['centerLat'], 32.9256),
              centerLng: _d(item['centerLng'], 44.7766),
            ),
          )
          .where((a) => a.id.isNotEmpty)
          .toList(growable: false);
      if (_serviceAreas.isEmpty) {
        _serviceAreas = const [
          TaxiServiceArea(
            id: 'suwayra',
            nameAr: 'الصويرة',
            governorateNameAr: 'واسط',
            centerLat: 32.9256,
            centerLng: 44.7766,
          ),
        ];
      }
    }

    final rawPlaces = config['places'];
    if (rawPlaces is! List) return;

    final parsed = <SuwayraPlace>[];
    final seen = <String>{};
    for (final item in rawPlaces) {
      if (item is! Map) continue;
      final place = _placeFromJson(item);
      if (place == null || !place.enabled) continue;
      final key = place.name.trim().toLowerCase();
      if (key.isEmpty || !seen.add(key)) continue;
      parsed.add(place);
    }
    if (parsed.isNotEmpty) {
      _places = parsed;
      revision.value++;
    }
  }

  static List<SuwayraPlace> quickPicksForArea(String areaId) {
    final id = _normalizeAreaId(areaId);
    return _places
        .where((p) => p.quickPick && _normalizeAreaId(p.serviceAreaId) == id)
        .toList(growable: false);
  }

  static List<PlaceSearchHit> search(
    String query, {
    LatLng? from,
    int maxResults = 8,
    String serviceAreaId = 'suwayra',
  }) {
    final q = query.trim();
    if (q.isEmpty) return [];
    final areaId = _normalizeAreaId(serviceAreaId);

    final indexed = <PlaceSearchHit>[];
    for (final place in _places) {
      if (_normalizeAreaId(place.serviceAreaId) != areaId) continue;
      indexed.add(PlaceSearchHit(place: place, source: 'server'));
    }

    final nq = normalizeArabic(q);
    final words = nq.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return [];

    final scored = <({PlaceSearchHit hit, int score, double distanceKm})>[];
    for (final hit in indexed) {
      final place = hit.place;
      final name = normalizeArabic(place.name);
      var score = 0;

      if (name.startsWith(nq)) {
        score += 100;
      } else if (name.contains(nq)) {
        score += 60;
      } else {
        var matchCount = 0;
        for (final word in words) {
          if (name.contains(word)) matchCount++;
        }
        if (matchCount == 0) continue;
        score += matchCount * 25;
      }

      final dist = from != null ? place.distanceKm(from) : 0.0;
      scored.add((hit: hit, score: score, distanceKm: dist));
    }

    int byRelevance(
      ({PlaceSearchHit hit, int score, double distanceKm}) a,
      ({PlaceSearchHit hit, int score, double distanceKm}) b,
    ) {
      final cmp = b.score.compareTo(a.score);
      if (cmp != 0) return cmp;
      return a.distanceKm.compareTo(b.distanceKm);
    }

    // الأماكن القريبة أولاً؛ البعيدة تأتي بعدها فقط لملء النتائج.
    final near = scored.where((s) => s.distanceKm <= maxNearKm).toList()
      ..sort(byRelevance);
    final far = scored.where((s) => s.distanceKm > maxNearKm).toList()
      ..sort(byRelevance);

    return [...near, ...far].take(maxResults).map((s) => s.hit).toList();
  }

  /// أبعد مسافة (كم) تُعدّ قريبة من مركز البحث ويُعطى أصحابها الأولوية.
  static const double maxNearKm = 25;

  /// توحيد الحروف العربية والحالة لمقارنة البحث.
  static String normalizeArabic(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[ً-ْـ]'), '')
        .replaceAll(RegExp(r'[إأآٱ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static SuwayraPlace? _placeFromJson(Map<dynamic, dynamic> item) {
    final name = _s(item['name'] ?? item['titleAr'], '');
    final lat = _d(item['latitude'] ?? item['lat'], double.nan);
    final lng = _d(item['longitude'] ?? item['lng'], double.nan);
    if (name.isEmpty || !lat.isFinite || !lng.isFinite) return null;
    return SuwayraPlace(
      name: name,
      latitude: lat,
      longitude: lng,
      serviceAreaId: _normalizeAreaId(item['serviceAreaId'] ?? item['service_area_id']),
      kind: _s(item['kind'], 'poi'),
      quickPick: item['quickPick'] == true,
      enabled: item['enabled'] != false,
      subtitle: item['subtitle']?.toString(),
    );
  }

  static String _normalizeAreaId(Object? raw) {
    final key = (raw ?? '').toString().trim();
    if (key.isEmpty) return 'suwayra';
    if (key == 'الصويرة' || key == 'suwayra') return 'suwayra';
    return key;
  }

  static String _s(Object? value, String fallback) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  static double _d(Object? value, double fallback) {
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value.trim()) ?? fallback;
    return fallback;
  }
}
