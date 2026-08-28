import 'package:latlong2/latlong.dart';

import '../../../core/data/place_models.dart';
import '../../../core/data/taxi_catalog.dart';
import '../data/taxi_service_areas.dart';
import '../utils/taxi_distance_calculator.dart';
import 'taxi_places_service.dart';

/// نتيجة حل اقتراح إلى عنوان وإحداثيات.
class ResolvedTaxiPlace {
  final String address;
  final LatLng? coord;

  const ResolvedTaxiPlace({
    required this.address,
    this.coord,
  });
}

/// بحث موحّد: محلي + سحابي + Google.
class TaxiPlaceSearchService {
  static const int defaultLocalMaxResults = 10;
  static const int defaultMaxResults = 20;
  static const int googleMinQueryLength = 2;

  static Future<List<TaxiPlaceSuggestion>> search({
    required String query,
    LatLng? bias,
    Map<String, dynamic>? remoteNeighborhoods,
    int localMaxResults = defaultLocalMaxResults,
    int maxResults = defaultMaxResults,
    String? serviceAreaId,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final area = TaxiServiceAreas.byId(
      serviceAreaId ?? TaxiServiceAreas.defaultAreaId,
    );
    final searchBias = bias ?? LatLng(area.centerLat, area.centerLng);

    final localHits = TaxiCatalog.search(
      trimmed,
      from: searchBias,
      maxResults: localMaxResults,
      serviceAreaId: area.id,
    );

    final googleResults = trimmed.length >= googleMinQueryLength
        ? await TaxiPlacesService.autocomplete(trimmed, bias: searchBias)
        : <TaxiPlaceSuggestion>[];

    return attachDistances(
      mergeSuggestions(
        localHits: localHits,
        googleResults: googleResults,
        distanceFrom: searchBias,
        maxResults: maxResults,
        serviceAreaId: area.id,
      ),
      from: searchBias,
    );
  }

  static List<TaxiPlaceSuggestion> mergeSuggestions({
    required List<PlaceSearchHit> localHits,
    required List<TaxiPlaceSuggestion> googleResults,
    LatLng? distanceFrom,
    int maxResults = defaultMaxResults,
    String? serviceAreaId,
  }) {
    final areaId = TaxiServiceAreas.normalizeAreaId(serviceAreaId);
    final merged = <TaxiPlaceSuggestion>[];
    final seen = <String>{};

    for (final hit in localHits) {
      final key = hit.place.name.trim().toLowerCase();
      if (key.isEmpty || !seen.add(key)) continue;
      final km = distanceFrom != null ? hit.place.distanceKm(distanceFrom) : null;
      merged.add(
        TaxiPlaceSuggestion(
          displayName: hit.place.name,
          subtitle: TaxiServiceAreas.byId(hit.place.serviceAreaId).nameAr,
          latLng: hit.place.latlng,
          source: hit.source,
          distanceKm: km != null && km.isFinite && km >= 0 ? km : null,
          serviceAreaId: hit.place.serviceAreaId,
        ),
      );
    }

    for (final item in googleResults) {
      final key = item.displayName.trim().toLowerCase();
      if (key.isEmpty || !seen.add(key)) continue;
      merged.add(
        item.copyWith(serviceAreaId: item.serviceAreaId ?? areaId),
      );
    }

    return merged.take(maxResults).toList();
  }

  /// يملأ المسافة لأي اقتراح له إحداثيات ولم تُحسب مسافته بعد.
  static List<TaxiPlaceSuggestion> attachDistances(
    List<TaxiPlaceSuggestion> items, {
    required LatLng from,
  }) {
    return items.map((item) {
      if (item.distanceKm != null) return item;
      final ll = item.latLng;
      if (ll == null) return item;
      final km = TaxiDistanceCalculator.calculateDistance(
        from.latitude,
        from.longitude,
        ll.latitude,
        ll.longitude,
      );
      if (!km.isFinite || km < 0) return item;
      return item.copyWith(distanceKm: km);
    }).toList();
  }

  static Future<ResolvedTaxiPlace> resolve(TaxiPlaceSuggestion suggestion) async {
    LatLng? coord = suggestion.latLng;
    var address = suggestion.displayName;

    if (coord == null &&
        suggestion.googlePlaceId != null &&
        suggestion.googlePlaceId!.isNotEmpty) {
      final details =
          await TaxiPlacesService.placeDetails(suggestion.googlePlaceId!);
      if (details != null) {
        coord = details.latLng;
        address = details.displayName;
      }
    }

    return ResolvedTaxiPlace(address: address, coord: coord);
  }
}
