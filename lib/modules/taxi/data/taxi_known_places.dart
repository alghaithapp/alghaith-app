import '../../../core/data/taxi_catalog.dart';
import '../services/taxi_places_service.dart';
import 'taxi_service_areas.dart';

/// أماكن معروفة ضمن منطقة خدمة — تُحمّل من الباكند (quickPick).
List<TaxiPlaceSuggestion> taxiKnownPlacesForArea([String? serviceAreaId]) {
  final areaId = TaxiServiceAreas.normalizeAreaId(serviceAreaId);
  final area = TaxiServiceAreas.byId(areaId);
  return TaxiCatalog.quickPicksForArea(areaId)
      .map(
        (place) => TaxiPlaceSuggestion(
          displayName: place.name,
          subtitle: place.subtitle ?? area.nameAr,
          latLng: place.latlng,
          source: 'extra',
          serviceAreaId: areaId,
        ),
      )
      .toList(growable: false);
}
