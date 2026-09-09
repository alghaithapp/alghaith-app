import '../../../core/network/api_client.dart';
import '../models/taxi_favorite_place.dart';

class TaxiFavoritesService {
  static const _basePath = '/db/taxi/favorite-places';

  /// معالم الكتالوج العامة — ليست عناوين شخصية للمستخدم.
  static bool _isCatalogDefaultId(String id) {
    final key = id.trim();
    if (key.isEmpty) return false;
    return key.startsWith('default_') || key.startsWith('d_');
  }

  static List<TaxiFavoritePlace> _parseUserPlaces(dynamic result) {
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => TaxiFavoritePlace.fromMap(Map<String, dynamic>.from(item)))
        .where(
          (place) =>
              place.address.isNotEmpty &&
              place.lat != 0 &&
              place.lng != 0 &&
              !_isCatalogDefaultId(place.id),
        )
        .toList();
  }

  static Future<List<TaxiFavoritePlace>> loadPlaces() async {
    final result = await ApiClient.instance.get(_basePath);
    return _parseUserPlaces(result);
  }

  static Future<List<TaxiFavoritePlace>> savePlace(TaxiFavoritePlace place) async {
    final result = await ApiClient.instance.put(
      _basePath,
      body: place.toJson(),
    );
    return _parseUserPlaces(result);
  }

  static Future<List<TaxiFavoritePlace>> deletePlace(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return const [];
    final result = await ApiClient.instance.delete('$_basePath/$trimmed');
    return _parseUserPlaces(result);
  }
}
