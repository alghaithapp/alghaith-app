import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/storage/app_state_policy.dart';
import '../../core/utils/phone_utils.dart';
import '../../models/app_models.dart';
import '../../models/home_category_platform_override.dart';
import '../../modules/taxi/models/taxi_request.dart';
import '../models/account_snapshot.dart';

/// الوصول إلى قاعدة البيانات عبر Railway فقط — لا اتصال مباشر بـ Supabase من التطبيق.
class DatabaseRepository {
  DatabaseRepository._();

  static final DatabaseRepository instance = DatabaseRepository._();

  String _phone(String phone) => PhoneUtils.normalize(phone);

  Future<Map<String, dynamic>?> loadAppUser(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/app-user',
      queryParameters: {'phone': _phone(phone)},
    );
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  Future<Map<String, dynamic>?> loadMerchantProfile(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/merchant-profile',
      queryParameters: {'phone': _phone(phone)},
    );
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  Future<List<Map<String, dynamic>>> loadMerchantProducts(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/merchant-products',
      queryParameters: {'phone': _phone(phone)},
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>?> loadUserState(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/user-state',
      queryParameters: {'phone': _phone(phone)},
    );
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  Future<List<Map<String, dynamic>>> loadProfessionalProfiles({
    String? professionId,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/professionals',
      queryParameters: {
        if (professionId != null && professionId.trim().isNotEmpty)
          'professionId': professionId.trim(),
      },
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadShoppingStores({
    String? subCategoryId,
    bool compact = true,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/shopping-stores',
      authenticated: false,
      queryParameters: {
        if (subCategoryId != null && subCategoryId.trim().isNotEmpty)
          'subCategoryId': subCategoryId.trim(),
        if (compact) 'compact': '1',
      },
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  /// قسم من هايبر ماركت الغيث (food_items أو home_goods) بفئاته وعروضه ومخزونه في طلب واحد.
  Future<Map<String, dynamic>?> loadGroceryMarket({String department = 'food_items'}) async {
    final result = await ApiClient.instance.get(
      '/db/grocery-market',
      queryParameters: {'department': department},
      authenticated: false,
    );
    if (result is! Map) return null;
    return Map<String, dynamic>.from(result);
  }

  Future<bool> loadGroceryMarketVisibility() async {
    final result = await ApiClient.instance.get(
      '/db/grocery-market',
      queryParameters: {'visibility': '1'},
      authenticated: false,
    );
    if (result is Map && result['visible'] is bool) {
      return result['visible'] as bool;
    }

    // توافق مع الخوادم التي لم تتلق تحديث واجهة التحقق بعد.
    bool hasImage(dynamic department) {
      if (department is! Map || department['products'] is! List) return false;
      return (department['products'] as List).whereType<Map>().any((product) =>
          ['image_url', 'image', 'image_base64'].any((key) =>
              (product[key]?.toString().trim() ?? '').isNotEmpty));
    }

    if (hasImage(result)) return true;
    return hasImage(await loadGroceryMarket(department: 'home_goods'));
  }

  Future<List<Map<String, dynamic>>> loadRestaurantStores({
    String? subCategoryId,
    bool compact = true,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/restaurant-stores',
      authenticated: false,
      queryParameters: {
        if (subCategoryId != null && subCategoryId.trim().isNotEmpty)
          'subCategoryId': subCategoryId.trim(),
        if (compact) 'compact': '1',
      },
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadServiceStores({
    required String serviceId,
    String? productCategory,
    String? subCategoryId,
    String? marketplaceCategory,
    bool compact = true,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/service-stores',
      authenticated: false,
      queryParameters: {
        'serviceId': serviceId.trim(),
        if (productCategory != null && productCategory.trim().isNotEmpty)
          'productCategory': productCategory.trim(),
        if (subCategoryId != null && subCategoryId.trim().isNotEmpty)
          'subCategoryId': subCategoryId.trim(),
        if (marketplaceCategory != null &&
            marketplaceCategory.trim().isNotEmpty)
          'marketplaceCategory': marketplaceCategory.trim(),
        if (compact) 'compact': '1',
      },
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadStoreProducts({
    required String merchantPhone,
    String? productCategory,
    String? subCategoryId,
    String? marketplaceCategory,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/store-products',
      authenticated: false,
      queryParameters: {
        'merchantPhone': _phone(merchantPhone),
        if (productCategory != null && productCategory.trim().isNotEmpty)
          'productCategory': productCategory.trim(),
        if (subCategoryId != null && subCategoryId.trim().isNotEmpty)
          'subCategoryId': subCategoryId.trim(),
        if (marketplaceCategory != null &&
            marketplaceCategory.trim().isNotEmpty)
          'marketplaceCategory': marketplaceCategory.trim(),
      },
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadOffersCatalog() async {
    final result = await ApiClient.instance.get('/db/offer-catalog-products');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> loadMarketplaceStats() async {
    final result = await ApiClient.instance.get('/db/marketplace-stats');
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<Map<String, dynamic>> validatePromoCode({
    required String code,
    required int subtotalIqd,
  }) async {
    final result = await ApiClient.instance.post(
      '/db/validate-promo',
      body: {
        'code': code.trim(),
        'subtotalIqd': subtotalIqd,
      },
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {'valid': false, 'messageAr': 'تعذر التحقق من كود الخصم.'};
  }

  Future<List<Map<String, dynamic>>> loadCatalog({
    String? category,
    String? subCategoryId,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/catalog-products',
      queryParameters: {
        if (category != null && category.trim().isNotEmpty)
          'category': category.trim(),
        if (subCategoryId != null && subCategoryId.trim().isNotEmpty)
          'subCategoryId': subCategoryId.trim(),
      },
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<ActiveOrder>> loadMerchantIncomingOrders(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/merchant-incoming-orders',
      queryParameters: {'phone': _phone(phone)},
    );
    if (result is! List) return const [];
    final orders = <ActiveOrder>[];
    for (final item in result) {
      try {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final rawPayload = map['order_payload'] ?? map['orderPayload'];
        Map<String, dynamic> orderMap;
        if (rawPayload is Map) {
          orderMap = Map<String, dynamic>.from(rawPayload);
        } else {
          continue;
        }
        orderMap['id'] ??= map['id']?.toString();
        orderMap['statusKey'] ??=
            map['status_key']?.toString() ?? orderMap['status_key']?.toString();
        orderMap['merchantPhone'] ??= map['merchant_phone']?.toString() ??
            orderMap['merchantPhone']?.toString();
        final id = orderMap['id']?.toString().trim() ?? '';
        if (id.isEmpty) continue;
        orders.add(ActiveOrder.fromMap(orderMap));
      } catch (error) {
        debugPrint('PARSE_MERCHANT_ORDER_ERROR: $error');
      }
    }
    return orders;
  }

  Future<void> updateIncomingOrderStatus(
    String merchantPhone,
    String orderId, {
    required String statusKey,
    required String statusAr,
    required String statusEn,
    String? noteAr,
    String? noteEn,
    String? deliveryStatusKey,
    String? deliveryStatusAr,
    String? deliveryStatusEn,
    List<Map<String, dynamic>>? lineItems,
    int? price,
    int? itemsCount,
    String? itemsNameAr,
    String? itemsNameEn,
    int? originalPrice,
    int? itemsSubtotalIqd,
    int? deliveryFeeIqd,
    int? promoDiscountIqd,
    String? merchantDecisionAt,
    bool? isPriceLocked,
  }) async {
    await ApiClient.instance.put('/db/incoming-order-status', body: {
      'phone': _phone(merchantPhone),
      'orderId': orderId,
      'statusKey': statusKey,
      'statusAr': statusAr,
      'statusEn': statusEn,
      if (noteAr != null) 'noteAr': noteAr,
      if (noteEn != null) 'noteEn': noteEn,
      if (deliveryStatusKey != null) 'deliveryStatusKey': deliveryStatusKey,
      if (deliveryStatusAr != null) 'deliveryStatusAr': deliveryStatusAr,
      if (deliveryStatusEn != null) 'deliveryStatusEn': deliveryStatusEn,
      if (lineItems != null) 'lineItems': lineItems,
      if (price != null) 'price': price,
      if (itemsCount != null) 'itemsCount': itemsCount,
      if (itemsNameAr != null) 'itemsNameAr': itemsNameAr,
      if (itemsNameEn != null) 'itemsNameEn': itemsNameEn,
      if (originalPrice != null) 'originalPrice': originalPrice,
      if (itemsSubtotalIqd != null) 'itemsSubtotalIqd': itemsSubtotalIqd,
      if (deliveryFeeIqd != null) 'deliveryFeeIqd': deliveryFeeIqd,
      if (promoDiscountIqd != null) 'promoDiscountIqd': promoDiscountIqd,
      if (merchantDecisionAt != null) 'merchantDecisionAt': merchantDecisionAt,
      if (isPriceLocked != null) 'isPriceLocked': isPriceLocked,
    });
  }

  List<ActiveOrder> _mapOrderRows(dynamic result) {
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => ActiveOrder.fromMap(
              Map<String, dynamic>.from(item['order_payload'] as Map),
            ))
        .toList();
  }

  Future<List<ActiveOrder>> loadDeliveryPool(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/delivery-pool',
      queryParameters: {'phone': _phone(phone)},
    );
    return _mapOrderRows(result);
  }

  Future<List<ActiveOrder>> loadCourierOrders(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/courier-orders',
      queryParameters: {'phone': _phone(phone)},
    );
    return _mapOrderRows(result);
  }

  Future<void> acceptDeliveryOrder(
    String courierPhone,
    String orderId, {
    String? courierName,
  }) async {
    await ApiClient.instance.put('/db/delivery-order/accept', body: {
      'phone': _phone(courierPhone),
      'orderId': orderId,
      if (courierName != null && courierName.trim().isNotEmpty)
        'courierName': courierName.trim(),
    });
  }

  Future<void> updateDeliveryOrderStatus(
    String courierPhone,
    String orderId, {
    required String deliveryStatusKey,
    String? deliveryStatusAr,
    String? deliveryStatusEn,
  }) async {
    await ApiClient.instance.put('/db/delivery-order/status', body: {
      'phone': _phone(courierPhone),
      'orderId': orderId,
      'deliveryStatusKey': deliveryStatusKey,
      if (deliveryStatusAr != null) 'deliveryStatusAr': deliveryStatusAr,
      if (deliveryStatusEn != null) 'deliveryStatusEn': deliveryStatusEn,
    });
  }

  Future<void> rejectDeliveryOrder(String courierPhone, String orderId) async {
    await ApiClient.instance.put('/db/delivery-order/reject', body: {
      'phone': _phone(courierPhone),
      'orderId': orderId,
    });
  }

  Future<void> cancelAssignedDeliveryOrder(
    String courierPhone,
    String orderId, {
    required String reason,
  }) async {
    await ApiClient.instance.put('/db/delivery-order/cancel', body: {
      'phone': _phone(courierPhone),
      'orderId': orderId,
      'reason': reason,
    });
  }

  Future<void> updateCourierLiveLocation(
    String phone,
    double lat,
    double lng,
  ) async {
    await ApiClient.instance.post('/db/courier-location', body: {
      'phone': _phone(phone),
      'lat': lat,
      'lng': lng,
    });
  }

  /// رمز الخطأ حين يردّ الخادم بأنه أجّل الحفظ — التوكن لم يُحفظ.
  static const tokenSaveDeferredCode = 'DEVICE_TOKEN_DEFERRED';

  /// يعود بلا خطأ فقط إذا أكد الخادم الحفظ.
  Future<void> saveDeviceToken({
    required String phone,
    required String token,
    required String platform,
  }) async {
    final result = await ApiClient.instance.put('/db/device-token', body: {
      'phone': _phone(phone),
      'token': token,
      'platform': platform,
    });
    if (result is Map && result['deferred'] == true) {
      throw ApiException(
        'Device token save deferred by server.',
        code: tokenSaveDeferredCode,
      );
    }
  }

  Future<void> deleteDeviceToken({
    required String phone,
    required String token,
  }) async {
    await ApiClient.instance.delete(
      '/db/device-token',
      queryParameters: {
        'phone': _phone(phone),
        'token': token,
      },
    );
  }

  Future<Map<String, dynamic>> getDeviceTokenStatus(
      {required String phone}) async {
    final result = await ApiClient.instance.get(
      '/db/device-token/status',
      queryParameters: {'phone': _phone(phone)},
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {'hasToken': false, 'count': 0};
  }

  Future<void> markPushInboxOpened({required String phone}) async {
    await ApiClient.instance.put('/db/push-inbox/opened', body: {
      'phone': _phone(phone),
    });
  }

  Future<List<Map<String, dynamic>>> loadUserNotifications({
    required String phone,
    String? since,
    int limit = 50,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/user-notifications',
      queryParameters: {
        'phone': _phone(phone),
        if (since != null && since.trim().isNotEmpty) 'since': since.trim(),
        'limit': '$limit',
      },
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> markUserNotificationsRead({
    required String phone,
    List<String>? ids,
  }) async {
    await ApiClient.instance.put('/db/user-notifications/read', body: {
      'phone': _phone(phone),
      if (ids != null) 'ids': ids,
    });
  }

  /// تحميل بيانات المستخدم من السيرفر.
  /// عند فتح دور الزبون يمكن تخطي ملفات التاجر/المندوب/المنتجات حتى التحويل للدور.
  Future<RemoteAccountBundle> loadAccountBundle(
    String phone, {
    bool includeMerchant = true,
    bool includeDriver = true,
    bool includeCourier = true,
    bool includeMerchantProducts = true,
  }) async {
    final normalized = _phone(phone);

    Future<T> safe<T>(Future<T> request, T fallback) async {
      try {
        return await request;
      } catch (e) {
        debugPrint('loadAccountBundle safe fetch error: $e');
        return fallback;
      }
    }

    final results = await Future.wait<Object?>([
      safe(loadAppUser(normalized), null),
      safe(_loadCustomerProfile(normalized), null),
      safe(_loadCustomerAddresses(normalized), <String>[]),
      safe(_loadCustomerFavoriteIds(normalized), <String>[]),
      if (includeMerchant)
        safe(loadMerchantProfile(normalized), null)
      else
        Future<Object?>.value(null),
      if (includeDriver)
        safe(loadDriverProfile(normalized), null)
      else
        Future<Object?>.value(null),
      if (includeCourier)
        safe(_loadCourierProfile(normalized), null)
      else
        Future<Object?>.value(null),
      safe(loadUserState(normalized), null),
      safe(_loadCustomerOrders(normalized), <ActiveOrder>[]),
      if (includeMerchantProducts)
        safe(loadMerchantProducts(normalized), <Map<String, dynamic>>[])
      else
        Future<Object?>.value(<Map<String, dynamic>>[]),
    ]);

    return RemoteAccountBundle(
      appUser: results[0] as Map<String, dynamic>?,
      customerProfile: results[1] as Map<String, dynamic>?,
      addresses: results[2] as List<String>,
      favoriteIds: results[3] as List<String>,
      merchantProfile: results[4] as Map<String, dynamic>?,
      driverProfile: results[5] as Map<String, dynamic>?,
      courierProfile: results[6] as Map<String, dynamic>?,
      userState: results[7] as Map<String, dynamic>?,
      orders: results[8] as List<ActiveOrder>,
      products: results[9] as List<Map<String, dynamic>>,
    );
  }

  Future<Map<String, dynamic>?> loadDriverProfile(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/driver-profile',
      queryParameters: {'phone': phone},
    );
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  Future<Map<String, dynamic>?> _loadCourierProfile(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/courier-profile',
      queryParameters: {'phone': phone},
    );
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  Future<void> saveDriverProfile(
    String phone,
    Map<String, dynamic> profile,
  ) async {
    await ApiClient.instance.put(
      '/db/driver-profile',
      body: {
        'phone': _phone(phone),
        ...profile,
      },
    );
  }

  Future<void> saveCourierProfile(
    String phone,
    Map<String, dynamic> profile,
  ) async {
    await ApiClient.instance.put(
      '/db/courier-profile',
      body: {
        'phone': _phone(phone),
        ...profile,
      },
    );
  }

  Future<Map<String, dynamic>?> _loadCustomerProfile(String phone) async {
    final result = await ApiClient.instance
        .get('/db/customer-profile', queryParameters: {'phone': phone});
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  Future<List<String>> _loadCustomerAddresses(String phone) async {
    final result = await ApiClient.instance
        .get('/db/customer-addresses', queryParameters: {'phone': phone});
    if (result is! List) return const [];
    return result.map((e) => e.toString()).toList();
  }

  Future<List<String>> _loadCustomerFavoriteIds(String phone) async {
    final result = await ApiClient.instance
        .get('/db/customer-favorites', queryParameters: {'phone': phone});
    if (result is! List) return const [];
    return result.map((e) => e.toString()).toList();
  }

  Future<List<ActiveOrder>> _loadCustomerOrders(String phone) async {
    final result = await ApiClient.instance
        .get('/db/customer-orders', queryParameters: {'phone': phone});
    if (result is! List) return const [];
    return result
        .map((e) => ActiveOrder.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  // ── دوال مساعدة — stubs للتوافق ──

  Future<Map<String, dynamic>> loadAdminReports(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/admin/reports',
      queryParameters: {'phone': _phone(phone)},
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<Map<String, HomeCategoryPlatformOverride>>
      loadHomeCategoriesConfig() async {
    final result = await ApiClient.instance.get('/app/home-categories');
    if (result is! Map) return const {};
    final raw = result['overrides'] ?? result;
    if (raw is! Map) return const {};
    final out = <String, HomeCategoryPlatformOverride>{};
    raw.forEach((key, value) {
      final override = HomeCategoryPlatformOverride.fromDynamic(value);
      if (override != null) {
        out[key.toString()] = override;
      }
    });
    return out;
  }

  Future<Map<String, HomeCategoryPlatformOverride>> saveHomeCategoriesConfig({
    required String phone,
    required Map<String, HomeCategoryPlatformOverride> overrides,
  }) async {
    final bodyOverrides =
        overrides.map((key, value) => MapEntry(key, value.toJson()));
    final result = await ApiClient.instance.put(
      '/db/admin/home-categories',
      body: {
        'phone': _phone(phone),
        'overrides': bodyOverrides,
      },
    );
    if (result is! Map) return const {};
    final raw = result['overrides'] ?? result;
    if (raw is! Map) return const {};
    final out = <String, HomeCategoryPlatformOverride>{};
    raw.forEach((key, value) {
      final override = HomeCategoryPlatformOverride.fromDynamic(value);
      if (override != null) {
        out[key.toString()] = override;
      }
    });
    return out;
  }

  Future<List<Map<String, dynamic>>> loadRealEstateListings({
    String? subCategoryId,
    String? listingMode,
    String? neighborhood,
    int limit = 10,
    int offset = 0,
  }) async {
    final page = await loadRealEstateListingsPage(
      subCategoryId: subCategoryId,
      listingMode: listingMode,
      neighborhood: neighborhood,
      limit: limit,
      offset: offset,
    );
    return page.items;
  }

  Future<({List<Map<String, dynamic>> items, bool hasMore})>
      loadRealEstateListingsPage({
    String? subCategoryId,
    String? listingMode,
    String? neighborhood,
    int limit = 10,
    int offset = 0,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/real-estate-listings',
      queryParameters: {
        if (subCategoryId != null && subCategoryId.trim().isNotEmpty)
          'subCategoryId': subCategoryId.trim(),
        if (listingMode != null && listingMode.trim().isNotEmpty)
          'listingMode': listingMode.trim(),
        if (neighborhood != null && neighborhood.trim().isNotEmpty)
          'neighborhood': neighborhood.trim(),
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    if (result is List) {
      final items = result
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      return (items: items, hasMore: false);
    }
    if (result is Map) {
      final raw = result['items'];
      final items = raw is List
          ? raw
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      return (items: items, hasMore: result['hasMore'] == true);
    }
    return (items: <Map<String, dynamic>>[], hasMore: false);
  }

  Future<Map<String, dynamic>?> loadCustomerProfile(String phone) async =>
      _loadCustomerProfile(_phone(phone));

  Future<List<String>> loadCustomerAddresses(String phone) async =>
      _loadCustomerAddresses(_phone(phone));

  Future<List<String>> loadCustomerFavoriteIds(String phone) async =>
      _loadCustomerFavoriteIds(_phone(phone));

  Future<List<ActiveOrder>> loadCustomerOrders(String phone) async =>
      _loadCustomerOrders(_phone(phone));

  Future<void> saveAppUser(
    String phone, {
    String? fullName,
    String? role,
    String? accountType,
    String? avatarBase64,
  }) async {
    await ApiClient.instance.put(
      '/db/app-user',
      body: {
        'phone': _phone(phone),
        if (fullName != null) 'fullName': fullName,
        if (role != null) 'role': role,
        if (accountType != null) 'accountType': accountType,
        if (avatarBase64 != null) 'avatarBase64': avatarBase64,
      },
    );
  }

  Future<void> saveMerchantProfile(
    String phone,
    Map<String, dynamic> profile,
  ) async {
    await ApiClient.instance.put(
      '/db/merchant-profile',
      body: {
        'phone': _phone(phone),
        ...profile,
      },
    );
  }

  Future<List<Map<String, dynamic>>> getMerchantCouriers({
    String? status,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/merchant-couriers',
      queryParameters: {
        if (status != null && status.trim().isNotEmpty) 'status': status.trim(),
      },
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> inviteMerchantCourier(
    Map<String, dynamic> body,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/merchant-couriers/invite',
      body: body,
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    return const {};
  }

  Future<Map<String, dynamic>> setMerchantCourierStatus({
    required String courierPhone,
    required String status,
  }) async {
    final result = await ApiClient.instance.put(
      '/db/merchant-couriers/status',
      body: {
        'courierPhone': courierPhone,
        'status': status,
      },
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    return const {};
  }

  Future<List<Map<String, dynamic>>> getCourierMerchantLinks() async {
    final result = await ApiClient.instance.get('/db/courier/merchant-links');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> requestCourierMerchantLink(
    Map<String, dynamic> body,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/courier/merchant-links/request',
      body: body,
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    return const {};
  }

  Future<void> saveMerchantProduct(
    String phone,
    Map<String, dynamic> product,
  ) async {
    await ApiClient.instance.put(
      '/db/merchant-product',
      body: {
        'phone': _phone(phone),
        ...product,
      },
    );
  }

  Future<Map<String, dynamic>> saveCustomerOffer(
    Map<String, dynamic> offer,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/offers',
      body: offer,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<Map<String, dynamic>> updateCustomerOffer(
    Map<String, dynamic> offer,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/customer/offers',
      body: offer,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<List<Map<String, dynamic>>> loadMyCustomerOffers() async {
    final result = await ApiClient.instance.get('/db/customer/my-offers');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> deleteCustomerOffer(String offerId) async {
    await ApiClient.instance.delete(
      '/db/customer/offers',
      queryParameters: {'id': offerId},
    );
  }

  Future<Map<String, dynamic>> saveCustomerUsedListing(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/used',
      body: listing,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<Map<String, dynamic>> updateCustomerUsedListing(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/customer/used',
      body: listing,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<List<Map<String, dynamic>>> loadMyCustomerUsedListings() async {
    final result = await ApiClient.instance.get('/db/customer/my-used');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> deleteCustomerUsedListing(String listingId) async {
    await ApiClient.instance.delete(
      '/db/customer/used',
      queryParameters: {'id': listingId},
    );
  }

  Future<Map<String, dynamic>> saveCustomerGlobalShoppingListing(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/global-shopping',
      body: listing,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<Map<String, dynamic>> updateCustomerGlobalShoppingListing(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/customer/global-shopping',
      body: listing,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<List<Map<String, dynamic>>>
      loadMyCustomerGlobalShoppingListings() async {
    final result =
        await ApiClient.instance.get('/db/customer/my-global-shopping');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> deleteCustomerGlobalShoppingListing(String listingId) async {
    await ApiClient.instance.delete(
      '/db/customer/global-shopping',
      queryParameters: {'id': listingId},
    );
  }

  Future<Map<String, dynamic>> saveCustomerCarListing(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/cars',
      body: listing,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<Map<String, dynamic>> updateCustomerCarListing(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/customer/cars',
      body: listing,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<List<Map<String, dynamic>>> loadMyCustomerCarListings() async {
    final result = await ApiClient.instance.get('/db/customer/my-cars');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> saveCustomerShoppingProduct(
    Map<String, dynamic> product,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/shopping-products',
      body: product,
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    return const {};
  }

  Future<Map<String, dynamic>> updateCustomerShoppingProduct(
    Map<String, dynamic> product,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/customer/shopping-products',
      body: product,
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    return const {};
  }

  Future<List<Map<String, dynamic>>> loadMyCustomerShoppingProducts({
    String? subCategoryId,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/customer/my-shopping-products',
      queryParameters: {
        if (subCategoryId != null && subCategoryId.trim().isNotEmpty)
          'subCategoryId': subCategoryId.trim(),
      },
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<bool> hasMyShoppingStore() async {
    final result =
        await ApiClient.instance.get('/db/customer/has-shopping-store');
    if (result is Map) {
      return result['hasStore'] == true;
    }
    return false;
  }

  Future<bool> hasMyPrintingStore() async {
    final result =
        await ApiClient.instance.get('/db/customer/has-printing-store');
    if (result is Map) {
      return result['hasStore'] == true;
    }
    return false;
  }

  Future<void> deleteCustomerShoppingProduct(String productId) async {
    await ApiClient.instance.delete(
      '/db/customer/shopping-products',
      queryParameters: {'id': productId},
    );
  }

  Future<void> deleteCustomerCarListing(String listingId) async {
    await ApiClient.instance.delete(
      '/db/customer/cars',
      queryParameters: {'id': listingId},
    );
  }

  Future<Map<String, dynamic>> saveCustomerCarRequestListing(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/car-requests',
      body: listing,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<Map<String, dynamic>> updateCustomerCarRequestListing(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/customer/car-requests',
      body: listing,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<List<Map<String, dynamic>>> loadMyCustomerCarRequestListings() async {
    final result = await ApiClient.instance.get('/db/customer/my-car-requests');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> deleteCustomerCarRequestListing(String listingId) async {
    await ApiClient.instance.delete(
      '/db/customer/car-requests',
      queryParameters: {'id': listingId},
    );
  }

  Future<Map<String, dynamic>> saveCustomerRealEstateListing(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/real-estate',
      body: listing,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<Map<String, dynamic>> updateCustomerRealEstateListing(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/customer/real-estate',
      body: listing,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<List<Map<String, dynamic>>> loadMyCustomerRealEstateListings({
    int limit = 10,
    int offset = 0,
  }) async {
    final page = await loadMyCustomerRealEstateListingsPage(
      limit: limit,
      offset: offset,
    );
    return page.items;
  }

  Future<({List<Map<String, dynamic>> items, bool hasMore})>
      loadMyCustomerRealEstateListingsPage({
    int limit = 10,
    int offset = 0,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/customer/my-real-estate',
      queryParameters: {
        'limit': '$limit',
        'offset': '$offset',
      },
    );
    if (result is List) {
      final items = result
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      return (items: items, hasMore: false);
    }
    if (result is Map) {
      final raw = result['items'];
      final items = raw is List
          ? raw
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      return (items: items, hasMore: result['hasMore'] == true);
    }
    return (items: <Map<String, dynamic>>[], hasMore: false);
  }

  Future<bool> hasMyCustomerRealEstateListings() async {
    final result =
        await ApiClient.instance.get('/db/customer/my-real-estate/has');
    if (result is Map) return result['hasListings'] == true;
    return false;
  }

  Future<void> deleteCustomerRealEstateListing(String listingId) async {
    await ApiClient.instance.delete(
      '/db/customer/real-estate',
      queryParameters: {'id': listingId},
    );
  }

  Future<Map<String, dynamic>> saveCustomerProfessionalProfile(
    Map<String, dynamic> profile,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/professionals',
      body: profile,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<Map<String, dynamic>> updateCustomerProfessionalProfile(
    Map<String, dynamic> profile,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/customer/professionals',
      body: profile,
    );
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return const {};
  }

  Future<Map<String, dynamic>?> loadMyCustomerProfessionalProfile({
    String? professionId,
  }) async {
    final query = <String, String>{};
    final pid = professionId?.trim();
    if (pid != null && pid.isNotEmpty) {
      query['professionId'] = pid;
    }
    final result = await ApiClient.instance.get(
      '/db/customer/my-professional',
      queryParameters: query.isEmpty ? null : query,
    );
    if (result is Map && result.isNotEmpty) {
      return Map<String, dynamic>.from(result);
    }
    return null;
  }

  Future<List<Map<String, dynamic>>>
      loadMyCustomerProfessionalProfiles() async {
    final result =
        await ApiClient.instance.get('/db/customer/my-professionals');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<bool> hasMyCustomerProfessionalProfile({String? professionId}) async {
    final query = <String, String>{};
    final pid = professionId?.trim();
    if (pid != null && pid.isNotEmpty) {
      query['professionId'] = pid;
    }
    final result = await ApiClient.instance.get(
      '/db/customer/my-professional/has',
      queryParameters: query.isEmpty ? null : query,
    );
    if (result is Map) return result['has'] == true;
    return false;
  }

  Future<void> deleteCustomerProfessionalProfile({
    required String professionId,
  }) async {
    await ApiClient.instance.delete(
      '/db/customer/professionals',
      queryParameters: {'professionId': professionId.trim()},
    );
  }

  Future<void> deleteCustomerRestaurant() async {
    await ApiClient.instance.delete('/db/customer/restaurant');
  }

  Future<void> deleteCustomerShoppingStore() async {
    await ApiClient.instance.delete('/db/customer/shopping-store');
  }

  Future<void> deleteCustomerBeauty({required String subCategory}) async {
    await ApiClient.instance.delete(
      '/db/customer/beauty',
      queryParameters: {'subCategory': subCategory.trim()},
    );
  }

  Future<Map<String, dynamic>> replyMerchantReview(
    String phone,
    String reviewId,
    String reply,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/merchant-review/reply',
      body: {
        'phone': _phone(phone),
        'reviewId': reviewId,
        'reply': reply,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<List<Map<String, dynamic>>> loadMerchantOffers(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/merchant-offers',
      queryParameters: {'phone': _phone(phone)},
    );
    if (result is! List) return const [];
    return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> saveMerchantOffer(
    String phone,
    Map<String, dynamic> offer,
  ) async {
    await ApiClient.instance.put(
      '/db/merchant-offer',
      body: {
        'phone': _phone(phone),
        ...offer,
      },
    );
  }

  Future<void> deleteMerchantOffer(String phone, String offerId) async {
    await ApiClient.instance.delete(
      '/db/merchant-offer',
      queryParameters: {
        'phone': _phone(phone),
        'id': offerId,
      },
    );
  }

  Future<List<Map<String, dynamic>>> loadMerchantReviews(String phone) async {
    final result = await ApiClient.instance.get(
      '/db/merchant-reviews',
      queryParameters: {'phone': _phone(phone)},
    );
    if (result is! List) return const [];
    return result.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> saveUserState(String phone, Map<String, dynamic> state) async {
    await ApiClient.instance.put(
      '/db/user-state',
      body: {
        'phone': _phone(phone),
        'state': AppStatePolicy.stripForRemotePersist(state),
      },
    );
  }

  Future<void> saveCustomerProfile(
    String phone,
    Map<String, dynamic> profile,
  ) async {
    await ApiClient.instance.put(
      '/db/customer-profile',
      body: {
        'phone': _phone(phone),
        ...profile,
      },
    );
  }

  Future<void> saveCustomerAddress(
    String phone,
    String address, {
    int sortOrder = 0,
  }) async {
    await ApiClient.instance.put(
      '/db/customer-address',
      body: {
        'phone': _phone(phone),
        'address': address,
        'sortOrder': sortOrder,
      },
    );
  }

  Future<void> deleteCustomerAddress(String phone, String address) async {
    await ApiClient.instance.delete(
      '/db/customer-address',
      queryParameters: {
        'phone': _phone(phone),
        'address': address,
      },
    );
  }

  Future<void> saveCustomerFavorite(
    String phone,
    String productId, {
    required bool isFavorite,
  }) async {
    await ApiClient.instance.put(
      '/db/customer-favorite',
      body: {
        'phone': _phone(phone),
        'productId': productId,
        'isFavorite': isFavorite,
      },
    );
  }

  Future<void> saveCustomerOrder(String phone, ActiveOrder order) async {
    await ApiClient.instance.put(
      '/db/customer-order',
      body: {
        'phone': _phone(phone),
        'order': order.toMap(),
      },
    );
  }

  Future<void> deleteMerchantProduct(String productId, {String? phone}) async {
    await ApiClient.instance.delete(
      '/db/merchant-product',
      queryParameters: {
        if (phone != null) 'phone': _phone(phone),
        'id': productId,
      },
    );
  }

  Future<void> submitMerchantReview({
    required String merchantPhone,
    required String customerPhone,
    required String customerName,
    required String orderId,
    required int stars,
    String? comment,
  }) async {
    await ApiClient.instance.post(
      '/db/merchant-review',
      body: {
        'merchantPhone': _phone(merchantPhone),
        'customerPhone': _phone(customerPhone),
        'customerName': customerName,
        'orderId': orderId,
        'stars': stars,
        if (comment != null) 'comment': comment,
      },
    );
  }

  Future<void> rateCourier({
    required String courierPhone,
    required int stars,
    String? comment,
  }) async {
    await ApiClient.instance.post(
      '/db/rate-courier',
      body: {
        'courierPhone': _phone(courierPhone),
        'rating': stars,
        if (comment != null && comment.trim().isNotEmpty)
          'comment': comment.trim(),
      },
    );
  }

  Future<List<Map<String, dynamic>>> loadAllMerchants() async {
    final result = await ApiClient.instance.get('/db/admin/merchants');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadAllDrivers() async {
    final result = await ApiClient.instance.get('/db/admin/drivers');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadAllCouriers() async {
    final result = await ApiClient.instance.get('/db/admin/couriers');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> toggleMerchantBazaarStatus({
    required String merchantPhone,
    required bool isBazaarMember,
  }) async {
    final result = await ApiClient.instance.put(
      '/db/admin/merchant-bazaar',
      body: {
        'merchantPhone': _phone(merchantPhone),
        'isBazaarMember': isBazaarMember,
      },
    );
    return result is Map ? Map<String, dynamic>.from(result) : const {};
  }

  Future<void> toggleCourierApprovalStatus({
    required String courierPhone,
    required bool isApproved,
  }) async {
    await ApiClient.instance.put(
      '/db/admin/courier-approval',
      body: {
        'courierPhone': _phone(courierPhone),
        'isApproved': isApproved,
      },
    );
  }

  Future<void> toggleDriverApprovalStatus({
    required String driverPhone,
    required bool isApproved,
  }) async {
    await ApiClient.instance.put(
      '/db/admin/driver-approval',
      body: {
        'driverPhone': _phone(driverPhone),
        'isApproved': isApproved,
      },
    );
  }

  Future<void> rejectDriverApplication({
    required String driverPhone,
    required String reasonKey,
    String? rejectionMessageAr,
  }) async {
    await ApiClient.instance.put(
      '/db/admin/driver-rejection',
      body: {
        'driverPhone': _phone(driverPhone),
        'reasonKey': reasonKey,
        if (rejectionMessageAr != null)
          'rejectionMessageAr': rejectionMessageAr,
      },
    );
  }

  Future<void> deleteDriverAccount(
      String adminPhone, String driverPhone) async {
    await ApiClient.instance.delete(
      '/db/admin/driver',
      queryParameters: {
        'phone': _phone(adminPhone),
        'driverPhone': _phone(driverPhone),
      },
    );
  }

  Future<void> rejectCourierApplication({
    required String courierPhone,
    required String reasonKey,
    String? rejectionMessageAr,
  }) async {
    await ApiClient.instance.put(
      '/db/admin/courier-rejection',
      body: {
        'courierPhone': _phone(courierPhone),
        'reasonKey': reasonKey,
        if (rejectionMessageAr != null)
          'rejectionMessageAr': rejectionMessageAr,
      },
    );
  }

  Future<void> toggleMerchantFreezeStatus({
    required String merchantPhone,
    required bool isFrozen,
  }) async {
    await ApiClient.instance.put(
      '/db/admin/merchant-freeze',
      body: {
        'merchantPhone': _phone(merchantPhone),
        'isFrozen': isFrozen,
      },
    );
  }

  Future<void> toggleMerchantApprovalStatus({
    required String merchantPhone,
    required bool isApproved,
  }) async {
    await ApiClient.instance.put(
      '/db/admin/merchant-approval',
      body: {
        'merchantPhone': _phone(merchantPhone),
        'isApproved': isApproved,
      },
    );
  }

  Future<void> rejectMerchantApplication({
    required String merchantPhone,
    required String reasonKey,
    String? rejectionMessageAr,
  }) async {
    await ApiClient.instance.put(
      '/db/admin/merchant-rejection',
      body: {
        'merchantPhone': _phone(merchantPhone),
        'reasonKey': reasonKey,
        if (rejectionMessageAr != null)
          'rejectionMessageAr': rejectionMessageAr,
      },
    );
  }

  // ── Admin: Accounts ──────────────────────────────────────────
  Future<List<Map<String, dynamic>>> loadAllAdminAccounts() async {
    final result = await ApiClient.instance.get('/db/admin/accounts');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> adminDeleteAccount(String targetPhone) async {
    await ApiClient.instance.delete(
      '/db/admin/account',
      queryParameters: {'accountPhone': _phone(targetPhone)},
    );
  }

  Future<void> adminSuspendAccount(String targetPhone, bool isSuspended) async {
    await ApiClient.instance.put(
      '/db/admin/account-suspend',
      body: {'accountPhone': _phone(targetPhone), 'isSuspended': isSuspended},
    );
  }

  // ── Admin: App Update Policy ─────────────────────────────────
  Future<Map<String, dynamic>> loadAdminAppUpdatePolicy() async {
    final result = await ApiClient.instance.get('/db/admin/app-update-policy');
    if (result is Map) return Map<String, dynamic>.from(result);
    return {};
  }

  Future<Map<String, dynamic>> saveAdminAppUpdatePolicy(
      Map<String, dynamic> policy) async {
    final result = await ApiClient.instance.put(
      '/db/admin/app-update-policy',
      body: policy,
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    return {};
  }

  // ── Admin: Maintenance ───────────────────────────────────────
  Future<Map<String, dynamic>> loadAdminMaintenancePolicy() async {
    final result = await ApiClient.instance.get('/db/admin/maintenance');
    if (result is Map) return Map<String, dynamic>.from(result);
    return {};
  }

  Future<Map<String, dynamic>> saveAdminMaintenancePolicy(
      Map<String, dynamic> policy) async {
    final result = await ApiClient.instance.put(
      '/db/admin/maintenance',
      body: policy,
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    return {};
  }

  // ── Admin: Admin management ──────────────────────────────────
  Future<List<Map<String, dynamic>>> loadAllAdmins() async {
    final result = await ApiClient.instance.get('/db/admin/admins');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> inviteAdmin(String targetPhone,
      {String? role, Map<String, dynamic>? permissions}) async {
    final body = <String, dynamic>{'targetPhone': _phone(targetPhone)};
    if (role != null) body['role'] = role;
    if (permissions != null) body['permissions'] = permissions;
    final result =
        await ApiClient.instance.post('/db/admin/admin-invite', body: body);
    if (result is Map) return Map<String, dynamic>.from(result);
    return {};
  }

  Future<void> updateAdminPermissions(
      String targetPhone, Map<String, dynamic> permissions) async {
    await ApiClient.instance.put(
      '/db/admin/admin-permissions',
      body: {'targetPhone': _phone(targetPhone), 'permissions': permissions},
    );
  }

  Future<void> removeAdmin(String targetPhone) async {
    await ApiClient.instance.delete(
      '/db/admin/admin-remove',
      queryParameters: {'targetPhone': _phone(targetPhone)},
    );
  }

  // ── Admin: Notifications ─────────────────────────────────────
  Future<List<Map<String, dynamic>>> loadAdminNotifications(
      bool unreadOnly) async {
    final qs = unreadOnly ? '?unreadOnly=true' : '';
    final result = await ApiClient.instance.get('/db/admin/notifications$qs');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> markAdminNotificationsRead({List<String>? ids}) async {
    await ApiClient.instance.put(
      '/db/admin/notifications/read',
      body: ids != null ? {'ids': ids} : {},
    );
  }

  // ── Admin: Pre-register ──────────────────────────────────────
  Future<Map<String, dynamic>> preRegisterMerchant(
      Map<String, dynamic> payload) async {
    final result = await ApiClient.instance
        .post('/db/admin/merchant-pre-register', body: payload);
    if (result is Map) return Map<String, dynamic>.from(result);
    return {};
  }

  Future<Map<String, dynamic>> preRegisterDriver(
      Map<String, dynamic> payload) async {
    final result = await ApiClient.instance
        .post('/db/admin/driver-pre-register', body: payload);
    if (result is Map) return Map<String, dynamic>.from(result);
    return {};
  }

  Future<Map<String, dynamic>> preRegisterCourier(
      Map<String, dynamic> payload) async {
    final result = await ApiClient.instance
        .post('/db/admin/courier-pre-register', body: payload);
    if (result is Map) return Map<String, dynamic>.from(result);
    return {};
  }

  Future<Map<String, dynamic>> preRegisterProfessional(
      Map<String, dynamic> payload) async {
    final result = await ApiClient.instance
        .post('/db/admin/professional-pre-register', body: payload);
    if (result is Map) return Map<String, dynamic>.from(result);
    return {};
  }

  Future<void> deleteAccount(String phone) async {
    await ApiClient.instance.delete(
      '/db/app-user',
      queryParameters: {'phone': _phone(phone)},
    );
  }

  // ── Taxi methods ──────────────────────────────────────────────────

  static List<TaxiRequest> _dedupeTaxiRequests(List<TaxiRequest> requests) {
    final byId = <String, TaxiRequest>{};
    for (final request in requests) {
      final id = request.id.trim();
      if (id.isEmpty) continue;
      byId[id] = request;
    }
    return byId.values.toList();
  }

  Future<List<TaxiRequest>> loadTaxiPool(String phone) async {
    final result = await ApiClient.instance.get('/db/taxi/incoming-requests');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => TaxiRequest.fromMap(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<List<TaxiRequest>> loadDriverTaxiOrders(String phone) async {
    final requests = <TaxiRequest>[];
    try {
      final active = await ApiClient.instance.get('/db/taxi/driver-active');
      if (active is Map) {
        requests.add(
          TaxiRequest.fromMap(Map<String, dynamic>.from(active)),
        );
      }
    } catch (_) {}
    try {
      final history = await ApiClient.instance.get('/db/taxi/driver-history');
      if (history is List) {
        for (final item in history) {
          if (item is Map) {
            requests.add(
              TaxiRequest.fromMap(Map<String, dynamic>.from(item)),
            );
          }
        }
      }
    } catch (_) {}
    return _dedupeTaxiRequests(requests);
  }

  Future<List<TaxiRequest>> loadCustomerTaxiRequests(String phone) async {
    final requests = <TaxiRequest>[];
    try {
      final active = await ApiClient.instance.get('/db/taxi/active');
      if (active is Map) {
        requests.add(
          TaxiRequest.fromMap(Map<String, dynamic>.from(active)),
        );
      }
    } catch (_) {}
    try {
      final history = await ApiClient.instance.get('/db/taxi/history');
      if (history is List) {
        for (final item in history) {
          if (item is Map) {
            requests.add(
              TaxiRequest.fromMap(Map<String, dynamic>.from(item)),
            );
          }
        }
      }
    } catch (_) {}
    return _dedupeTaxiRequests(requests);
  }

  Future<void> saveTaxiRequest(String phone, TaxiRequest request) async {
    await ApiClient.instance.put(
      '/db/taxi-request',
      body: {
        'phone': _phone(phone),
        'request': request.toMap(),
      },
    );
  }

  Future<void> acceptTaxiRequest(
    String phone,
    String requestId, {
    String? driverName,
    String? vehicleType,
  }) async {
    await ApiClient.instance.post(
      '/db/taxi/accept',
      body: {
        'requestId': requestId,
        if (driverName != null && driverName.isNotEmpty)
          'driverName': driverName,
        if (vehicleType != null && vehicleType.isNotEmpty)
          'vehicleModel': vehicleType,
      },
    );
  }

  Future<void> rejectTaxiRequest(String phone, String requestId) async {
    await ApiClient.instance.post(
      '/db/taxi/reject',
      body: {'requestId': requestId},
    );
  }

  Future<void> updateTaxiRequestStatus(
    String phone,
    String requestId, {
    required String statusKey,
    required String statusAr,
    required String statusEn,
    int? collectedFare,
  }) async {
    await ApiClient.instance.post(
      '/db/taxi/status',
      body: {
        'requestId': requestId,
        'statusKey': statusKey,
        if (collectedFare != null) 'collectedFare': collectedFare,
      },
    );
  }

  Future<String?> uploadMediaImage({
    required String imageBase64,
    String ownerType = 'user',
    String? ownerId,
    String role = 'gallery',
  }) async {
    final result = await ApiClient.instance.post(
      '/db/media/upload',
      body: {
        'imageBase64': imageBase64,
        'ownerType': ownerType,
        if (ownerId != null && ownerId.trim().isNotEmpty)
          'ownerId': ownerId.trim(),
        'role': role,
      },
    );
    if (result is! Map) return null;
    final map = Map<String, dynamic>.from(result);
    final direct = map['url']?.toString().trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final urls = map['urls'];
    if (urls is Map) {
      final variants = Map<String, dynamic>.from(urls);
      for (final key in ['256', 'thumbnail', '512', 'original']) {
        final candidate = variants[key]?.toString().trim();
        if (candidate != null && candidate.isNotEmpty) return candidate;
      }
    }
    return null;
  }

  /// حفظ/تحديث منشأة مطاعم من حساب الزبون (نفس جداول التاجر الحالية).
  Future<Map<String, dynamic>> saveCustomerRestaurant(
    Map<String, dynamic> restaurant, {
    bool isEdit = false,
  }) async {
    final result = await ApiClient.instance.post(
      '/db/customer/restaurant',
      body: restaurant,
    );
    if (result is! Map) return const {};
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>?> loadMyCustomerRestaurant() async {
    final result = await ApiClient.instance.get('/db/customer/my-restaurant');
    if (result is! Map || result.isEmpty) return null;
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> saveCustomerPharmacy(
    Map<String, dynamic> pharmacy,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/pharmacy',
      body: pharmacy,
    );
    if (result is! Map) return const {};
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>?> loadMyCustomerPharmacy() async {
    final result = await ApiClient.instance.get('/db/customer/my-pharmacy');
    if (result is! Map || result.isEmpty) return null;
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> saveCustomerBeauty(
    Map<String, dynamic> listing,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/beauty',
      body: listing,
    );
    if (result is! Map) return const {};
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>?> loadMyCustomerBeauty({
    required String subCategory,
  }) async {
    final encoded = Uri.encodeQueryComponent(subCategory);
    final result = await ApiClient.instance.get(
      '/db/customer/my-beauty?sub=$encoded',
    );
    if (result is! Map || result.isEmpty) return null;
    return Map<String, dynamic>.from(result);
  }

  Future<List<Map<String, dynamic>>> loadMyCustomerBeautyListings() async {
    final result = await ApiClient.instance.get(
      '/db/customer/my-beauty-listings',
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  // ── Global Stores (التسوق من الخارج - نظام متاجر) ──────────────────
  Future<Map<String, dynamic>> saveCustomerGlobalStore(
    Map<String, dynamic> store,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/global-store',
      body: store,
    );
    if (result is! Map) return const {};
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> updateCustomerGlobalStore(
    Map<String, dynamic> store,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/customer/global-store',
      body: store,
    );
    if (result is! Map) return const {};
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>?> loadMyCustomerGlobalStore() async {
    final result = await ApiClient.instance.get('/db/customer/global-store');
    if (result is! Map || result.isEmpty) return null;
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>?> loadCustomerGlobalStoreById(
      String storeId) async {
    final result = await ApiClient.instance.get(
      '/db/customer/global-store/$storeId',
      authenticated: false,
    );
    if (result is! Map || result.isEmpty) return null;
    return Map<String, dynamic>.from(result);
  }

  Future<List<Map<String, dynamic>>> loadCustomerGlobalStores() async {
    final result = await ApiClient.instance.get(
      '/db/customer/global-stores',
      authenticated: false,
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> requestGlobalStorePhoneVerification() async {
    final result = await ApiClient.instance.post(
      '/db/customer/global-store/verification/request',
    );
    return result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> verifyGlobalStorePhone(String code) async {
    final result = await ApiClient.instance.post(
      '/db/customer/global-store/verification/verify',
      body: {'code': code},
    );
    return result is Map
        ? Map<String, dynamic>.from(result)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> saveGlobalStoreProduct(
    Map<String, dynamic> product,
  ) async {
    final result = await ApiClient.instance.post(
      '/db/customer/global-store/products',
      body: product,
    );
    if (result is! Map) return const {};
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> updateGlobalStoreProduct(
    Map<String, dynamic> product,
  ) async {
    final result = await ApiClient.instance.put(
      '/db/customer/global-store/products',
      body: product,
    );
    if (result is! Map) return const {};
    return Map<String, dynamic>.from(result);
  }

  Future<List<Map<String, dynamic>>> loadGlobalStoreProducts(
    String storeId, {
    bool onlyApproved = true,
  }) async {
    final result = await ApiClient.instance.get(
      '/db/customer/global-store/$storeId/products',
      authenticated: onlyApproved,
      queryParameters: {
        if (!onlyApproved) 'mine': 'true',
      },
    );
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> loadMyGlobalStoreProducts() async {
    final result =
        await ApiClient.instance.get('/db/customer/my-global-store-products');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> deleteGlobalStoreProduct(String productId) async {
    await ApiClient.instance.delete(
      '/db/customer/global-store/products',
      queryParameters: {'id': productId},
    );
  }
}
