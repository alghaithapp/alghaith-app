import '../storage/remote_config_cache.dart';
import 'iraq_admin_areas_catalog.dart';
import 'taxi_catalog.dart';

/// تهيئة كتالوجات التطبيق من الأصول المحلية ثم الكاش.
class AppCatalogs {
  AppCatalogs._();

  static Future<void> bootstrap() async {
    await TaxiCatalog.hydrateFromAsset();
    await IraqAdminAreasCatalog.hydrateFromAsset();

    final cachedNeighborhoods = await RemoteConfigCache.readNeighborhoods();
    if (cachedNeighborhoods != null && cachedNeighborhoods.isNotEmpty) {
      TaxiCatalog.hydrateFromRemote(cachedNeighborhoods);
    }

    final cachedAdminAreas = await RemoteConfigCache.readIraqAdminAreas();
    if (cachedAdminAreas != null && cachedAdminAreas.isNotEmpty) {
      IraqAdminAreasCatalog.hydrateFromRemote(cachedAdminAreas);
    }
  }

  static void applyRemoteConfigs({
    Map<String, dynamic>? neighborhoods,
    Map<String, dynamic>? iraqAdminAreas,
  }) {
    if (neighborhoods != null && neighborhoods.isNotEmpty) {
      TaxiCatalog.hydrateFromRemote(neighborhoods);
      RemoteConfigCache.writeNeighborhoods(neighborhoods);
    }
    if (iraqAdminAreas != null && iraqAdminAreas.isNotEmpty) {
      IraqAdminAreasCatalog.hydrateFromRemote(iraqAdminAreas);
      RemoteConfigCache.writeIraqAdminAreas(iraqAdminAreas);
    }
  }
}
