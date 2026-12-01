import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../core/storage/catalog_cache.dart';
import '../core/storage/home_categories_cache.dart';
import '../modules/notifications/services/notification_hub.dart';
import '../modules/notifications/services/push_notification_inbox.dart';
import '../modules/notifications/services/push_notification_service.dart';
import '../data/repositories/account_repository.dart';
import '../models/app_models.dart';
import '../models/app_user_view.dart';
import '../models/merchant_models.dart';
import '../models/merchant_store_view.dart';
import '../services/supabase_service.dart';
import '../services/image_storage_service.dart';
import '../utils/merchant_service_labels.dart';
import '../models/merchant_product_section.dart';
import '../modules/taxi/providers/taxi_provider.dart';
import '../modules/auth/services/auth_service.dart';
import '../modules/marketplace/services/customer_checkout_service.dart';
import '../modules/marketplace/services/customer_service.dart';
import '../modules/merchant/services/merchant_service.dart';
import '../modules/driver/services/driver_service.dart';
import '../modules/courier/services/delivery_service.dart';
import '../modules/admin/services/admin_service.dart';
import 'app_shell_provider.dart';

class AppProvider extends ChangeNotifier {
  // ── Service instances ────────────────────────────────────────────
  final AuthService auth;
  final CustomerService customer;
  final MerchantService merchant;
  final TaxiProvider taxi;
  final CustomerCheckoutService customerCheckout;
  final DriverService driver;
  final DeliveryService delivery;
  final AdminService admin;
  final AppShellProvider shell;

  NotificationHub get _notificationHub => shell.notificationHub;

  // ── Local state (UI / theme / navigation) ────────────────────────

  // Boot state
  Timer? _bootWatchdog;
  bool _isHydrating = false;
  bool _isReady = false;

  // ── Constructor ──────────────────────────────────────────────────
  AppProvider({
    AuthService? authService,
    MerchantService? merchantService,
    CustomerService? customerService,
    TaxiProvider? taxiProvider,
    CustomerCheckoutService? customerCheckoutService,
    DriverService? driverService,
    DeliveryService? deliveryService,
    AdminService? adminService,
    AppShellProvider? appShellProvider,
  })  : auth = authService ?? AuthService(),
        merchant = merchantService ?? MerchantService(),
        customer = customerService ?? CustomerService(),
        taxi = taxiProvider ?? TaxiProvider(),
        customerCheckout = customerCheckoutService ?? CustomerCheckoutService(),
        driver = driverService ?? DriverService(),
        delivery = deliveryService ?? DeliveryService(),
        admin = adminService ?? AdminService(),
        shell = appShellProvider ??
            AppShellProvider(authService: authService ?? AuthService()) {
    PushNotificationInbox.onCourierStatusPush = handleCourierStatusPush;

    // لا نُعيد بث كل نبضة من الخدمات الفرعية — الواجهة تُراقب Auth/Merchant/… مباشرة.
    // AppProvider يُبلّغ فقط عند تغيّر حالة الإقلاع والتنسيق.
    auth.addListener(_onAuthBootFlagsChanged);

    customerCheckout.bindAuthPhone(() => auth.authPhone);
    customerCheckout.bindCustomer(() => customer);
    customerCheckout.bindNotificationHub(() => shell.notificationHub);
    delivery.setOnRefreshAccountFromCloud(refreshAccountFromCloud);
    delivery.setNotificationHub(shell.notificationHub);

    _wireCrossServiceCallbacks();
    _propagateCrossDomainState();

    // ابدأ بحالة «فحص الجلسة» — لا نعرض شاشة دخول قبل معرفة وجود جلسة محفوظة.
    _isHydrating = true;
    _isReady = false;
    notifyListeners();

    // مهلة أطول من استعادة السحابة؛ لا تُفرض الجاهزية أثناء تسوية الجلسة.
    _bootWatchdog = Timer(const Duration(seconds: 45), _forceBootReady);
    _loadSettingsBackend();
  }

  bool? _lastAuthBusyForBoot;
  void _onAuthBootFlagsChanged() {
    final busy = auth.isLoggingIn || auth.isRestoring || auth.isSessionBusy;
    if (_lastAuthBusyForBoot == busy) return;
    _lastAuthBusyForBoot = busy;
    notifyListeners();
  }

  void _wireCrossServiceCallbacks() {
    // Auth → service refresh callbacks for role switch side effects
    auth.setOnRefreshCustomerOrders(() => customerCheckout.refreshOrders());
    auth.setOnRefreshMerchantIncomingOrders(() async {
      await merchant.refreshMerchantIncomingOrders();
      await merchant.hydrateMerchantEngagementFromCloud();
    });
    auth.setOnRefreshCourierOrders(() => delivery.refreshCourierOrders());
    auth.setOnRefreshTaxiRequests(() => taxi.refreshTaxiRequests());
    auth.setOnAdminReportsRefresh(() => admin.refreshAdminReports());

    // Auth → merchant persistence callbacks (handled internally by merchant service)

    // Auth → snapshot apply callbacks
    auth.setOnApplyMerchantSnapshot((snapshot) {
      merchant.applyMerchantStoreSnapshot(snapshot);
      auth.updateMerchantStore(merchant.merchantStore);
    });
    auth.setOnCollectUiState(() => shell.collectUiState());
    auth.setOnCollectLocalBackupData(() => {
      'merchantStore': merchant.merchantStore,
      'driverProfile': driver.driverProfile,
      'courierProfile': delivery.courierProfile,
      // items/orders/offers/addresses: local backup only — never persisted to app_state.
      'items': _itemsDelegate(),
      'orders': customerCheckout.orders,
      'addresses': customerCheckout.addresses,
      'merchantOffers': merchant.merchantOffers,
    });
    auth.setOnApplyMerchantStore((store) {
      merchant.applyMerchantStoreSnapshot(store);
      auth.updateMerchantStore(merchant.merchantStore);
    });
    auth.setOnApplyDriverProfile((profile) => driver.loadProfileFromRemoteState({'driverProfile': profile}));
    auth.setOnApplyCourierProfile((profile) => delivery.loadProfileFromRemoteState({'courierProfile': profile}));
    auth.setOnApplyLocalBackupItems(
      (items) => merchant.loadInitialData(items, persist: false),
    );
    auth.setOnApplyLocalBackupOrders(
      (orders) => customerCheckout.setOrders(orders),
    );
    auth.setOnApplyLocalBackupOffers(
      (offers) => merchant.loadOffersFromLocalBackup(offers),
    );
    auth.setOnApplyRemoteOrders(
      (orders) => customerCheckout.setOrders(orders, lastFetch: DateTime.now()),
    );
    auth.setOnApplyRemoteAddresses(
      (addresses) => customerCheckout.replaceAddresses(addresses),
    );
    auth.setOnApplyRemoteProducts((products) {
      merchant.loadInitialData(
        products.map((p) => ListItem.fromMap(p)).toList(),
        persist: false,
      );
    });

    auth.setOnApplyRemoteState((state) {
      shell.applyRemoteState(state);
      if (shell.skippedCustomerSetup) {
        customer.applySkippedSetupFromRemote();
      }
      merchant.updateAuthPhone(auth.authPhone);
      merchant.updateCustomerPhone(customer.customerPhone);
      merchant.updateUserRole(auth.userRole);
      merchant.updateSessionToken(auth.sessionToken);
      driver.updateAuthPhone(auth.authPhone);
      driver.updateUserRole(auth.userRole);
      delivery.updateAuthPhone(auth.authPhone);
      delivery.updateUserRole(auth.userRole);
      final remoteDriverType = shell.ui.driverType;
      if (remoteDriverType != null && remoteDriverType.isNotEmpty) {
        driver.setDriverType(remoteDriverType);
      }
    });

    // مزامنة مباشرة من customer-profile / app-user بعد الاستعادة
    auth.setOnApplyRestoredCustomerProfile(({
      String? name,
      String? phone,
      String? address,
      String? governorate,
      String? district,
      String? locality,
      double? latitude,
      double? longitude,
      String? avatarBase64,
    }) {
      customer.applyRestoredProfile(
        name: name,
        phone: phone,
        address: address,
        governorate: governorate,
        district: district,
        locality: locality,
        latitude: latitude,
        longitude: longitude,
        avatarBase64: avatarBase64,
      );
    });

    auth.setOnEnsureMerchantProfileSynced(() async {
      await merchant.ensureMerchantProfileSynced();
      auth.updateMerchantStore(merchant.merchantStore);
    });
    auth.setOnPersistMerchantStoreAndState(() async {
      await merchant.persistMerchantStoreAndStateForAuth();
      await auth.persistSessionBackup();
    });
    auth.setOnSyncMerchantDataBeforeLeavingMerchantMode(
      () => merchant.syncMerchantDataBeforeLeavingMerchantModeForAuth(),
    );
    auth.setOnPersistMerchantItems(
      () => merchant.persistMerchantItemsForAuth(),
    );
    merchant.requestSessionBackup = auth.persistSessionBackup;

    // Delivery → refresh account from cloud
    delivery.setOnRefreshAccountFromCloud(() async {
      await auth.setPhoneSession(auth.authPhone ?? '', sessionToken: auth.sessionToken);
    });
    delivery.setOnRefreshDriverProfile(() => driver.reconcileWithServerProfile());

    // Admin → restore remote session & taxi refresh
    admin.setOnRestoreRemoteSession((phone) async {
      await auth.setPhoneSession(phone, sessionToken: auth.sessionToken);
    });
    admin.setOnRefreshTaxiRequests(() => taxi.refreshTaxiRequests());
  }

  void _forceBootReady() {
    if (_isReady && !_isHydrating) return;
    if (auth.isLoggingIn || auth.isRestoring) {
      debugPrint('BOOT_WATCHDOG: session still busy — defer force-ready');
      _bootWatchdog?.cancel();
      _bootWatchdog = Timer(const Duration(seconds: 10), _forceBootReady);
      return;
    }
    debugPrint('BOOT_WATCHDOG: forcing ready state after timeout');
    _isHydrating = false;
    _isReady = true;
    notifyListeners();
  }

  void _finalizeBootState() {
    _isHydrating = false;
    _isReady = true;
    if (!auth.hasPhoneSession && !auth.isGuestMode) {
      setGuestMode();
    }
    if (auth.hasPhoneSession && auth.authPhone != null &&
        auth.authPhone!.isNotEmpty) {
      _propagateCrossDomainState();
      // شبكة ما بعد الإقلاع — مؤجّلة حتى لا تتزاحم مع استعادة الجلسة.
      unawaited(Future<void>(() async {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (!auth.hasPhoneSession) return;
        unawaited(
          PushNotificationService.instance.ensureUserBinding(auth.authPhone!),
        );
        unawaited(_preloadActiveOperatorProfile());
        if (auth.userRole == 'merchant') {
          unawaited(_checkMerchantServerProfileIfNeeded());
        }
        unawaited(shell.syncUserNotificationsFromServer());
        if (auth.userRole == 'driver') {
          unawaited(taxi.refreshDriverTaxiRequests());
        }
        unawaited(admin.refreshHomeCategoriesConfig());
      }));
    } else {
      // زائر/بدون جلسة: حدّث أقسام الرئيسية بهدوء.
      unawaited(admin.refreshHomeCategoriesConfig());
    }
    notifyListeners();
  }

  Future<void> _checkMerchantServerProfileIfNeeded() async {
    // راقب موافقة التاجر حتى لو كان الدور الحالي زبون.
    if (!merchant.hasCompletedMerchantProfile || merchant.isMerchantApproved) {
      return;
    }
    if (!merchant.isMerchantProfileServerCheckPending) return;
    await merchant.refreshMerchantProfileServerStatus();
    notifyListeners();
  }

  /// يحمّل ملف الدور النشط فقط — لا يُحمَّل التاجر/المندوب/الكابتن في وضع الزبون.
  Future<void> _preloadActiveOperatorProfile() async {
    final role = auth.userRole;
    if (role == 'delivery') {
      await _ensureCourierProfileLoaded();
    } else if (role == 'driver') {
      await _ensureDriverProfileLoaded();
    } else if (role == 'merchant') {
      await _ensureMerchantProfileLoaded();
    }
    notifyListeners();
  }

  Future<void> _ensureMerchantProfileLoaded() async {
    if (merchant.hasCompletedMerchantProfile) return;
    final phone = _trimmedOrNull(auth.authPhone);
    if (phone == null) return;

    try {
      final snapshot =
          await AccountRepository.instance.readLocalSnapshot(phone);
      final local = snapshot?.merchantStore;
      if (local != null && local.isNotEmpty) {
        merchant.applyMerchantStoreSnapshot(local);
        auth.updateMerchantStore(merchant.merchantStore);
        if (merchant.hasCompletedMerchantProfile) {
          if (snapshot!.items.isNotEmpty) {
            merchant.loadInitialData(snapshot.items, persist: false);
          }
          if (snapshot.merchantOffers.isNotEmpty) {
            merchant.loadOffersFromLocalBackup(snapshot.merchantOffers);
          }
          return;
        }
      }
    } catch (error) {
      debugPrint('ENSURE_MERCHANT_LOCAL_ERROR: $error');
    }

    if (!SupabaseService.isConfigured) return;
    try {
      final remote = await SupabaseService.loadMerchantProfile(phone);
      if (remote != null && remote.isNotEmpty) {
        merchant.applyMerchantStoreSnapshot(remote);
        auth.updateMerchantStore(merchant.merchantStore);
        final products = await SupabaseService.loadMerchantProducts(phone);
        if (products.isNotEmpty) {
          merchant.loadInitialData(
            products
                .map((e) => ListItem.fromMap(Map<String, dynamic>.from(e)))
                .toList(),
            persist: false,
          );
        }
      }
    } catch (error) {
      debugPrint('ENSURE_MERCHANT_REMOTE_ERROR: $error');
    }
  }

  Future<void> _ensureCourierProfileLoaded() async {
    if (delivery.hasCourierProfile ||
        delivery.hasCourierRegistration) {
      return;
    }
    final phone = _trimmedOrNull(auth.authPhone);
    if (phone == null) return;

    try {
      final snapshot =
          await AccountRepository.instance.readLocalSnapshot(phone);
      final local = snapshot?.courierProfile;
      if (local != null && local.isNotEmpty) {
        delivery.loadProfileFromRemoteState({'courierProfile': local});
        if (delivery.hasCourierRegistration) return;
      }
    } catch (error) {
      debugPrint('ENSURE_COURIER_LOCAL_ERROR: $error');
    }

    if (!SupabaseService.isConfigured) return;
    try {
      final state = await SupabaseService.loadUserState(phone);
      if (state != null) {
        delivery.loadProfileFromRemoteState(state);
      }
    } catch (error) {
      debugPrint('ENSURE_COURIER_REMOTE_ERROR: $error');
    }
  }

  Future<void> _ensureDriverProfileLoaded() async {
    if (driver.hasDriverProfile) return;
    final phone = _trimmedOrNull(auth.authPhone);
    if (phone == null) return;

    try {
      final snapshot =
          await AccountRepository.instance.readLocalSnapshot(phone);
      final local = snapshot?.driverProfile;
      if (local != null && local.isNotEmpty) {
        driver.loadProfileFromRemoteState({'driverProfile': local});
        if (driver.hasDriverProfile) return;
      }
    } catch (error) {
      debugPrint('ENSURE_DRIVER_LOCAL_ERROR: $error');
    }

    if (!SupabaseService.isConfigured) return;
    try {
      final state = await SupabaseService.loadUserState(phone);
      if (state != null) {
        driver.loadProfileFromRemoteState(state);
      }
    } catch (error) {
      debugPrint('ENSURE_DRIVER_REMOTE_ERROR: $error');
    }
  }

  Future<void> _loadSettingsBackend() async {
    // كاش محلي فقط أثناء فحص الجلسة — لا شبكة متوازية مع الاستعادة.
    await _restoreHomeCategoriesFromCache();
    unawaited(_restoreCatalogFromCache());

    try {
      final accountRepo = AccountRepository.instance;
      final stored = await accountRepo.readStoredSession();
      if (stored != null && stored.token == null) {
        // رقم محفوظ بلا توكن: يظهر «داخلاً» وكل طلباته مرفوضة — ابدأ كضيف.
        await accountRepo.clearSession(phone: stored.phone);
      } else if (stored != null) {
        await auth.setPhoneSession(stored.phone, sessionToken: stored.token);
        // بعد استعادة الجلسة يجب مزامنة TaxiProvider (هاتف/دور)
        // وإلا تبقى رحلات الكابتن فارغة بعد القبول رغم وجود طلب نشط في السيرفر.
        _propagateCrossDomainState();
      }
    } catch (error) {
      debugPrint('CRITICAL: Initial load failed: $error');
    } finally {
      _bootWatchdog?.cancel();
      _bootWatchdog = null;
      // بعد setPhoneSession: مع كاش محلي تكون isRestoring=false فوراً.
      if (auth.isLoggingIn || auth.isRestoring) {
        unawaited(_finalizeWhenSessionSettled());
      } else {
        _finalizeBootState();
      }
    }
  }

  Future<void> _finalizeWhenSessionSettled() async {
    final deadline = DateTime.now().add(const Duration(seconds: 45));
    while (auth.isLoggingIn || auth.isRestoring) {
      if (DateTime.now().isAfter(deadline)) break;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    // مع كاش محلي قد تبقى isSessionBusy true في الخلفية — افتح الواجهة بعد الجاهزية المحلية.
    if (_isHydrating || !_isReady) {
      _finalizeBootState();
    }
  }

  Future<void> _restoreCatalogFromCache() async {
    try {
      final cached = await CatalogCache.readCatalog();
      if (cached != null && cached.isNotEmpty) {
        notifyListeners();
        debugPrint('CACHE: Global catalog restored (${cached.length} items)');
      }
    } catch (e) {
      debugPrint('CACHE_RESTORE_ERROR: $e');
    }
  }

  Future<void> _restoreHomeCategoriesFromCache() async {
    final cached = await HomeCategoriesCache.read();
    if (cached == null || cached.isEmpty) return;
    admin.applyHomeCategoryOverrides(cached);
  }

  // ── AUTH (orchestration — reads via [auth] provider in UI) ───────
  /// بيانات الحساب ما زالت تُحمَّل من السيرفر بعد تسجيل الدخول أو استعادة الجلسة.
  bool get isLoadingAccountFromServer =>
      auth.hasPhoneSession &&
      (auth.isLoggingIn ||
          auth.isRestoring ||
          auth.isSessionBusy ||
          !auth.isReady);
  bool get isReady => _isReady;
  bool get isHydrating => _isHydrating;

  Future<void> setPhoneSession(String phone, {String? sessionToken}) async {
    await auth.setPhoneSession(phone, sessionToken: sessionToken);
    if (shell.navigation.pendingRealEstateCustomerPublish &&
        auth.isRoleAllowedForAccount('customer') &&
        auth.userRole != 'customer') {
      await setUserRole('customer');
    }
    if (shell.navigation.pendingProfessionalCustomerPublish &&
        auth.isRoleAllowedForAccount('customer') &&
        auth.userRole != 'customer') {
      await setUserRole('customer');
    }
    if (shell.navigation.pendingRestaurantCustomerPublish &&
        auth.isRoleAllowedForAccount('customer') &&
        auth.userRole != 'customer') {
      await setUserRole('customer');
    }
    _propagateCrossDomainState();
    await _preloadActiveOperatorProfile();
  }

  Future<bool> setUserRole(String role) async {
    if (role == 'delivery') {
      await _ensureCourierProfileLoaded();
    } else if (role == 'driver') {
      await _ensureDriverProfileLoaded();
    } else if (role == 'merchant') {
      await _ensureMerchantProfileLoaded();
    }

    final result = await auth.setUserRole(role);
    if (result) {
      shell.ui.activeRole = role;
      _propagateCrossDomainState();
      if (role == 'merchant') {
        merchant.resetMerchantProfileServerStatus();
        unawaited(_checkMerchantServerProfileIfNeeded());
      }
      notifyListeners();
    }
    return result;
  }

  Future<void> activateMerchantRole() => auth.activateMerchantRole();
  Future<void> deleteAccountPermanently() async {
    await auth.deleteAccountPermanently();
    resetAll();
  }

  void resetAll() {
    auth.resetAll();
    customerCheckout.reset();
    shell.reset();
    _isHydrating = false;
    _isReady = true;
    notifyListeners();
  }

  void setGuestMode() {
    auth.enterGuestMode();
    _propagateCrossDomainState();
    _isReady = true;
    _isHydrating = false;
    notifyListeners();
    unawaited(admin.refreshHomeCategoriesConfig());
  }

  Future<void> refreshAccountFromCloud() async {
    if (auth.authPhone != null && auth.authPhone!.isNotEmpty) {
      await auth.setPhoneSession(auth.authPhone!, sessionToken: auth.sessionToken);
    }
    if (merchant.hasCompletedMerchantProfile && !merchant.isMerchantApproved) {
      await merchant.refreshMerchantProfileServerStatus();
      auth.updateMerchantStore(merchant.merchantStore);
    }
    notifyListeners();
  }

  Future<String?> uploadImage(File file, {String bucket = 'uploads'}) async {
    try {
      return await ImageStorageService.uploadImageFile(file, bucket: bucket);
    } catch (e) {
      debugPrint('UPLOAD_ERROR: $e');
      return null;
    }
  }

  // ── CROSS-DOMAIN STATE PROPAGATION ──────────────────────────────
  void _propagateCrossDomainState() {
    final phone = auth.authPhone;
    final role = auth.userRole;
    if (role != null && role.trim().isNotEmpty) {
      shell.ui.activeRole = role;
    }
    customer.updateAuthPhone(phone);
    customer.updateUserRole(role);
    merchant.updateAuthPhone(phone);
    merchant.updateCustomerPhone(customer.customerPhone);
    merchant.updateUserRole(role);
    merchant.updateSessionToken(auth.sessionToken);
    driver.updateAuthPhone(phone);
    driver.updateUserRole(role);
    delivery.updateAuthPhone(phone);
    delivery.updateCustomerPhone(customer.customerPhone);
    delivery.updateUserRole(role);
    admin.updateAuthPhone(phone);
    admin.updateCustomerPhone(customer.customerPhone);
    admin.updateUserRole(role);
    taxi.updateSession(authPhone: phone, userRole: role);
    delivery.updateSession(
      authPhone: phone,
      customerPhone: customer.customerPhone,
      userRole: role,
    );
  }

  // ── CUSTOMER (orchestration — cart/orders via [customerCheckout]) ─
  Map<String, dynamic>? _appUserRecord;

  AppUserView get appUserView => AppUserView(_appUserRecord ?? auth.appUserRecord);
  Map<String, dynamic>? get appUserRecord => _appUserRecord ?? auth.appUserRecord;
  bool get skippedCustomerSetup =>
      shell.skippedCustomerSetup || customer.skippedCustomerSetup;

  void skipCustomerSetup() {
    customer.skipCustomerSetup();
    shell.markSkippedCustomerSetup();
    unawaited(shell.persistUiState());
  }

  List<ListItem> get items =>
      customer.isCustomer ? customer.catalogItems : merchant.merchantItems;
  void goToCustomerHomeTab() {
    customerCheckout.resetHomeCategory();
    shell.requestTabForRole('customer', 0);
  }

  List<ListItem> _itemsDelegate() => merchant.merchantItems;

  bool resolveCustomerCancellationRequestByMerchant(
    String orderId, {
    required bool approve,
  }) {
    final incoming = merchant.merchantIncomingOrders;
    final index = incoming.indexWhere((item) => item.id == orderId);
    if (index == -1) return false;
    final order = incoming[index];
    if (order.statusKey != 'cancel_requested') return false;

    final noteEn = order.noteEn;
    final match = RegExp(r'^__cancel_prev:([a-z_]+)__').firstMatch(noteEn);
    final previousStatus = match?.group(1) ?? 'pending';

    if (approve) {
      updateOrderStatus(
        orderId,
        'cancelled',
        'تم إلغاء الطلب بموافقة التاجر',
        'Cancelled by merchant approval',
        noteAr: 'تمت الموافقة على إلغاء الطلب.',
        noteEn: 'Merchant approved cancellation.',
      );
      return true;
    }

    final restoredStatus =
        previousStatus == 'accepted' || previousStatus == 'pending'
            ? previousStatus
            : 'pending';
    updateOrderStatus(
      orderId,
      restoredStatus,
      customerCheckout.statusArFromKey(restoredStatus),
      customerCheckout.statusEnFromKey(restoredStatus),
      noteAr: 'تم رفض طلب الإلغاء من التاجر.',
      noteEn: 'Merchant rejected cancellation request.',
    );
    return true;
  }

  void tickMerchantNotificationTimers() {
    final now = DateTime.now();
    for (final offer in merchant.merchantOffers) {
      if (!offer.isActive) continue;
      final end = DateTime.tryParse(offer.endDate);
      if (end == null) continue;
      final days = end.difference(now).inDays;
      if (days <= 2) {
        final key = 'offer:${offer.id}';
        if (customerCheckout.cartState.timerEmitted.add(key)) {
          _notificationHub.onOfferExpiringSoon(offer.titleAr, days);
        }
      }
    }
  }

  void loadInitialData(List<ListItem> initialItems) =>
      merchant.loadInitialData(initialItems, persist: false);

  void updateOrderStatus(
    String orderId,
    String newStatusKey,
    String statusAr,
    String statusEn, {
    String? noteAr,
    String? noteEn,
  }) {
    final isMerchant = auth.userRole == 'merchant' || auth.userRole == 'admin';
    if (!isMerchant) {
      customerCheckout.updateOrderStatus(
        orderId,
        newStatusKey,
        statusAr,
        statusEn,
        noteAr: noteAr,
        noteEn: noteEn,
      );
      return;
    }

    final list = merchant.merchantIncomingOrders;
    final index = list.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final order = list[index];

    var effectiveStatusKey = newStatusKey;
    var effectiveStatusAr = statusAr;
    var effectiveStatusEn = statusEn;

    if (effectiveStatusKey == 'accepted' && order.requiresDelivery) {
      effectiveStatusKey = 'delivering';
      effectiveStatusAr = 'جاهز للتوصيل';
      effectiveStatusEn = 'Ready for Delivery';
    }

    final previousStatus = order.statusKey;
    final nowIso = DateTime.now().toIso8601String();
    final isDecisionStatus = effectiveStatusKey == 'accepted' ||
        effectiveStatusKey == 'delivering' ||
        effectiveStatusKey == 'cancelled';
    final lockPrice = order.isPriceLocked ||
        effectiveStatusKey == 'accepted' ||
        effectiveStatusKey == 'delivering';

    final updated = ActiveOrder(
      id: order.id,
      orderNumber: order.orderNumber,
      dateAr: order.dateAr,
      dateEn: order.dateEn,
      customerNameAr: order.customerNameAr,
      customerNameEn: order.customerNameEn,
      customerPhone: order.customerPhone,
      addressAr: order.addressAr,
      addressEn: order.addressEn,
      noteAr: noteAr ?? order.noteAr,
      noteEn: noteEn ?? order.noteEn,
      paymentMethodAr: order.paymentMethodAr,
      paymentMethodEn: order.paymentMethodEn,
      statusKey: effectiveStatusKey,
      statusAr: effectiveStatusAr,
      statusEn: effectiveStatusEn,
      price: order.price,
      itemsCount: order.itemsCount,
      itemsNameAr: order.itemsNameAr,
      itemsNameEn: order.itemsNameEn,
      lineItems: order.lineItems,
      image: order.image,
      iconName: order.iconName,
      deliveryStatusKey: order.deliveryStatusKey,
      deliveryStatusAr: order.deliveryStatusAr,
      deliveryStatusEn: order.deliveryStatusEn,
      assignedCourierName: order.assignedCourierName,
      isRestaurantOrder: order.isRestaurantOrder,
      merchantPhone: order.merchantPhone,
      merchantStoreName: order.merchantStoreName,
      merchantLatitude: order.merchantLatitude,
      merchantLongitude: order.merchantLongitude,
      requiresDelivery: order.requiresDelivery,
      codConfirmed: order.codConfirmed,
      deliveredAt: order.deliveredAt,
      estimatedArrivalMinutes: order.estimatedArrivalMinutes,
      estimatedArrivalAt: order.estimatedArrivalAt,
      courierPhone: order.courierPhone,
      customerLatitude: order.customerLatitude,
      customerLongitude: order.customerLongitude,
      createdAt: order.createdAt,
      merchantReadAt: order.merchantReadAt,
      merchantDecisionAt: isDecisionStatus
          ? (order.merchantDecisionAt ?? nowIso)
          : order.merchantDecisionAt,
      isPriceLocked: lockPrice,
    );

    merchant.replaceIncomingOrder(updated);
    _notificationHub.onMerchantOrderStatusChanged(
      updated,
      previousStatus,
      effectiveStatusKey,
    );
    final phone = _trimmedOrNull(auth.authPhone);
    if (phone != null) {
      unawaited(
        SupabaseService.updateIncomingOrderStatus(
          phone,
          orderId,
          statusKey: effectiveStatusKey,
          statusAr: effectiveStatusAr,
          statusEn: effectiveStatusEn,
          noteAr: noteAr,
          noteEn: noteEn,
        ).then((_) => merchant.refreshMerchantIncomingOrders()),
      );
    }
    notifyListeners();
  }

  Future<void> handleCourierStatusPush() => delivery.handleCourierStatusPush();

  void arePendingApprovals(bool value) {}

  // ── Helpers ──────────────────────────────────────────────────────
  String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  @override
  void dispose() {
    _bootWatchdog?.cancel();
    auth.removeListener(_onAuthBootFlagsChanged);
    super.dispose();
  }
}
