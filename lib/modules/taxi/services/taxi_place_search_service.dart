import 'package:latlong2/latlong.dart';

import '../../../core/data/iraq_neighborhoods.dart';
import '../../../services/app_config_service.dart';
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
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    final searchBias = bias ??
        LatLng(IraqNeighborhoods.centerLat, IraqNeighborhoods.centerLng);
    final neighborhoods =
        remoteNeighborhoods ?? AppConfigService.instance.neighborhoods;

    final localHits = IraqNeighborhoods.searchWithSources(
      trimmed,
      from: searchBias,
      maxResults: localMaxResults,
      remoteNeighborhoods: neighborhoods,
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
      ),
      from: searchBias,
    );
  }

  static List<TaxiPlaceSuggestion> mergeSuggestions({
    required List<PlaceSearchHit> localHits,
    required List<TaxiPlaceSuggestion> googleResults,
    LatLng? distanceFrom,
    int maxResults = defaultMaxResults,
  }) {
    final merged = <TaxiPlaceSuggestion>[];
    final seen = <String>{};

    for (final hit in localHits) {
      final key = hit.place.name.trim().toLowerCase();
      if (key.isEmpty || !seen.add(key)) continue;
      final km = distanceFrom != null ? hit.place.distanceKm(distanceFrom) : null;
      merged.add(
        TaxiPlaceSuggestion(
          displayName: hit.place.name,
          latLng: hit.place.latlng,
          source: hit.source,
          distanceKm: km != null && km.isFinite && km >= 0 ? km : null,
        ),
      );
    }

    for (final item in googleResults) {
      final key = item.displayName.trim().toLowerCase();
      if (key.isEmpty || !seen.add(key)) continue;
      merged.add(item);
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
