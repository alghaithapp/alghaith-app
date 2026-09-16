/// Deep-link and push-notification tab routing (customer, merchant, courier, driver).
class AppNavigationState {
  int? pendingMainTab;
  int? pendingMerchantTab;
  int? pendingDeliveryTab;
  int? pendingDriverTab;
  bool pendingDriverSalaryCashoutOpen = false;

  String? pendingOrderIdCustomer;
  String? pendingOrderIdMerchant;
  String? pendingOrderIdDelivery;
  String? pendingOrderIdDriver;

  /// بعد تسجيل الدخول من «انشر عقارك» — افتح قسم العقارات كزبون لا كتاجر.
  bool pendingRealEstateCustomerPublish = false;

  /// بعد تسجيل الدخول من «سجّل كمهني» — افتح قسم المهنيين كزبون.
  bool pendingProfessionalCustomerPublish = false;
  String? pendingProfessionalCategoryId;

  /// بعد تسجيل الدخول من «سجّل مطعمك» — افتح نموذج نشر منشأة المطاعم.
  bool pendingRestaurantCustomerPublish = false;

  /// بعد تسجيل الدخول من «سجّل صيدليتك» — افتح نموذج نشر الصيدلية.
  bool pendingPharmacyCustomerPublish = false;

  /// بعد تسجيل الدخول من «سجّل نشاط صحة وجمال» — افتح النموذج للتخصص.
  bool pendingBeautyCustomerPublish = false;
  String? pendingBeautySubCategory;

  /// بعد تسجيل الدخول من «انشر منتجك» في التسوق.
  bool pendingShoppingCustomerPublish = false;
  String? pendingShoppingSubCategoryId;

  /// فتح إدارة متجر/مطعم الزبون (طلبات) من إشعار — بدون دور التاجر.
  String? pendingCustomerStoreManageMode;

  void reset() {
    pendingMainTab = null;
    pendingMerchantTab = null;
    pendingDeliveryTab = null;
    pendingDriverTab = null;
    pendingDriverSalaryCashoutOpen = false;
    pendingOrderIdCustomer = null;
    pendingOrderIdMerchant = null;
    pendingOrderIdDelivery = null;
    pendingOrderIdDriver = null;
    pendingRealEstateCustomerPublish = false;
    pendingProfessionalCustomerPublish = false;
    pendingProfessionalCategoryId = null;
    pendingRestaurantCustomerPublish = false;
    pendingPharmacyCustomerPublish = false;
    pendingBeautyCustomerPublish = false;
    pendingBeautySubCategory = null;
    pendingShoppingCustomerPublish = false;
    pendingShoppingSubCategoryId = null;
    pendingCustomerStoreManageMode = null;
  }

  void requestRealEstateCustomerPublish() {
    pendingRealEstateCustomerPublish = true;
  }

  void clearRealEstateCustomerPublish() {
    pendingRealEstateCustomerPublish = false;
  }

  bool takePendingRealEstateCustomerPublish() {
    if (!pendingRealEstateCustomerPublish) return false;
    pendingRealEstateCustomerPublish = false;
    return true;
  }

  void requestProfessionalCustomerPublish({required String professionId}) {
    pendingProfessionalCustomerPublish = true;
    pendingProfessionalCategoryId = professionId.trim();
  }

  void clearProfessionalCustomerPublish() {
    pendingProfessionalCustomerPublish = false;
    pendingProfessionalCategoryId = null;
  }

  bool takePendingProfessionalCustomerPublish() {
    if (!pendingProfessionalCustomerPublish) return false;
    pendingProfessionalCustomerPublish = false;
    return true;
  }

  void requestRestaurantCustomerPublish() {
    pendingRestaurantCustomerPublish = true;
  }

  void clearRestaurantCustomerPublish() {
    pendingRestaurantCustomerPublish = false;
  }

  bool takePendingRestaurantCustomerPublish() {
    if (!pendingRestaurantCustomerPublish) return false;
    pendingRestaurantCustomerPublish = false;
    return true;
  }

  void requestPharmacyCustomerPublish() {
    pendingPharmacyCustomerPublish = true;
    pendingBeautyCustomerPublish = true;
    pendingBeautySubCategory = 'صيدلية';
  }

  void clearPharmacyCustomerPublish() {
    pendingPharmacyCustomerPublish = false;
    if (pendingBeautySubCategory == 'صيدلية') {
      pendingBeautyCustomerPublish = false;
      pendingBeautySubCategory = null;
    }
  }

  bool takePendingPharmacyCustomerPublish() {
    if (!pendingPharmacyCustomerPublish) return false;
    pendingPharmacyCustomerPublish = false;
    if (pendingBeautySubCategory == 'صيدلية') {
      pendingBeautyCustomerPublish = false;
      pendingBeautySubCategory = null;
    }
    return true;
  }

  void requestBeautyCustomerPublish(String subCategory) {
    pendingBeautyCustomerPublish = true;
    pendingBeautySubCategory = subCategory.trim();
    if (pendingBeautySubCategory == 'صيدلية') {
      pendingPharmacyCustomerPublish = true;
    }
  }

  void clearBeautyCustomerPublish() {
    pendingBeautyCustomerPublish = false;
    pendingBeautySubCategory = null;
    pendingPharmacyCustomerPublish = false;
  }

  String? takePendingBeautyCustomerPublish() {
    if (!pendingBeautyCustomerPublish) return null;
    final sub = pendingBeautySubCategory;
    pendingBeautyCustomerPublish = false;
    pendingBeautySubCategory = null;
    pendingPharmacyCustomerPublish = false;
    return (sub == null || sub.isEmpty) ? 'صيدلية' : sub;
  }

  void requestShoppingCustomerPublish({required String subCategoryId}) {
    pendingShoppingCustomerPublish = true;
    pendingShoppingSubCategoryId = subCategoryId.trim();
  }

  void clearShoppingCustomerPublish() {
    pendingShoppingCustomerPublish = false;
    pendingShoppingSubCategoryId = null;
  }

  bool takePendingShoppingCustomerPublish() {
    if (!pendingShoppingCustomerPublish) return false;
    pendingShoppingCustomerPublish = false;
    return true;
  }

  void requestCustomerStoreManage({String mode = 'product'}) {
    final normalized = mode.trim();
    pendingCustomerStoreManageMode =
        normalized == 'restaurant' ? 'restaurant' : 'product';
  }

  void clearCustomerStoreManage() {
    pendingCustomerStoreManageMode = null;
  }

  String? takePendingCustomerStoreManage() {
    final mode = pendingCustomerStoreManageMode;
    pendingCustomerStoreManageMode = null;
    return mode;
  }

  void requestMainShellTab(int index) {
    if (index < 0) return;
    pendingMainTab = index;
  }

  int? takePendingMainTab() {
    final tab = pendingMainTab;
    pendingMainTab = null;
    return tab;
  }

  int? takePendingMerchantTab() {
    final tab = pendingMerchantTab;
    pendingMerchantTab = null;
    return tab;
  }

  int? takePendingDeliveryTab() {
    final tab = pendingDeliveryTab;
    pendingDeliveryTab = null;
    return tab;
  }

  int? takePendingDriverTab() {
    final tab = pendingDriverTab;
    pendingDriverTab = null;
    return tab;
  }

  void requestDriverSalaryCashoutOpen() {
    pendingDriverSalaryCashoutOpen = true;
  }

  bool takePendingDriverSalaryCashoutOpen() {
    if (!pendingDriverSalaryCashoutOpen) return false;
    pendingDriverSalaryCashoutOpen = false;
    return true;
  }

  void setPendingOrderId(String role, String? orderId) {
    switch (role) {
      case 'customer':
        pendingOrderIdCustomer = orderId;
        break;
      case 'merchant':
        pendingOrderIdMerchant = orderId;
        break;
      case 'delivery':
        pendingOrderIdDelivery = orderId;
        break;
      case 'driver':
        pendingOrderIdDriver = orderId;
        break;
    }
  }

  String? takePendingOrderId(String role) {
    switch (role) {
      case 'customer':
        final id = pendingOrderIdCustomer;
        pendingOrderIdCustomer = null;
        return id;
      case 'merchant':
        final id = pendingOrderIdMerchant;
        pendingOrderIdMerchant = null;
        return id;
      case 'delivery':
        final id = pendingOrderIdDelivery;
        pendingOrderIdDelivery = null;
        return id;
      case 'driver':
        final id = pendingOrderIdDriver;
        pendingOrderIdDriver = null;
        return id;
      default:
        return null;
    }
  }

  void requestTabForRole(String role, int index) {
    if (index < 0) return;
    switch (role) {
      case 'customer':
        pendingMainTab = index;
        break;
      case 'merchant':
        pendingMerchantTab = index;
        break;
      case 'delivery':
        pendingDeliveryTab = index;
        break;
      case 'driver':
        pendingDriverTab = index;
        break;
    }
  }
}
