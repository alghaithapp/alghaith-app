import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../core/config/app_config.dart';
import '../core/network/api_client.dart';
import '../core/realtime/realtime_service.dart';
import '../data/repositories/database_repository.dart';
import '../models/app_models.dart';
import '../models/global_store.dart';
import '../models/home_category_platform_override.dart';
import '../modules/taxi/models/taxi_request.dart';

/// واجهة توافقية — كل عمليات قاعدة البيانات تمر عبر Railway backend.
class SupabaseService {
  const SupabaseService._();

  static final _db = DatabaseRepository.instance;

  static SupabaseClient? _supabaseClient;
  static SupabaseClient get supabaseClient {
    if (_supabaseClient == null) {
      _supabaseClient = SupabaseClient(
        AppConfig.supabaseUrl,
        AppConfig.supabaseAnonKey,
      );
    }
    return _supabaseClient!;
  }

  static RealtimeService? _realtimeService;
  static RealtimeService get realtime {
    _realtimeService ??= RealtimeService(supabaseClient);
    return _realtimeService!;
  }

  static bool get isConfigured => AppConfig.isBackendConfigured;

  static Future<void> initialize() async {
    AppConfig.validate(throwOnError: kReleaseMode);
    debugPrint(
      'SupabaseService: backend=${AppConfig.normalizedDatabaseUrl}',
    );
  }

  static void setSessionToken(String? token) {
    ApiClient.instance.setSessionToken(token);
  }

  static Future<Map<String, dynamic>?> loadAppUser(String phone) =>
      _db.loadAppUser(phone);

  static Future<Map<String, dynamic>?> loadMerchantProfile(String phone) =>
      _db.loadMerchantProfile(phone);

  /// جلب ملف السائق من السيرفر (driver_profiles) — يُرجع null إن لم يوجد.
  static Future<Map<String, dynamic>?> loadDriverProfile(String phone) =>
      _db.loadDriverProfile(phone);

  static Future<List<Map<String, dynamic>>> loadMerchantProducts(
          String phone) =>
      _db.loadMerchantProducts(phone);

  static Future<Map<String, dynamic>?> loadUserState(String phone) =>
      _db.loadUserState(phone);

  static Future<List<Map<String, dynamic>>> loadProfessionalProfiles({
    String? professionId,
  }) =>
      _db.loadProfessionalProfiles(professionId: professionId);

  static Future<List<Map<String, dynamic>>> loadShoppingStores({
    String? subCategoryId,
    bool compact = true,
  }) =>
      _db.loadShoppingStores(subCategoryId: subCategoryId, compact: compact);

  static Future<Map<String, dynamic>?> loadGroceryMarket({String department = 'food_items'}) =>
      _db.loadGroceryMarket(department: department);

  static Future<bool> loadGroceryMarketVisibility() =>
      _db.loadGroceryMarketVisibility();

  static Future<List<Map<String, dynamic>>> loadRestaurantStores({
    String? subCategoryId,
    bool compact = true,
  }) =>
      _db.loadRestaurantStores(subCategoryId: subCategoryId, compact: compact);

  static Future<List<Map<String, dynamic>>> loadServiceStores({
    required String serviceId,
    String? productCategory,
    String? subCategoryId,
    String? marketplaceCategory,
    bool compact = true,
  }) =>
      _db.loadServiceStores(
        serviceId: serviceId,
        productCategory: productCategory,
        subCategoryId: subCategoryId,
        marketplaceCategory: marketplaceCategory,
        compact: compact,
      );

  static Future<List<Map<String, dynamic>>> loadStoreProducts({
    required String merchantPhone,
    String? productCategory,
    String? subCategoryId,
    String? marketplaceCategory,
  }) =>
      _db.loadStoreProducts(
        merchantPhone: merchantPhone,
        productCategory: productCategory,
        subCategoryId: subCategoryId,
        marketplaceCategory: marketplaceCategory,
      );

  static Future<List<Map<String, dynamic>>> loadOffersCatalog() =>
      _db.loadOffersCatalog();

  static Future<Map<String, dynamic>> loadMarketplaceStats() =>
      _db.loadMarketplaceStats();

  static Future<Map<String, dynamic>> validatePromoCode({
    required String code,
    required int subtotalIqd,
  }) =>
      _db.validatePromoCode(code: code, subtotalIqd: subtotalIqd);

  static Future<List<Map<String, dynamic>>> loadCatalog({
    String? category,
    String? subCategoryId,
  }) =>
      _db.loadCatalog(category: category, subCategoryId: subCategoryId);

  static Future<List<ActiveOrder>> loadMerchantIncomingOrders(String phone) =>
      _db.loadMerchantIncomingOrders(phone);

  static Future<void> updateIncomingOrderStatus(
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
  }) =>
      _db.updateIncomingOrderStatus(
        merchantPhone,
        orderId,
        statusKey: statusKey,
        statusAr: statusAr,
        statusEn: statusEn,
        noteAr: noteAr,
        noteEn: noteEn,
        deliveryStatusKey: deliveryStatusKey,
        deliveryStatusAr: deliveryStatusAr,
        deliveryStatusEn: deliveryStatusEn,
        lineItems: lineItems,
        price: price,
        itemsCount: itemsCount,
        itemsNameAr: itemsNameAr,
        itemsNameEn: itemsNameEn,
        originalPrice: originalPrice,
        itemsSubtotalIqd: itemsSubtotalIqd,
        deliveryFeeIqd: deliveryFeeIqd,
        promoDiscountIqd: promoDiscountIqd,
        merchantDecisionAt: merchantDecisionAt,
        isPriceLocked: isPriceLocked,
      );

  static Future<List<ActiveOrder>> loadDeliveryPool(String phone) =>
      _db.loadDeliveryPool(phone);

  static Future<List<ActiveOrder>> loadCourierOrders(String phone) =>
      _db.loadCourierOrders(phone);

  static Future<void> acceptDeliveryOrder(
    String courierPhone,
    String orderId, {
    String? courierName,
  }) =>
      _db.acceptDeliveryOrder(
        courierPhone,
        orderId,
        courierName: courierName,
      );

  static Future<void> updateDeliveryOrderStatus(
    String courierPhone,
    String orderId, {
    required String deliveryStatusKey,
    String? deliveryStatusAr,
    String? deliveryStatusEn,
  }) =>
      _db.updateDeliveryOrderStatus(
        courierPhone,
        orderId,
        deliveryStatusKey: deliveryStatusKey,
        deliveryStatusAr: deliveryStatusAr,
        deliveryStatusEn: deliveryStatusEn,
      );

  static Future<void> rejectDeliveryOrder(
    String courierPhone,
    String orderId,
  ) =>
      _db.rejectDeliveryOrder(courierPhone, orderId);

  static Future<void> cancelAssignedDeliveryOrder(
    String courierPhone,
    String orderId, {
    required String reason,
  }) =>
      _db.cancelAssignedDeliveryOrder(courierPhone, orderId, reason: reason);

  static Future<Map<String, dynamic>> loadAdminReports(String phone) =>
      _db.loadAdminReports(phone);

  static Future<Map<String, HomeCategoryPlatformOverride>>
      loadHomeCategoriesConfig() => _db.loadHomeCategoriesConfig();

  static Future<Map<String, HomeCategoryPlatformOverride>>
      saveHomeCategoriesConfig({
    required String phone,
    required Map<String, HomeCategoryPlatformOverride> overrides,
  }) =>
          _db.saveHomeCategoriesConfig(phone: phone, overrides: overrides);
  static Future<List<Map<String, dynamic>>> loadRealEstateListings({
    String? subCategoryId,
    String? listingMode,
    String? neighborhood,
    int limit = 10,
    int offset = 0,
  }) =>
      _db.loadRealEstateListings(
        subCategoryId: subCategoryId,
        listingMode: listingMode,
        neighborhood: neighborhood,
        limit: limit,
        offset: offset,
      );

  static Future<({List<Map<String, dynamic>> items, bool hasMore})>
      loadRealEstateListingsPage({
    String? subCategoryId,
    String? listingMode,
    String? neighborhood,
    int limit = 10,
    int offset = 0,
  }) =>
          _db.loadRealEstateListingsPage(
            subCategoryId: subCategoryId,
            listingMode: listingMode,
            neighborhood: neighborhood,
            limit: limit,
            offset: offset,
          );

  static Future<Map<String, dynamic>?> loadCustomerProfile(String phone) =>
      _db.loadCustomerProfile(phone);

  static Future<List<String>> loadCustomerAddresses(String phone) =>
      _db.loadCustomerAddresses(phone);

  static Future<List<String>> loadCustomerFavoriteIds(String phone) =>
      _db.loadCustomerFavoriteIds(phone);

  static Future<List<ActiveOrder>> loadCustomerOrders(String phone) =>
      _db.loadCustomerOrders(phone);

  static Future<void> saveAppUser(
    String phone, {
    String? fullName,
    String? role,
    String? accountType,
    String? avatarBase64,
  }) =>
      _db.saveAppUser(
        phone,
        fullName: fullName,
        role: role,
        accountType: accountType,
        avatarBase64: avatarBase64,
      );

  static Future<void> saveMerchantProfile(
    String phone,
    Map<String, dynamic> profile,
  ) =>
      _db.saveMerchantProfile(phone, profile);

  static Future<List<Map<String, dynamic>>> getMerchantCouriers({
    String? status,
  }) =>
      _db.getMerchantCouriers(status: status);

  static Future<Map<String, dynamic>> inviteMerchantCourier(
    Map<String, dynamic> body,
  ) =>
      _db.inviteMerchantCourier(body);

  static Future<Map<String, dynamic>> setMerchantCourierStatus({
    required String courierPhone,
    required String status,
  }) =>
      _db.setMerchantCourierStatus(
        courierPhone: courierPhone,
        status: status,
      );

  static Future<List<Map<String, dynamic>>> getCourierMerchantLinks() =>
      _db.getCourierMerchantLinks();

  static Future<Map<String, dynamic>> requestCourierMerchantLink(
    Map<String, dynamic> body,
  ) =>
      _db.requestCourierMerchantLink(body);

  static Future<void> saveDriverProfile(
    String phone,
    Map<String, dynamic> profile,
  ) =>
      _db.saveDriverProfile(phone, profile);

  static Future<void> saveCourierProfile(
    String phone,
    Map<String, dynamic> profile,
  ) =>
      _db.saveCourierProfile(phone, profile);

  static Future<List<Map<String, dynamic>>> loadMerchantOffers(String phone) =>
      _db.loadMerchantOffers(phone);

  static Future<void> saveMerchantOffer(
    String phone,
    Map<String, dynamic> offer,
  ) =>
      _db.saveMerchantOffer(phone, offer);

  static Future<void> deleteMerchantOffer(String phone, String offerId) =>
      _db.deleteMerchantOffer(phone, offerId);

  static Future<List<Map<String, dynamic>>> loadMerchantReviews(String phone) =>
      _db.loadMerchantReviews(phone);

  static Future<Map<String, dynamic>> replyMerchantReview(
    String phone,
    String reviewId,
    String reply,
  ) =>
      _db.replyMerchantReview(phone, reviewId, reply);

  static Future<void> saveMerchantProduct(
    String phone,
    Map<String, dynamic> product,
  ) =>
      _db.saveMerchantProduct(phone, product);

  static Future<Map<String, dynamic>> saveCustomerOffer(
    Map<String, dynamic> offer,
  ) =>
      _db.saveCustomerOffer(offer);

  static Future<Map<String, dynamic>> updateCustomerOffer(
    Map<String, dynamic> offer,
  ) =>
      _db.updateCustomerOffer(offer);

  static Future<List<Map<String, dynamic>>> loadMyCustomerOffers() =>
      _db.loadMyCustomerOffers();

  static Future<void> deleteCustomerOffer(String offerId) =>
      _db.deleteCustomerOffer(offerId);

  static Future<Map<String, dynamic>> saveCustomerUsedListing(
    Map<String, dynamic> listing,
  ) =>
      _db.saveCustomerUsedListing(listing);

  static Future<Map<String, dynamic>> updateCustomerUsedListing(
    Map<String, dynamic> listing,
  ) =>
      _db.updateCustomerUsedListing(listing);

  static Future<List<Map<String, dynamic>>> loadMyCustomerUsedListings() =>
      _db.loadMyCustomerUsedListings();

  static Future<void> deleteCustomerUsedListing(String listingId) =>
      _db.deleteCustomerUsedListing(listingId);

  static Future<Map<String, dynamic>> saveCustomerGlobalShoppingListing(
    Map<String, dynamic> listing,
  ) =>
      _db.saveCustomerGlobalShoppingListing(listing);

  static Future<Map<String, dynamic>> updateCustomerGlobalShoppingListing(
    Map<String, dynamic> listing,
  ) =>
      _db.updateCustomerGlobalShoppingListing(listing);

  static Future<List<Map<String, dynamic>>>
      loadMyCustomerGlobalShoppingListings() =>
          _db.loadMyCustomerGlobalShoppingListings();

  static Future<void> deleteCustomerGlobalShoppingListing(String listingId) =>
      _db.deleteCustomerGlobalShoppingListing(listingId);

  static Future<Map<String, dynamic>> saveCustomerCarListing(
    Map<String, dynamic> listing,
  ) =>
      _db.saveCustomerCarListing(listing);

  static Future<Map<String, dynamic>> updateCustomerCarListing(
    Map<String, dynamic> listing,
  ) =>
      _db.updateCustomerCarListing(listing);

  static Future<List<Map<String, dynamic>>> loadMyCustomerCarListings() =>
      _db.loadMyCustomerCarListings();

  static Future<void> deleteCustomerCarListing(String listingId) =>
      _db.deleteCustomerCarListing(listingId);

  static Future<Map<String, dynamic>> saveCustomerShoppingProduct(
    Map<String, dynamic> product,
  ) =>
      _db.saveCustomerShoppingProduct(product);

  static Future<Map<String, dynamic>> updateCustomerShoppingProduct(
    Map<String, dynamic> product,
  ) =>
      _db.updateCustomerShoppingProduct(product);

  static Future<List<Map<String, dynamic>>> loadMyCustomerShoppingProducts({
    String? subCategoryId,
  }) =>
      _db.loadMyCustomerShoppingProducts(subCategoryId: subCategoryId);

  static Future<bool> hasMyShoppingStore() => _db.hasMyShoppingStore();
  static Future<bool> hasMyPrintingStore() => _db.hasMyPrintingStore();

  static Future<void> deleteCustomerShoppingProduct(String productId) =>
      _db.deleteCustomerShoppingProduct(productId);

  static Future<Map<String, dynamic>> saveCustomerCarRequestListing(
    Map<String, dynamic> listing,
  ) =>
      _db.saveCustomerCarRequestListing(listing);

  static Future<Map<String, dynamic>> updateCustomerCarRequestListing(
    Map<String, dynamic> listing,
  ) =>
      _db.updateCustomerCarRequestListing(listing);

  static Future<List<Map<String, dynamic>>>
      loadMyCustomerCarRequestListings() =>
          _db.loadMyCustomerCarRequestListings();

  static Future<void> deleteCustomerCarRequestListing(String listingId) =>
      _db.deleteCustomerCarRequestListing(listingId);

  static Future<Map<String, dynamic>> saveCustomerRealEstateListing(
    Map<String, dynamic> listing,
  ) =>
      _db.saveCustomerRealEstateListing(listing);

  static Future<Map<String, dynamic>> updateCustomerRealEstateListing(
    Map<String, dynamic> listing,
  ) =>
      _db.updateCustomerRealEstateListing(listing);

  static Future<List<Map<String, dynamic>>> loadMyCustomerRealEstateListings({
    int limit = 10,
    int offset = 0,
  }) =>
      _db.loadMyCustomerRealEstateListings(limit: limit, offset: offset);

  static Future<({List<Map<String, dynamic>> items, bool hasMore})>
      loadMyCustomerRealEstateListingsPage({
    int limit = 10,
    int offset = 0,
  }) =>
          _db.loadMyCustomerRealEstateListingsPage(
              limit: limit, offset: offset);

  static Future<bool> hasMyCustomerRealEstateListings() =>
      _db.hasMyCustomerRealEstateListings();

  static Future<void> deleteCustomerRealEstateListing(String listingId) =>
      _db.deleteCustomerRealEstateListing(listingId);

  static Future<Map<String, dynamic>> saveCustomerRestaurant(
    Map<String, dynamic> restaurant,
  ) =>
      _db.saveCustomerRestaurant(restaurant);

  static Future<Map<String, dynamic>?> loadMyCustomerRestaurant() =>
      _db.loadMyCustomerRestaurant();

  static Future<Map<String, dynamic>> saveCustomerPharmacy(
    Map<String, dynamic> pharmacy,
  ) =>
      _db.saveCustomerPharmacy(pharmacy);

  static Future<Map<String, dynamic>?> loadMyCustomerPharmacy() =>
      _db.loadMyCustomerPharmacy();

  static Future<Map<String, dynamic>> saveCustomerBeauty(
    Map<String, dynamic> listing,
  ) =>
      _db.saveCustomerBeauty(listing);

  static Future<Map<String, dynamic>?> loadMyCustomerBeauty({
    required String subCategory,
  }) =>
      _db.loadMyCustomerBeauty(subCategory: subCategory);

  static Future<List<Map<String, dynamic>>> loadMyCustomerBeautyListings() =>
      _db.loadMyCustomerBeautyListings();

  static Future<Map<String, dynamic>> saveCustomerProfessionalProfile(
    Map<String, dynamic> profile,
  ) =>
      _db.saveCustomerProfessionalProfile(profile);

  static Future<Map<String, dynamic>> updateCustomerProfessionalProfile(
    Map<String, dynamic> profile,
  ) =>
      _db.updateCustomerProfessionalProfile(profile);

  static Future<Map<String, dynamic>?> loadMyCustomerProfessionalProfile({
    String? professionId,
  }) =>
      _db.loadMyCustomerProfessionalProfile(professionId: professionId);

  static Future<List<Map<String, dynamic>>>
      loadMyCustomerProfessionalProfiles() =>
          _db.loadMyCustomerProfessionalProfiles();

  static Future<bool> hasMyCustomerProfessionalProfile(
          {String? professionId}) =>
      _db.hasMyCustomerProfessionalProfile(professionId: professionId);

  static Future<void> deleteCustomerProfessionalProfile({
    required String professionId,
  }) =>
      _db.deleteCustomerProfessionalProfile(professionId: professionId);

  static Future<void> deleteCustomerRestaurant() =>
      _db.deleteCustomerRestaurant();

  static Future<void> deleteCustomerShoppingStore() =>
      _db.deleteCustomerShoppingStore();

  static Future<void> deleteCustomerBeauty({required String subCategory}) =>
      _db.deleteCustomerBeauty(subCategory: subCategory);

  static Future<void> saveUserState(String phone, Map<String, dynamic> state) =>
      _db.saveUserState(phone, state);

  static Future<void> saveCustomerProfile(
    String phone,
    Map<String, dynamic> profile,
  ) =>
      _db.saveCustomerProfile(phone, profile);

  static Future<void> saveCustomerAddress(
    String phone,
    String address, {
    int sortOrder = 0,
  }) =>
      _db.saveCustomerAddress(phone, address, sortOrder: sortOrder);

  static Future<void> deleteCustomerAddress(String phone, String address) =>
      _db.deleteCustomerAddress(phone, address);

  static Future<void> saveCustomerFavorite(
    String phone,
    String productId, {
    required bool isFavorite,
  }) =>
      _db.saveCustomerFavorite(phone, productId, isFavorite: isFavorite);

  static Future<void> saveCustomerOrder(String phone, ActiveOrder order) =>
      _db.saveCustomerOrder(phone, order);

  static Future<void> deleteMerchantProduct(String productId,
          {String? phone}) =>
      _db.deleteMerchantProduct(productId, phone: phone);

  static Future<void> submitMerchantReview({
    required String merchantPhone,
    required String customerPhone,
    required String customerName,
    required String orderId,
    required int stars,
    String? comment,
  }) =>
      _db.submitMerchantReview(
        merchantPhone: merchantPhone,
        customerPhone: customerPhone,
        customerName: customerName,
        orderId: orderId,
        stars: stars,
        comment: comment,
      );

  static Future<void> rateCourier({
    required String courierPhone,
    required int stars,
    String? comment,
  }) =>
      _db.rateCourier(
        courierPhone: courierPhone,
        stars: stars,
        comment: comment,
      );

  static Future<List<Map<String, dynamic>>> loadAllMerchants() =>
      _db.loadAllMerchants();
  static Future<List<Map<String, dynamic>>> loadAllCouriers() =>
      _db.loadAllCouriers();
  static Future<List<Map<String, dynamic>>> loadAllDrivers() =>
      _db.loadAllDrivers();
  static Future<void> deleteDriverAccount(
          String adminPhone, String driverPhone) =>
      _db.deleteDriverAccount(adminPhone, driverPhone);

  static Future<Map<String, dynamic>> toggleMerchantBazaarStatus({
    required String merchantPhone,
    required bool isBazaarMember,
  }) =>
      _db.toggleMerchantBazaarStatus(
        merchantPhone: merchantPhone,
        isBazaarMember: isBazaarMember,
      );

  static Future<void> toggleCourierApprovalStatus({
    required String courierPhone,
    required bool isApproved,
  }) =>
      _db.toggleCourierApprovalStatus(
        courierPhone: courierPhone,
        isApproved: isApproved,
      );

  static Future<void> toggleDriverApprovalStatus({
    required String driverPhone,
    required bool isApproved,
  }) =>
      _db.toggleDriverApprovalStatus(
        driverPhone: driverPhone,
        isApproved: isApproved,
      );

  static Future<void> rejectDriverApplication({
    required String driverPhone,
    required String reasonKey,
    String? rejectionMessageAr,
  }) =>
      _db.rejectDriverApplication(
        driverPhone: driverPhone,
        reasonKey: reasonKey,
        rejectionMessageAr: rejectionMessageAr,
      );

  static Future<void> rejectCourierApplication({
    required String courierPhone,
    required String reasonKey,
    String? rejectionMessageAr,
  }) =>
      _db.rejectCourierApplication(
        courierPhone: courierPhone,
        reasonKey: reasonKey,
        rejectionMessageAr: rejectionMessageAr,
      );

  static Future<void> toggleMerchantFreezeStatus({
    required String merchantPhone,
    required bool isFrozen,
  }) =>
      _db.toggleMerchantFreezeStatus(
        merchantPhone: merchantPhone,
        isFrozen: isFrozen,
      );

  static Future<void> toggleMerchantApprovalStatus({
    required String merchantPhone,
    required bool isApproved,
  }) =>
      _db.toggleMerchantApprovalStatus(
        merchantPhone: merchantPhone,
        isApproved: isApproved,
      );

  static Future<void> rejectMerchantApplication({
    required String merchantPhone,
    required String reasonKey,
    String? rejectionMessageAr,
  }) =>
      _db.rejectMerchantApplication(
        merchantPhone: merchantPhone,
        reasonKey: reasonKey,
        rejectionMessageAr: rejectionMessageAr,
      );

  static Future<void> saveDeviceToken({
    required String phone,
    required String token,
    required String platform,
  }) =>
      _db.saveDeviceToken(
        phone: phone,
        token: token,
        platform: platform,
      );

  static Future<void> deleteDeviceToken({
    required String phone,
    required String token,
  }) =>
      _db.deleteDeviceToken(phone: phone, token: token);

  static Future<Map<String, dynamic>> getDeviceTokenStatus({
    required String phone,
  }) =>
      _db.getDeviceTokenStatus(phone: phone);

  static Future<void> markPushInboxOpened({required String phone}) =>
      _db.markPushInboxOpened(phone: phone);

  static Future<List<Map<String, dynamic>>> loadUserNotifications({
    required String phone,
    String? since,
    int limit = 50,
  }) =>
      _db.loadUserNotifications(phone: phone, since: since, limit: limit);

  static Future<void> markUserNotificationsRead({
    required String phone,
    List<String>? ids,
  }) =>
      _db.markUserNotificationsRead(phone: phone, ids: ids);

  static Future<void> deleteAccount(String phone) => _db.deleteAccount(phone);

  // ── Taxi methods ──────────────────────────────────────────────────

  static Future<List<TaxiRequest>> loadTaxiPool(String phone) =>
      _db.loadTaxiPool(phone);

  static Future<List<TaxiRequest>> loadDriverTaxiOrders(String phone) =>
      _db.loadDriverTaxiOrders(phone);

  static Future<List<TaxiRequest>> loadCustomerTaxiRequests(String phone) =>
      _db.loadCustomerTaxiRequests(phone);

  static Future<void> saveTaxiRequest(String phone, TaxiRequest request) =>
      _db.saveTaxiRequest(phone, request);

  static Future<void> acceptTaxiRequest(
    String phone,
    String requestId, {
    String? driverName,
    String? vehicleType,
  }) =>
      _db.acceptTaxiRequest(
        phone,
        requestId,
        driverName: driverName,
        vehicleType: vehicleType,
      );

  static Future<void> rejectTaxiRequest(String phone, String requestId) =>
      _db.rejectTaxiRequest(phone, requestId);

  // ── Admin: Accounts ──────────────────────────────────────────
  static Future<List<Map<String, dynamic>>> loadAllAdminAccounts() =>
      _db.loadAllAdminAccounts();
  static Future<void> adminDeleteAccount(String targetPhone) =>
      _db.adminDeleteAccount(targetPhone);
  static Future<void> adminSuspendAccount(
          String targetPhone, bool isSuspended) =>
      _db.adminSuspendAccount(targetPhone, isSuspended);

  // ── Admin: App Update Policy ─────────────────────────────────
  static Future<Map<String, dynamic>> loadAdminAppUpdatePolicy() =>
      _db.loadAdminAppUpdatePolicy();
  static Future<Map<String, dynamic>> saveAdminAppUpdatePolicy(
          Map<String, dynamic> policy) =>
      _db.saveAdminAppUpdatePolicy(policy);

  // ── Admin: Maintenance ───────────────────────────────────────
  static Future<Map<String, dynamic>> loadAdminMaintenancePolicy() =>
      _db.loadAdminMaintenancePolicy();
  static Future<Map<String, dynamic>> saveAdminMaintenancePolicy(
          Map<String, dynamic> policy) =>
      _db.saveAdminMaintenancePolicy(policy);

  // ── Admin: Admins ────────────────────────────────────────────
  static Future<List<Map<String, dynamic>>> loadAllAdmins() =>
      _db.loadAllAdmins();
  static Future<Map<String, dynamic>> inviteAdmin(String targetPhone,
          {String? role, Map<String, dynamic>? permissions}) =>
      _db.inviteAdmin(targetPhone, role: role, permissions: permissions);
  static Future<void> updateAdminPermissions(
          String targetPhone, Map<String, dynamic> permissions) =>
      _db.updateAdminPermissions(targetPhone, permissions);
  static Future<void> removeAdmin(String targetPhone) =>
      _db.removeAdmin(targetPhone);

  // ── Admin: Notifications ─────────────────────────────────────
  static Future<List<Map<String, dynamic>>> loadAdminNotifications(
          bool unreadOnly) =>
      _db.loadAdminNotifications(unreadOnly);
  static Future<void> markAdminNotificationsRead({List<String>? ids}) =>
      _db.markAdminNotificationsRead(ids: ids);

  // ── Admin: Pre-register ──────────────────────────────────────
  static Future<Map<String, dynamic>> preRegisterMerchant(
          Map<String, dynamic> payload) =>
      _db.preRegisterMerchant(payload);
  static Future<Map<String, dynamic>> preRegisterDriver(
          Map<String, dynamic> payload) =>
      _db.preRegisterDriver(payload);
  static Future<Map<String, dynamic>> preRegisterCourier(
          Map<String, dynamic> payload) =>
      _db.preRegisterCourier(payload);
  static Future<Map<String, dynamic>> preRegisterProfessional(
          Map<String, dynamic> payload) =>
      _db.preRegisterProfessional(payload);

  static Future<void> updateTaxiRequestStatus(
    String phone,
    String requestId, {
    required String statusKey,
    required String statusAr,
    required String statusEn,
    int? collectedFare,
  }) =>
      _db.updateTaxiRequestStatus(
        phone,
        requestId,
        statusKey: statusKey,
        statusAr: statusAr,
        statusEn: statusEn,
        collectedFare: collectedFare,
      );

  // ── Global Stores (التسوق من الخارج - نظام متاجر) ──────────────────
  static Future<Map<String, dynamic>> saveCustomerGlobalStore(
    Map<String, dynamic> store,
  ) =>
      _db.saveCustomerGlobalStore(store);

  static Future<Map<String, dynamic>> updateCustomerGlobalStore(
    Map<String, dynamic> store,
  ) =>
      _db.updateCustomerGlobalStore(store);

  static Future<Map<String, dynamic>?> loadMyCustomerGlobalStore() =>
      _db.loadMyCustomerGlobalStore();

  static Future<Map<String, dynamic>?> loadCustomerGlobalStoreById(
          String storeId) =>
      _db.loadCustomerGlobalStoreById(storeId);

  static Future<List<GlobalStore>> loadCustomerGlobalStores() async {
    final rows = await _db.loadCustomerGlobalStores();
    return rows.map(GlobalStore.fromMap).toList(growable: false);
  }

  static Future<Map<String, dynamic>> requestGlobalStorePhoneVerification() =>
      _db.requestGlobalStorePhoneVerification();

  static Future<Map<String, dynamic>> verifyGlobalStorePhone(String code) =>
      _db.verifyGlobalStorePhone(code);

  static Future<Map<String, dynamic>> saveGlobalStoreProduct(
    Map<String, dynamic> product,
  ) =>
      _db.saveGlobalStoreProduct(product);

  static Future<Map<String, dynamic>> updateGlobalStoreProduct(
    Map<String, dynamic> product,
  ) =>
      _db.updateGlobalStoreProduct(product);

  static Future<List<Map<String, dynamic>>> loadGlobalStoreProducts(
    String storeId, {
    bool onlyApproved = true,
  }) =>
      _db.loadGlobalStoreProducts(storeId, onlyApproved: onlyApproved);

  static Future<List<Map<String, dynamic>>> loadMyGlobalStoreProducts() =>
      _db.loadMyGlobalStoreProducts();

  static Future<void> deleteGlobalStoreProduct(String productId) =>
      _db.deleteGlobalStoreProduct(productId);
}
