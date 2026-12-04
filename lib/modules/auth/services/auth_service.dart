import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/app_config.dart';
import '../../../modules/taxi/services/driver_presence_service.dart';
import '../../notifications/services/push_notification_service.dart';
import '../../notifications/services/notification_hub.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../data/models/account_snapshot.dart';
import '../../../data/repositories/account_repository.dart';
import '../../../services/supabase_service.dart';
import '../../../models/app_user_view.dart';
import '../../../models/app_models.dart';
import '../../../models/app_notification.dart';
import '../../../models/merchant_models.dart';
import '../../../utils/merchant_profile_fields.dart';

class AuthService extends ChangeNotifier {
  // ── Auth state ─────────────────────────────────────────────────
  String? _authPhone;
  String? _customerPhone;
  String? _sessionToken;
  bool _isGuestMode = true;
  bool _hasAdminAccess = false;
  bool _isLoggingIn = false;
  bool _isRestoring = false;
  /// true من بدء تسجيل الدخول حتى انتهاء استعادة السحابة — يمنع 401 من إسقاط الجلسة.
  bool _isSessionBusy = false;

  bool _isReady = true;

  bool _isHydrating = false;

  bool _hasLocalBackup = false;
  String? _userRole;
  DateTime? _explicitRoleChosenAt;

  /// الدور التشغيلي المحفوظ محلياً (آخر دور نشط) الذي يجب الحفاظ عليه
  /// أثناء استعادة الجلسة حتى لا يعيد snapshot/الخادم الدور إلى customer.
  String? _restorePreferredRole;
  String? _accountType;
  Map<String, dynamic>? _appUserRecord;

  // ── Cross-domain state (set by AppProvider) ────────────────────
  String _customerName = '';
  String _customerAddress = '';
  String _customerGovernorate = '';
  String _customerDistrict = '';
  String _customerLocality = '';
  double? _customerLatitude;
  double? _customerLongitude;
  String? _customerAvatarBase64;
  Map<String, dynamic>? _merchantStore;
  Map<String, dynamic>? _driverProfile;
  Map<String, dynamic>? _courierProfile;
  /// وجود حساب تاجر/مندوب/كابتن على الجهاز دون تحميل بياناتهم في وضع الزبون.
  bool _merchantAccountKnown = false;
  bool _courierAccountKnown = false;
  bool _driverAccountKnown = false;
  List<ListItem> _items = [];
  List<AppNotificationItem> _notifications = [];

  late final NotificationHub _notificationHub =
      NotificationHub(_emitNotification);

  // ── Cross-domain setters (called by AppProvider) ──────────────
  void updateCustomerName(String value) => _customerName = value;
  void updateCustomerAddress(String value) => _customerAddress = value;
  void updateCustomerLatitude(double? value) => _customerLatitude = value;
  void updateCustomerLongitude(double? value) => _customerLongitude = value;
  void updateCustomerAvatarBase64(String? value) =>
      _customerAvatarBase64 = value;
  void updateMerchantStore(Map<String, dynamic>? store) =>
      _merchantStore = store;
  void updateDriverProfile(Map<String, dynamic>? profile) =>
      _driverProfile = profile;
  void updateCourierProfile(Map<String, dynamic>? profile) =>
      _courierProfile = profile;
  void updateItems(List<ListItem> items) => _items = items;
  void updateCustomerPhone(String phone) => _customerPhone = phone;

  // ── Getters ────────────────────────────────────────────────────
  String? get authPhone => _authPhone;
  String? get customerPhone => _customerPhone;
  String? get sessionToken => _sessionToken;
  bool get isGuestMode => _isGuestMode;
  bool get hasAdminAccess => _hasAdminAccess;
  bool get isLoggingIn => _isLoggingIn;
  bool get isRestoring => _isRestoring;
  /// جلسة قيد التسوية (محلي + سحابة) — لا تسجّل خروجاً تلقائياً على 401.
  bool get isSessionBusy => _isSessionBusy;
  bool get isHydrating => _isHydrating;
  bool get isReady => _isReady;
  String? get userRole => _userRole;
  String? get accountType => _accountType;
  Map<String, dynamic>? get appUserRecord => _appUserRecord;
  bool get hasPhoneSession =>
      _authPhone != null && _authPhone!.trim().isNotEmpty;
  bool get isAdmin => _userRole == 'admin';
  bool get isMerchant => _userRole == 'merchant';
  bool get isDelivery => _userRole == 'delivery';
  bool get isDriver => _userRole == 'driver';
  bool get isCustomer => _userRole == 'customer';
  bool get isSalaryOutlet => _userRole == 'salary_outlet';
  bool get hasSelectedRole => _userRole?.trim().isNotEmpty == true;

  bool get _shouldPreserveExplicitRoleChoice {
    final chosenAt = _explicitRoleChosenAt;
    if (chosenAt == null) return false;
    return DateTime.now().difference(chosenAt) < const Duration(seconds: 45);
  }
  bool get hasLockedAccountType =>
      _accountType?.trim().isNotEmpty == true;
  bool get isMarketplaceAccount => _accountType == 'marketplace';
  bool get isDeliveryAccount => _accountType == 'delivery';
  bool get isDriverAccount => _accountType == 'driver';
  AppUserView get appUserView => AppUserView(_appUserRecord);
  String get customerName => _customerName;

  String get _effectiveCustomerPhone {
    final cp = (_customerPhone ?? '').trim();
    if (cp.isNotEmpty) return cp;
    return _authPhone?.trim() ?? '';
  }

  bool get hasCompletedCustomerProfile {
    if (_effectiveCustomerPhone.isEmpty) return false;
    if (_customerName.trim().isNotEmpty) return true;
    if (_merchantStore != null && merchantStoreName.isNotEmpty) return true;
    if (appUserView.fullName != null) return true;
    if (appUserView.email != null) return true;
    return false;
  }

  String get merchantStoreName =>
      MerchantProfileFields.storeNameOrEmpty(_merchantStore);
  bool get hasCompletedMerchantProfile =>
      _merchantStore != null && merchantStoreName.isNotEmpty;

  bool get hasCourierProfile => _courierProfile != null &&
      (_courierProfile?['name']?.toString().trim().isNotEmpty ?? false);

  bool get hasDriverProfile => _driverProfile != null &&
      (_driverProfile?['name']?.toString().trim().isNotEmpty ?? false);

  /// يظهر في مبدّل الأدوار حتى لو لم تُحمَّل بيانات التاجر بعد.
  bool get hasMerchantAccountKnown =>
      _merchantAccountKnown || hasCompletedMerchantProfile;

  /// يظهر في مبدّل الأدوار حتى لو لم يُحمَّل ملف المندوب بعد.
  bool get hasCourierAccountKnown =>
      _courierAccountKnown || hasCourierProfile;

  /// يظهر في مبدّل الأدوار حتى لو لم يُحمَّل ملف الكابتن بعد.
  bool get hasDriverAccountKnown =>
      _driverAccountKnown || hasDriverProfile;

  // ── Auth methods ────────────────────────────────────────────────

  Future<void> setPhoneSession(String phone, {String? sessionToken}) async {
    final normalized = _normalizeStoredPhone(phone);
    if (normalized.isEmpty) return;

    final normalizedToken = _trimmedOrNull(sessionToken) ?? _sessionToken;
    _sessionToken = normalizedToken;
    SupabaseService.setSessionToken(normalizedToken);
    _authPhone = normalized;
    _customerPhone = normalized;
    _isGuestMode = false;
    if (_isPlatformAdminPhone(normalized)) {
      _hasAdminAccess = true;
    }

    _isLoggingIn = true;
    _isSessionBusy = true;
    notifyListeners();

    // استعد «آخر دور نشط» المحفوظ (كابتن/مندوب/تاجر…) ليُطبَّق كأولوية
    // بعد الاستعادة — فلا يعود المستخدم لحساب زبون عند كل فتح للتطبيق.
    _restorePreferredRole = null;
    try {
      final savedSession = await AccountRepository.instance.readStoredSession();
      final savedRole = _trimmedOrNull(savedSession?.role);
      if (savedRole != null && savedRole != 'admin') {
        if (isRoleAllowedForAccount(savedRole)) {
          _userRole = savedRole;
          _accountType ??= _accountTypeForRole(savedRole);
          _restorePreferredRole = savedRole;
        }
      }
    } catch (_) {
      // ignore — نستمر بالاستنتاج الافتراضي
    }

    try {
      await AccountRepository.instance.persistSession(
        phone: normalized,
        token: normalizedToken,
        role: _trimmedOrNull(_userRole),
      );

      debugPrint('==== LOGIN: local-first restore for $normalized ====');
      await _restoreLocalBackup(normalized);
      _resolveRoleAfterAuth();
      _hydrateCustomerIdentityFromRestoredData();

      if (_userRole == null) {
        debugPrint('LOGIN: no role yet, defaulting after auth resolve.');
      } else {
        debugPrint('LOGIN: ready with role $_userRole (local-first).');
      }
    } catch (error) {
      debugPrint('LOGIN_ERROR: $error');
      _resolveRoleAfterAuth();
      _hydrateCustomerIdentityFromRestoredData();
    } finally {
      _isLoggingIn = false;
      _isHydrating = false;

      _notificationHub.onLoginSuccess();
      _notificationHub.onAppBootWelcome(_customerName);

      // stale-while-revalidate: كاش محلي → واجهة فوراً؛ بدون كاش → شاشة تحميل.
      // isSessionBusy يمنع 401 من إسقاط الجلسة حتى انتهاء السحابة.
      final hasLocalCache = _hasLocalBackup;

      if (hasLocalCache) {
        _isReady = true;
        _isRestoring = false;
        notifyListeners();
        // لا نُعلّق setPhoneSession على السحابة — حتى تُفتح الواجهة فوراً.
        unawaited(
          _completeLoginRemoteRestore(normalized).whenComplete(() {
            _isSessionBusy = false;
            notifyListeners();
          }),
        );
      } else {
        _isRestoring = true;
        _isReady = false;
        notifyListeners();
        try {
          await _completeLoginRemoteRestore(normalized);
        } finally {
          _isRestoring = false;
          _isSessionBusy = false;
          _isReady = true;
          notifyListeners();
        }
      }

      unawaited(PushNotificationService.instance.ensureUserBinding(normalized));
    }
  }

  Future<void> _completeLoginRemoteRestore(String phone) async {
    try {
      await _restoreRemoteSessionWithRetry(
        phone,
        attempts: 2,
        deferPostRefresh: true,
      ).timeout(
        const Duration(seconds: 35),
        onTimeout: () {
          debugPrint('LOGIN_REMOTE_RESTORE_TIMEOUT for $phone');
        },
      );
      if (!hasPhoneSession) return;
      _resolveRoleAfterAuth();
      _hydrateCustomerIdentityFromRestoredData();
      if ((_userRole == 'merchant') &&
          _onEnsureMerchantProfileSynced != null) {
        await _onEnsureMerchantProfileSynced!();
        _resolveRoleAfterAuth();
      }
      notifyListeners();
      await _enrichRemoteSessionInBackground(phone);
    } catch (error) {
      debugPrint('LOGIN_REMOTE_RESTORE_ERROR: $error');
    }
  }

  void _resolveRoleAfterAuth() {
    if (!hasPhoneSession) return;
    _hydrateCustomerIdentityFromRestoredData();
    _inferAccountTypeFromLegacyData();
    _inferRoleFromRestoredData();
    _applyAccountTypeConstraints();
    if (_userRole == null || _userRole!.trim().isEmpty) {
      _userRole = _defaultRoleForAccountType(_accountType) ?? 'customer';
    }
    _accountType ??= _accountTypeForRole(_userRole!);
    _accountType ??= 'marketplace';
    // الأدمن يبدأ كزبون — لا يُستعاد دور 'merchant' إن لم يكن له متجر
    if (_hasAdminAccess) {
      if (_userRole == 'merchant' && merchantStoreName.trim().isEmpty) {
        _userRole = 'customer';
      }
      if (_userRole == 'admin') {
        unawaited(
            PushNotificationService.instance.subscribeToTopic('admin_alerts'));
      }
    }
    _isGuestMode = false;
  }

  String? _accountTypeForRole(String role) {
    switch (role) {
      case 'customer':
      case 'merchant':
        return 'marketplace';
      case 'delivery':
        return 'delivery';
      case 'driver':
        return 'driver';
      case 'salary_outlet':
        return 'salary_outlet';
      default:
        return null;
    }
  }

  bool isRoleAllowedForAccount(String role) {
    if (role == 'admin') return _hasAdminAccess;
    if (_hasAdminAccess) return true; // Admin يمكنه التبديل لأي دور
    final locked = _trimmedOrNull(_accountType);
    if (locked == null) {
      return role == 'customer' ||
          role == 'merchant' ||
          role == 'delivery' ||
          role == 'driver' ||
          role == 'salary_outlet';
    }
    switch (locked) {
      case 'marketplace':
      case 'delivery':
      case 'driver':
        return role == 'customer' ||
            role == 'merchant' ||
            role == 'delivery' ||
            role == 'driver';
      case 'salary_outlet':
        return role == 'salary_outlet' || role == 'customer';
      default:
        return false;
    }
  }

  String? _defaultRoleForAccountType(String? accountType) {
    switch (accountType) {
      case 'marketplace':
        return _primaryAccountRole() ?? 'customer';
      case 'delivery':
        return 'delivery';
      case 'driver':
        return 'driver';
      case 'salary_outlet':
        return 'salary_outlet';
      default:
        return null;
    }
  }

  void _inferAccountTypeFromLegacyData() {
    if (_accountType != null) return;

    final fromUser = appUserView.accountType;
    if (fromUser != null) {
      _accountType = fromUser;
      return;
    }

    final storedRole = appUserView.role;
    if (storedRole == 'delivery') {
      _accountType = 'delivery';
      return;
    }
    if (storedRole == 'driver') {
      _accountType = 'driver';
      return;
    }
    if (storedRole == 'customer' || storedRole == 'merchant') {
      _accountType = 'marketplace';
      return;
    }

    final hasMerchant = _merchantStore != null && merchantStoreName.trim().isNotEmpty;
    if (hasMerchant || hasCompletedCustomerProfile) {
      _accountType = 'marketplace';
      return;
    }
    if (hasCourierProfile) {
      _accountType = 'delivery';
      return;
    }
    if (_driverProfile != null && _driverProfile!.isNotEmpty) {
      _accountType = 'driver';
    }
  }

  void _applyAccountTypeConstraints() {
    if (_accountType == null) return;
    final allowedRole = _defaultRoleForAccountType(_accountType);
    if (allowedRole == null) return;

    if (!isRoleAllowedForAccount(_userRole ?? '')) {
      _userRole = allowedRole;
      return;
    }

    if (_userRole == null) {
      _userRole = allowedRole;
    }
  }

  String? _primaryAccountRole() {
    final hasMerchant = _merchantStore != null && merchantStoreName.trim().isNotEmpty;
    if (hasMerchant) return 'merchant';
    if (hasCompletedCustomerProfile) return 'customer';
    return null;
  }

  void _inferRoleFromRestoredData() {
    if (_userRole != null && _userRole!.trim().isNotEmpty) {
      if (_userRole == 'admin') {
        _userRole = 'customer';
        _hasAdminAccess = true;
      }
      return;
    }

    final storedRole = appUserView.role;
    if (storedRole == 'admin') {
      _userRole = 'customer';
      _hasAdminAccess = true;
      return;
    }

    if (storedRole != null && isRoleAllowedForAccount(storedRole)) {
      _userRole = storedRole;
      return;
    }

    if (_merchantStore != null &&
        MerchantProfileFields.storeNameOrEmpty(_merchantStore).isNotEmpty) {
      _userRole = 'merchant';
      return;
    }

    if (_customerName.trim().isNotEmpty) {
      _userRole = 'customer';
      return;
    }

    if (_accountType == 'delivery' || hasCourierProfile) {
      _userRole = 'delivery';
      return;
    }

    if (_accountType == 'salary_outlet') {
      _userRole = 'salary_outlet';
      return;
    }

    if (_accountType == 'driver' &&
        _driverProfile != null &&
        _driverProfile!.isNotEmpty) {
      _userRole = 'driver';
    }
  }

  String? _roleForAppUserSync() {
    final current = _trimmedOrNull(_userRole);
    if (current != null && isRoleAllowedForAccount(current)) {
      return current;
    }
    return _defaultRoleForAccountType(_accountType) ?? _primaryAccountRole();
  }

  /// بعد استعادة الجلسة: لا نسمح لـ remoteRole='customer' (أو فارغ) بتجاوز
  /// دور تشغيلي محفوظ محلياً (كابتن/مندوب/تاجر) — حتى قبل تحميل الملف كاملاً.
  bool _shouldKeepLocalOperatorRole(String? remoteRole) {
    final localRole =
        _trimmedOrNull(_userRole) ?? _trimmedOrNull(_restorePreferredRole);
    if (localRole == null) return false;
    final isOperatorRole = localRole == 'driver' ||
        localRole == 'delivery' ||
        localRole == 'merchant' ||
        localRole == 'salary_outlet';
    if (!isOperatorRole) return false;

    final remote = _trimmedOrNull(remoteRole);
    if (remote == 'admin' || remote == localRole) return false;

    // آخر دور نشط محفوظ صراحة (auth_active_role) — لا يُستبدل بـ customer.
    final preferred = _trimmedOrNull(_restorePreferredRole);
    if (preferred == localRole &&
        isRoleAllowedForAccount(localRole) &&
        (remote == null || remote == 'customer')) {
      return true;
    }

    final hasLocalProfile = (localRole == 'driver' &&
            (hasDriverProfile || _driverAccountKnown)) ||
        (localRole == 'delivery' &&
            (hasCourierProfile || _courierAccountKnown)) ||
        (localRole == 'merchant' &&
            (hasCompletedMerchantProfile || _merchantAccountKnown)) ||
        (localRole == 'salary_outlet' && _accountType == 'salary_outlet');

    if (!hasLocalProfile) return false;
    if (remote == null || remote == 'customer') return true;

    return _hasLocalProfileForRole(localRole);
  }

  bool _hasLocalProfileForRole(String role) {
    switch (role) {
      case 'driver':
        return hasDriverProfile;
      case 'delivery':
        return hasCourierProfile;
      case 'merchant':
        return hasCompletedMerchantProfile;
      default:
        return false;
    }
  }

  Future<void> _persistAccountTypeIfNeeded() async {
    final phone =
        _trimmedOrNull(_authPhone) ?? _trimmedOrNull(_customerPhone);
    final type = _trimmedOrNull(_accountType);
    if (phone == null || type == null) return;
    await SupabaseService.saveAppUser(phone, accountType: type);
  }

  Map<String, dynamic> _customerProfilePayload() {
    final payload = <String, dynamic>{};
    final displayName = _trimmedOrNull(_customerName);
    final address = _trimmedOrNull(_customerAddress);
    final safeAddress = (address != null &&
            !PhoneUtils.looksLikePhoneNumber(address) &&
            !PhoneUtils.overlap(address, _customerPhone ?? _authPhone ?? ''))
        ? address
        : null;

    if (displayName != null) {
      payload['display_name'] = displayName;
      payload['full_name'] = displayName;
    }
    if (_customerAvatarBase64 != null) {
      payload['avatar_base64'] = _customerAvatarBase64;
    }
    if (safeAddress != null) {
      payload['address'] = safeAddress;
    }
    final governorate = _trimmedOrNull(_customerGovernorate);
    final district = _trimmedOrNull(_customerDistrict);
    final locality = _trimmedOrNull(_customerLocality);
    if (governorate != null) payload['governorate'] = governorate;
    if (district != null) payload['district'] = district;
    if (locality != null) payload['locality'] = locality;
    return payload;
  }

  Future<void> _syncIdentityRecords() async {
    if (!SupabaseService.isConfigured) return;
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null || _isRestoring) return;

    final nameToSave = _trimmedOrNull(_customerName);
    final roleToSave = _roleForAppUserSync();

    if (nameToSave == null &&
        roleToSave == null &&
        _customerAvatarBase64 == null) {
      debugPrint('Sync skipped: Attempting to save empty identity');
      return;
    }

    await SupabaseService.saveAppUser(
      phone,
      fullName: nameToSave,
      role: roleToSave,
      accountType: _accountType,
      avatarBase64: _customerAvatarBase64,
    );

    final customerPayload = _customerProfilePayload();
    if (customerPayload.isNotEmpty) {
      await SupabaseService.saveCustomerProfile(phone, customerPayload);
    }
  }

  Future<bool> setUserRole(String role) async {
    if (role == 'admin') {
      if (!_hasAdminAccess) return false;
      final previousRole = _userRole;
      _userRole = role;
      if (previousRole != null && previousRole != role) {
        _notificationHub.onRoleSwitched(role, _roleLabelAr(role));
        final unreadCount = unreadNotificationsForRole(role).length;
        if (unreadCount > 0) {
          _queueUnreadPromptForRole(role);
        }
      }
      notifyListeners();
      unawaited(_persistLocalBackup());
      unawaited(
          _runRoleSwitchSideEffects(role: role, previousRole: previousRole));
      return true;
    }

    if (!isRoleAllowedForAccount(role)) {
      debugPrint(
        'ROLE_LOCK: role "$role" blocked for account type "$_accountType"',
      );
      return false;
    }

    if (_accountType == null) {
      final lockedType = _accountTypeForRole(role);
      if (lockedType == null) return false;
      _accountType = lockedType;
    }

    final previousRole = _userRole;

    _userRole = role;
    _explicitRoleChosenAt = DateTime.now();
    _restorePreferredRole = role;
    if (role == 'driver') {
      _normalizeDriverProfileForRole();
    }
    // احفظ آخر دور نشط محلياً + التوكن — يُستعاد عند فتح التطبيق من جديد.
    final phone = _trimmedOrNull(_authPhone) ?? _trimmedOrNull(_customerPhone);
    if (phone != null) {
      unawaited(AccountRepository.instance.persistSession(
        phone: phone,
        token: _sessionToken,
        role: role,
      ));
    } else {
      unawaited(AccountRepository.instance.persistActiveRole(role));
    }

    if (previousRole != null && previousRole != role) {
      _notificationHub.onRoleSwitched(role, _roleLabelAr(role));
      final unreadCount = unreadNotificationsForRole(role).length;
      if (unreadCount > 0) {
        _queueUnreadPromptForRole(role);
      }
    }

    notifyListeners();
    await _persistLocalBackup();

    unawaited(
        _runRoleSwitchSideEffects(role: role, previousRole: previousRole));
    return true;
  }

  Future<void> _runRoleSwitchSideEffects({
    required String role,
    required String? previousRole,
  }) async {
    try {
      if (role == 'admin') {
        unawaited(
            PushNotificationService.instance.subscribeToTopic('admin_alerts'));
      } else if (previousRole == 'admin') {
        unawaited(PushNotificationService.instance
            .unsubscribeFromTopic('admin_alerts'));
      }

      if (previousRole == 'merchant' && role != 'merchant') {
        unawaited(
          _syncMerchantDataBeforeLeavingMerchantMode().catchError((error) {
            debugPrint('MERCHANT_SYNC_BEFORE_ROLE_SWITCH: $error');
          }),
        );
      }

      await _syncIdentityRecords();
      await _persistAccountTypeIfNeeded();
      final phone =
          _trimmedOrNull(_authPhone) ?? _trimmedOrNull(_customerPhone);
      if (phone != null) {
        final remoteState = Map<String, dynamic>.from(_buildRemoteState());
        remoteState['activeRole'] = role;
        await SupabaseService.saveUserState(phone, remoteState);
      }
      await _persistLocalBackup();

      if (role == 'admin') {
        final adminRefresh = _onAdminReportsRefresh;
        if (adminRefresh != null) await adminRefresh();
      } else if (role == 'customer') {
        // لا نحمّل كتالوج السوق الكامل عند تبديل الدور — يُحمَّل عند فتح البحث.
        if (_onRefreshCustomerOrders != null) {
          await _onRefreshCustomerOrders!();
        }
      } else if (role == 'merchant') {
        try {
          if (_onEnsureMerchantProfileSynced != null) {
            await _onEnsureMerchantProfileSynced!();
          }
          if (_items.isNotEmpty && _onPersistMerchantItems != null) {
            await _onPersistMerchantItems!();
          }
        } catch (error) {
          debugPrint('MERCHANT_SYNC_ON_ENTER: $error');
        }
        if (_onRefreshMerchantIncomingOrders != null) {
          await _onRefreshMerchantIncomingOrders!();
        }
      } else if (role == 'delivery') {
        if (_onRefreshCourierOrders != null) {
          await _onRefreshCourierOrders!();
        }
      } else if (role == 'driver') {
        if (_onRefreshTaxiRequests != null) {
          await _onRefreshTaxiRequests!();
        }
        try {
          if (_onRefreshCourierOrders != null) {
            await _onRefreshCourierOrders!();
          }
        } catch (error) {
          debugPrint('DRIVER_DELIVERY_REFRESH: $error');
        }
      }

      notifyListeners();
    } catch (error) {
      debugPrint('ROLE_SWITCH_BACKGROUND: $error');
    }
  }

  // ── Role-switch callbacks (set by AppProvider) ──────────────────
  Future<void> Function()? _onRefreshCustomerOrders;
  Future<void> Function()? _onEnsureMerchantProfileSynced;
  Future<void> Function()? _onPersistMerchantItems;
  Future<void> Function()? _onRefreshMerchantIncomingOrders;
  Future<void> Function()? _onRefreshCourierOrders;
  Future<void> Function()? _onRefreshTaxiRequests;
  Future<void> Function()? _onAdminReportsRefresh;

  void setOnRefreshCustomerOrders(Future<void> Function() cb) =>
      _onRefreshCustomerOrders = cb;
  void setOnEnsureMerchantProfileSynced(Future<void> Function() cb) =>
      _onEnsureMerchantProfileSynced = cb;
  void setOnPersistMerchantItems(Future<void> Function() cb) =>
      _onPersistMerchantItems = cb;
  void setOnRefreshMerchantIncomingOrders(Future<void> Function() cb) =>
      _onRefreshMerchantIncomingOrders = cb;
  void setOnRefreshCourierOrders(Future<void> Function() cb) =>
      _onRefreshCourierOrders = cb;
  void setOnRefreshTaxiRequests(Future<void> Function() cb) =>
      _onRefreshTaxiRequests = cb;
  void setOnAdminReportsRefresh(Future<void> Function() cb) =>
      _onAdminReportsRefresh = cb;

  Future<void> activateMerchantRole() async {
    if (_accountType == null) _accountType = 'marketplace';
    _userRole = 'merchant';
    notifyListeners();
    await _syncIdentityRecords();
    await _persistAccountTypeIfNeeded();
    if (_merchantStore != null && merchantStoreName.isNotEmpty) {
      await _persistMerchantStoreAndState();
      if (_items.isNotEmpty) {
        if (_onPersistMerchantItems != null) {
          await _onPersistMerchantItems!();
        }
      }
    } else {
      final phone =
          _trimmedOrNull(_authPhone) ?? _trimmedOrNull(_customerPhone);
      if (phone != null) {
        final remoteState = Map<String, dynamic>.from(_buildRemoteState());
        remoteState['activeRole'] = 'merchant';
        await SupabaseService.saveUserState(phone, remoteState);
      }
      await _persistLocalBackup();
    }
    if (_onRefreshMerchantIncomingOrders != null) {
      await _onRefreshMerchantIncomingOrders!();
    }
  }

  static String _roleLabelAr(String role) {
    switch (role) {
      case 'merchant':
        return 'التاجر';
      case 'customer':
        return 'الزبون';
      case 'delivery':
        return 'مندوب التوصيل';
      case 'driver':
        return 'سائق التكسي';
      case 'salary_outlet':
        return 'منفذ صرف الرواتب';
      case 'admin':
        return 'الإدارة';
      default:
        return role;
    }
  }

  Future<void> deleteAccountPermanently() async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null || phone.isEmpty) {
      throw Exception('لا يوجد حساب مسجل حالياً.');
    }
    await PushNotificationService.instance.unbindFromUser(phone: phone);
    await SupabaseService.deleteAccount(phone);
    resetAll();
    unawaited(AccountRepository.instance.clearSnapshot(phone));
  }

  void enterGuestMode() {
    _isGuestMode = true;
    _userRole ??= 'customer';
    _accountType ??= 'marketplace';
    notifyListeners();
  }

  /// يفتح شاشة تسجيل الدخول صراحة (من نافذة GuestGate أو زر الحساب).
  /// عكس [enterGuestMode] — يوقف التصفح كضيف ليعرض صفحة الدخول.
  void beginLoginFlow() {
    _isGuestMode = false;
    _isHydrating = false;
    _isRestoring = false;
    _isSessionBusy = false;
    notifyListeners();
  }

  void resetAll() {
    _isRestoring = false;
    _isLoggingIn = false;
    _isSessionBusy = false;
    _isHydrating = false;
    // بعد تسجيل الخروج أو انتهاء الجلسة: العودة للتصفح كضيف (لا شاشة دخول إجبارية).
    _isGuestMode = true;
    final previousPhone = _authPhone;
    final previousToken = _sessionToken;

    // فك ربط الجهاز أولاً بجلسة الحساب الخارج، ثم إلغاء الجلسة عند الخادم —
    // لو أُلغيت الجلسة قبل حذف التوكن لبقي الجهاز يستقبل إشعارات الحساب.
    unawaited(() async {
      await PushNotificationService.instance.unbindFromUser(
        phone: previousPhone,
        sessionToken: previousToken,
      );
      if (previousToken != null && previousToken.trim().isNotEmpty) {
        await _notifyServerLogout(previousToken);
      }
    }());

    _authPhone = null;
    _sessionToken = null;
    _userRole = null;
    _accountType = null;
    _hasAdminAccess = false;
    _merchantAccountKnown = false;
    _courierAccountKnown = false;
    _driverAccountKnown = false;
    _merchantStore = null;
    _driverProfile = null;
    _courierProfile = null;

    if (previousPhone != null && previousPhone.trim().isNotEmpty) {
      unawaited(DriverPresenceService.instance.releaseForLogout(previousPhone));
    }
    unawaited(
      AccountRepository.instance.clearSession(phone: previousPhone).then((_) {
        debugPrint('LOGOUT: Local session cleared.');
      }),
    );
    SupabaseService.setSessionToken(null);

    _isReady = true;
    _isLoggingIn = false;
    notifyListeners();
  }

  // ── Server logout (best-effort) ────────────────────────────────
  Future<void> _notifyServerLogout(String token) async {
    try {
      final baseUrl = AppConfig.normalizedDatabaseUrl;
      if (baseUrl.isEmpty) return;
      final uri = Uri.parse('$baseUrl/auth/logout');
      await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
    } catch (_) {
      // best-effort: لا يمنع تسجيل الخروج المحلي.
    }
  }

  // ── Remote restore ─────────────────────────────────────────────
  Future<void> _restoreLocalBackup(String phone) async {
    try {
      final snapshot =
          await AccountRepository.instance.readLocalSnapshot(phone);
      if (snapshot == null) {
        _hasLocalBackup = false;
        return;
      }
      _hasLocalBackup = snapshot.customerName.isNotEmpty &&
          snapshot.customerPhone.isNotEmpty;

      // إذا كان هناك دور تشغيلي محفوظ (آخر دور نشط) فلا تسمح لـ snapshot
      // القديم (قد يكون customer) بتجاوزه — يُحفظ دور الكابتن/المندوب/التاجر.
      final preferred = _trimmedOrNull(_restorePreferredRole);
      if (preferred != null &&
          isRoleAllowedForAccount(preferred) &&
          preferred != 'admin') {
        _userRole = preferred;
      } else {
        _userRole = snapshot.userRole ?? _userRole;
      }
      _hasAdminAccess = snapshot.hasAdminAccess;
      _accountType = snapshot.accountType ?? _accountType;
      _customerName = snapshot.customerName.isNotEmpty
          ? snapshot.customerName
          : _customerName;
      _customerPhone = snapshot.customerPhone.isNotEmpty
          ? snapshot.customerPhone
          : _customerPhone;
      final snapshotAddress = snapshot.customerAddress.trim();
      if (snapshotAddress.isNotEmpty &&
          !PhoneUtils.looksLikePhoneNumber(snapshotAddress) &&
          !PhoneUtils.overlap(
            snapshotAddress,
            _customerPhone ?? _authPhone ?? '',
          )) {
        _customerAddress = snapshotAddress;
      }

      _customerLatitude =
          snapshot.customerLatitude ?? _customerLatitude;
      _customerLongitude =
          snapshot.customerLongitude ?? _customerLongitude;
      _customerAvatarBase64 =
          snapshot.customerAvatarRef ?? _customerAvatarBase64;

      // مزامنة الملف الشخصي مع CustomerService بعد استعادة النسخة المحلية
      if (_onApplyRestoredCustomerProfile != null &&
          (_customerName.trim().isNotEmpty || _customerAddress.trim().isNotEmpty)) {
        _onApplyRestoredCustomerProfile!(
          name: _trimmedOrNull(_customerName),
          phone: _trimmedOrNull(_customerPhone ?? _authPhone),
          address: _trimmedOrNull(_customerAddress),
          governorate: _trimmedOrNull(_customerGovernorate),
          district: _trimmedOrNull(_customerDistrict),
          locality: _trimmedOrNull(_customerLocality),
          latitude: _customerLatitude,
          longitude: _customerLongitude,
          avatarBase64: _trimmedOrNull(_customerAvatarBase64),
        );
      }

      // استعادة البيانات الموسعة — استخدم الدور الفعلي بعد preferred،
      // لا snapshot.userRole القديم (قد يكون customer بينما الكابتن نشط).
      final activeRole = _trimmedOrNull(_restorePreferredRole) ??
          _trimmedOrNull(_userRole) ??
          snapshot.userRole ??
          'customer';
      final loadMerchantNow =
          activeRole == 'merchant' || activeRole == 'admin';
      final loadCourierNow = activeRole == 'delivery';
      final loadDriverNow = activeRole == 'driver';

      if (snapshot.merchantStore != null &&
          MerchantProfileFields.storeNameOrEmpty(snapshot.merchantStore)
              .isNotEmpty) {
        _merchantAccountKnown = true;
      }
      if (snapshot.courierProfile != null &&
          (snapshot.courierProfile!['name']?.toString().trim().isNotEmpty ??
              false)) {
        _courierAccountKnown = true;
      }
      if (snapshot.driverProfile != null &&
          (snapshot.driverProfile!['name']?.toString().trim().isNotEmpty ??
              false)) {
        _driverAccountKnown = true;
      }

      if (loadMerchantNow &&
          snapshot.merchantStore != null &&
          _onApplyMerchantStore != null) {
        _onApplyMerchantStore!(snapshot.merchantStore!);
      }
      if (loadDriverNow &&
          snapshot.driverProfile != null &&
          _onApplyDriverProfile != null) {
        _onApplyDriverProfile!(snapshot.driverProfile!);
      }
      if (loadCourierNow &&
          snapshot.courierProfile != null &&
          _onApplyCourierProfile != null) {
        _onApplyCourierProfile!(snapshot.courierProfile!);
      }
      if (snapshot.items.isNotEmpty &&
          loadMerchantNow &&
          _onApplyLocalBackupItems != null) {
        _onApplyLocalBackupItems!(snapshot.items);
      }
      if (snapshot.orders.isNotEmpty && _onApplyLocalBackupOrders != null) {
        _onApplyLocalBackupOrders!(snapshot.orders);
      }
      if (snapshot.addresses.isNotEmpty && _onApplyRemoteAddresses != null) {
        _onApplyRemoteAddresses!(snapshot.addresses);
      }
      if (snapshot.merchantOffers.isNotEmpty &&
          loadMerchantNow &&
          _onApplyLocalBackupOffers != null) {
        _onApplyLocalBackupOffers!(snapshot.merchantOffers);
      }

      return;
    } catch (error) {
      debugPrint('LOCAL_BACKUP_RESTORE_ERROR: $error');
    }
  }

  Future<void> _restoreRemoteSessionWithRetry(
    String phone, {
    int attempts = 3,
    bool deferPostRefresh = false,
  }) async {
    for (var attempt = 0; attempt < attempts; attempt++) {
      await _restoreRemoteSession(
        phone,
        deferPostRefresh: deferPostRefresh,
        persistAfterRestore: !deferPostRefresh,
      );
      if (_hasMeaningfulRemoteIdentity()) return;
      if (attempt < attempts - 1) {
        await Future<void>.delayed(Duration(seconds: 1 + attempt));
      }
    }
  }

  bool _hasMeaningfulRemoteIdentity() {
    return _appUserRecord != null ||
        hasCompletedMerchantProfile ||
        hasCompletedCustomerProfile;
  }

  Future<void> _restoreRemoteSession(
    String phone, {
    bool deferPostRefresh = false,
    bool persistAfterRestore = true,
  }) async {
    final normalizedPhone = _normalizeStoredPhone(phone);
    if (normalizedPhone.isEmpty) return;
    final activePhone = _trimmedOrNull(_authPhone);
    if (activePhone != null &&
        _normalizeStoredPhone(activePhone) != normalizedPhone) {
      return;
    }

    debugPrint('RESTORE: Loading data for $normalizedPhone');

    try {
      // حسب الدور الحالي فقط — لا تُجلب ملفات التاجر/المندوب في وضع الزبون.
      final roleHint = _userRole ?? 'customer';
      final bundle = await AccountRepository.instance.fetchRemoteAccount(
        normalizedPhone,
        includeMerchant:
            roleHint == 'merchant' || roleHint == 'admin',
        includeDriver: roleHint == 'driver',
        includeCourier: roleHint == 'delivery',
        includeMerchantProducts:
            roleHint == 'merchant' || roleHint == 'admin',
      );
      final latestPhone = _trimmedOrNull(_authPhone);
      if (latestPhone == null ||
          _normalizeStoredPhone(latestPhone) != normalizedPhone) {
        return;
      }

      final appUser = bundle.appUser;
      final customerProfile = bundle.customerProfile;
      final merchantProfile = bundle.merchantProfile;
      final userState = bundle.userState;

      if (appUser != null) {
        _appUserRecord = appUser;
        _customerName =
            _trimmedOrNull(appUser['full_name']?.toString()) ?? _customerName;

        final remoteRole = _trimmedOrNull(appUser['role']?.toString());
        if (remoteRole == 'admin') {
          _userRole = 'customer';
          _hasAdminAccess = true;
        } else if (remoteRole != null &&
            !_shouldPreserveExplicitRoleChoice &&
            !_shouldKeepLocalOperatorRole(remoteRole)) {
          _userRole = remoteRole;
        }

        _accountType = _trimmedOrNull(
              appUser['account_type']?.toString() ??
                  appUser['accountType']?.toString(),
            ) ??
            _accountType;
        _customerAvatarBase64 = _trimmedOrNull(
              appUser['avatar_base64']?.toString() ??
                  appUser['customer_avatar_base64']?.toString() ??
                  appUser['avatar_url']?.toString(),
            ) ??
            _customerAvatarBase64;
      }

      if (customerProfile != null) {
        _customerName =
            _trimmedOrNull(customerProfile['display_name']?.toString()) ??
                _customerName;
        final remoteAddress =
            _trimmedOrNull(customerProfile['address']?.toString());
        // لا تحفظ رقم الهاتف كعنوان عند استعادة الملف
        if (remoteAddress != null &&
            !PhoneUtils.looksLikePhoneNumber(remoteAddress) &&
            !PhoneUtils.overlap(
              remoteAddress,
              _customerPhone ?? _authPhone ?? '',
            )) {
          _customerAddress = remoteAddress;
        }
        _customerGovernorate =
            _trimmedOrNull(customerProfile['governorate']?.toString()) ??
                _customerGovernorate;
        _customerDistrict =
            _trimmedOrNull(customerProfile['district']?.toString()) ??
                _customerDistrict;
        _customerLocality =
            _trimmedOrNull(customerProfile['locality']?.toString()) ??
                _customerLocality;
        _customerLatitude =
            (customerProfile['latitude'] as num?)?.toDouble() ??
                (customerProfile['lat'] as num?)?.toDouble() ??
                _customerLatitude;
        _customerLongitude =
            (customerProfile['longitude'] as num?)?.toDouble() ??
                (customerProfile['lng'] as num?)?.toDouble() ??
                _customerLongitude;
        _customerAvatarBase64 = _trimmedOrNull(
                customerProfile['avatar_base64']?.toString() ??
                    customerProfile['avatar_url']?.toString()) ??
            _customerAvatarBase64;
      }

      // إرسال بيانات الملف الشخصي المستعادة إلى CustomerService
      if (_onApplyRestoredCustomerProfile != null &&
          (_customerName.trim().isNotEmpty || _customerAddress.trim().isNotEmpty)) {
        _onApplyRestoredCustomerProfile!(
          name: _trimmedOrNull(_customerName),
          phone: _trimmedOrNull(_customerPhone ?? _authPhone),
          address: _trimmedOrNull(_customerAddress),
          governorate: _trimmedOrNull(_customerGovernorate),
          district: _trimmedOrNull(_customerDistrict),
          locality: _trimmedOrNull(_customerLocality),
          latitude: _customerLatitude,
          longitude: _customerLongitude,
          avatarBase64: _trimmedOrNull(_customerAvatarBase64),
        );
      }

      if (merchantProfile != null) {
        final remoteStoreName =
            MerchantProfileFields.storeNameOrEmpty(merchantProfile);
        if (remoteStoreName.isNotEmpty) {
          _merchantAccountKnown = true;
          final activeRole = _userRole ?? 'customer';
          if (activeRole == 'merchant' || activeRole == 'admin') {
            if (_onApplyMerchantSnapshot != null) {
              _onApplyMerchantSnapshot!(merchantProfile);
            }
          }
          if (_userRole == null) {
            _userRole = 'merchant';
          }
        }
      }

      if (bundle.driverProfile != null &&
          bundle.driverProfile!.isNotEmpty) {
        _driverAccountKnown = true;
        if (_userRole == 'driver' && _onApplyDriverProfile != null) {
          _onApplyDriverProfile!(bundle.driverProfile!);
        }
      }
      if (bundle.courierProfile != null &&
          bundle.courierProfile!.isNotEmpty) {
        _courierAccountKnown = true;
        if (_userRole == 'delivery' && _onApplyCourierProfile != null) {
          _onApplyCourierProfile!(bundle.courierProfile!);
        }
      }

      if (userState != null) {
        // نسخة احتياطية من السيرفر — آخر دور نشط (activeRole).
        final cloudActive = _trimmedOrNull(userState['activeRole']?.toString());
        if (cloudActive != null &&
            cloudActive != 'admin' &&
            isRoleAllowedForAccount(cloudActive) &&
            !_shouldPreserveExplicitRoleChoice) {
          if (_restorePreferredRole == null) {
            _restorePreferredRole = cloudActive;
            _userRole = cloudActive;
          }
        }

        if (_onApplyRemoteState != null &&
            (_userRole == 'merchant' ||
                _userRole == 'admin' ||
                _userRole == 'driver' ||
                _userRole == 'delivery')) {
          _onApplyRemoteState!(userState);
        }
      }

      // استهلاك حزمة البيانات الإضافية من السيرفر
      if (bundle.orders.isNotEmpty && _onApplyRemoteOrders != null) {
        _onApplyRemoteOrders!(bundle.orders);
      }
      if (bundle.addresses.isNotEmpty && _onApplyRemoteAddresses != null) {
        _onApplyRemoteAddresses!(bundle.addresses);
      }
      if (bundle.products.isNotEmpty &&
          (_userRole == 'merchant' || _userRole == 'admin') &&
          _onApplyRemoteProducts != null) {
        _onApplyRemoteProducts!(bundle.products);
      }

      // إن تغيّر الدور من السيرفر إلى تاجر/مندوب ولم تُجلب بياناتهم مع الحزمة.
      await _hydrateActiveOperatorIfMissing(normalizedPhone);

      _inferAccountTypeFromLegacyData();
      _inferRoleFromRestoredData();
      _applyAccountTypeConstraints();
      _hydrateCustomerIdentityFromRestoredData();

      notifyListeners();

      if (!deferPostRefresh) {
        await _enrichRemoteSessionInBackground(phone);
      }

      if (persistAfterRestore) {
        await _persistLocalBackup();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('RESTORE_ERROR: $e');
    }
  }

  // ── Callbacks for persistence cross-domain operations ──────────
  void Function(Map<String, dynamic> snapshot)? _onApplyMerchantSnapshot;
  void Function(Map<String, dynamic> state)? _onApplyRemoteState;
  void Function({
    String? name,
    String? phone,
    String? address,
    String? governorate,
    String? district,
    String? locality,
    double? latitude,
    double? longitude,
    String? avatarBase64,
  })? _onApplyRestoredCustomerProfile;
  Future<void> Function()? _onPersistMerchantStoreAndState;
  Future<void> Function()? _onSyncMerchantDataBeforeLeavingMerchantMode;

  void setOnApplyMerchantSnapshot(
          void Function(Map<String, dynamic> snapshot) cb) =>
      _onApplyMerchantSnapshot = cb;
  void setOnApplyRemoteState(
          void Function(Map<String, dynamic> state) cb) =>
      _onApplyRemoteState = cb;
  void setOnApplyRestoredCustomerProfile(
          void Function({
            String? name,
            String? phone,
            String? address,
            String? governorate,
            String? district,
            String? locality,
            double? latitude,
            double? longitude,
            String? avatarBase64,
          }) cb) =>
      _onApplyRestoredCustomerProfile = cb;
  void setOnPersistMerchantStoreAndState(
          Future<void> Function() cb) =>
      _onPersistMerchantStoreAndState = cb;
  void setOnSyncMerchantDataBeforeLeavingMerchantMode(
          Future<void> Function() cb) =>
      _onSyncMerchantDataBeforeLeavingMerchantMode = cb;

  Future<void> _persistMerchantStoreAndState() async {
    if (_onPersistMerchantStoreAndState != null) {
      await _onPersistMerchantStoreAndState!();
    }
  }

  Future<void> _syncMerchantDataBeforeLeavingMerchantMode() async {
    if (_onSyncMerchantDataBeforeLeavingMerchantMode != null) {
      await _onSyncMerchantDataBeforeLeavingMerchantMode!();
    }
  }

  void _hydrateCustomerIdentityFromRestoredData() {
    if ((_customerPhone ?? '').trim().isEmpty && _authPhone != null) {
      _customerPhone = _authPhone!;
    }
    if (_customerName.trim().isNotEmpty) return;

    _customerName = appUserView.fullName ??
        appUserView.email ??
        (hasCompletedMerchantProfile ? merchantStoreName : null) ??
        _customerName;
  }

  /// إذا أصبح الدور النشط تاجراً/مندوباً/سائقاً بعد الاستعادة دون بيانات محمّلة.
  Future<void> _hydrateActiveOperatorIfMissing(String phone) async {
    final role = _userRole;
    if (role == 'merchant' || role == 'admin') {
      if (hasCompletedMerchantProfile) return;
      try {
        final profile = await SupabaseService.loadMerchantProfile(phone);
        if (profile != null &&
            MerchantProfileFields.storeNameOrEmpty(profile).isNotEmpty) {
          _merchantAccountKnown = true;
          _onApplyMerchantSnapshot?.call(profile);
        }
      } catch (error) {
        debugPrint('HYDRATE_MERCHANT_ERROR: $error');
      }
      return;
    }
    if (role == 'delivery') {
      if (hasCourierProfile) return;
      try {
        final bundle = await AccountRepository.instance.fetchRemoteAccount(
          phone,
          includeMerchant: false,
          includeDriver: false,
          includeCourier: true,
          includeMerchantProducts: false,
        );
        final profile = bundle.courierProfile;
        if (profile != null && profile.isNotEmpty) {
          _courierAccountKnown = true;
          _courierProfile = profile;
          _onApplyCourierProfile?.call(profile);
        }
      } catch (error) {
        debugPrint('HYDRATE_COURIER_ERROR: $error');
      }
      return;
    }
    if (role == 'driver') {
      if (hasDriverProfile) return;
      try {
        final profile = await SupabaseService.loadDriverProfile(phone);
        if (profile != null && profile.isNotEmpty) {
          _driverAccountKnown = true;
          _driverProfile = profile;
          _onApplyDriverProfile?.call(profile);
        }
      } catch (error) {
        debugPrint('HYDRATE_DRIVER_ERROR: $error');
      }
    }
  }

  Future<void> _enrichRemoteSessionInBackground(String phone) async {
    final normalizedPhone = _normalizeStoredPhone(phone);
    if (normalizedPhone.isEmpty || !hasPhoneSession) return;
    final activePhone = _trimmedOrNull(_authPhone);
    if (activePhone == null ||
        _normalizeStoredPhone(activePhone) != normalizedPhone) {
      return;
    }

    try {
      if (isCustomer) {
        // كتالوج السوق الكامل ثقيل — لا يُحمَّل مع إثراء الجلسة.
        if (_onRefreshCustomerOrders != null) {
          await _onRefreshCustomerOrders!();
        }
      }
      if (isMerchant && _onRefreshMerchantIncomingOrders != null) {
        await _onRefreshMerchantIncomingOrders!();
      }
      if (isDelivery && _onRefreshCourierOrders != null) {
        await _onRefreshCourierOrders!();
      }
      if ((isDriver || isCustomer) && _onRefreshTaxiRequests != null) {
        await _onRefreshTaxiRequests!();
      }
      await _persistLocalBackup();
      notifyListeners();
    } catch (error) {
      debugPrint('ENRICH_SESSION_ERROR: $error');
    }
  }

  /// تحديث التوكن بعد تجديد الجلسة صامتاً (upgrade-session) — بدون إعادة
  /// بناء الجلسة كاملة. يُستدعى من ApiClient.onSessionRefreshed.
  void applyRefreshedSessionToken(String token) {
    final normalized = _trimmedOrNull(token);
    if (normalized == null) return;
    _sessionToken = normalized;
    SupabaseService.setSessionToken(normalized);
    final phone = _trimmedOrNull(_authPhone);
    if (phone != null) {
      unawaited(
        AccountRepository.instance.persistSession(
          phone: phone,
          token: normalized,
          role: _trimmedOrNull(_userRole),
        ),
      );
    }
  }

  Future<void> persistSessionBackup() => _persistLocalBackup();

  Future<void> _persistLocalBackup() async {
    final phone = _trimmedOrNull(_authPhone);
    if (phone == null) return;
    try {
      final next = _buildLocalBackupSnapshot();
      // لا تمسح ملفات التاجر/المندوب من الكاش إن لم تكن محمّلة في وضع الزبون.
      AccountSnapshot? previous;
      try {
        previous = await AccountRepository.instance.readLocalSnapshot(phone);
      } catch (_) {}
      final merged = AccountSnapshot(
        userRole: _trimmedOrNull(_userRole) ??
            next.userRole ??
            previous?.userRole,
        hasAdminAccess: next.hasAdminAccess,
        accountType: next.accountType ?? previous?.accountType,
        customerName: next.customerName.isNotEmpty
            ? next.customerName
            : (previous?.customerName ?? ''),
        customerPhone: next.customerPhone.isNotEmpty
            ? next.customerPhone
            : (previous?.customerPhone ?? ''),
        customerAddress: next.customerAddress.isNotEmpty
            ? next.customerAddress
            : (previous?.customerAddress ?? ''),
        customerLatitude: next.customerLatitude ?? previous?.customerLatitude,
        customerLongitude:
            next.customerLongitude ?? previous?.customerLongitude,
        customerAvatarRef:
            next.customerAvatarRef ?? previous?.customerAvatarRef,
        darkMode: next.darkMode,
        inAppAlertsEnabled: next.inAppAlertsEnabled,
        driverType: next.driverType ?? previous?.driverType,
        driverProfile: next.driverProfile ?? previous?.driverProfile,
        courierProfile: next.courierProfile ?? previous?.courierProfile,
        merchantStore: next.merchantStore ?? previous?.merchantStore,
        merchantOffers: next.merchantOffers.isNotEmpty
            ? next.merchantOffers
            : (previous?.merchantOffers ?? const []),
        merchantReviews: next.merchantReviews.isNotEmpty
            ? next.merchantReviews
            : (previous?.merchantReviews ?? const []),
        items: next.items.isNotEmpty ? next.items : (previous?.items ?? const []),
        orders: next.orders.isNotEmpty
            ? next.orders
            : (previous?.orders ?? const []),
        addresses: next.addresses.isNotEmpty
            ? next.addresses
            : (previous?.addresses ?? const []),
        favoriteItemIds: next.favoriteItemIds.isNotEmpty
            ? next.favoriteItemIds
            : (previous?.favoriteItemIds ?? const []),
        selectedCategory: next.selectedCategory,
        activeSubCategory: next.activeSubCategory,
        pendingOrderStatusSyncQueue: next.pendingOrderStatusSyncQueue,
        notifications: next.notifications.isNotEmpty
            ? next.notifications
            : (previous?.notifications ?? const []),
        skippedCustomerSetup: next.skippedCustomerSetup,
      );
      if (merged.merchantStore != null &&
          MerchantProfileFields.storeNameOrEmpty(merged.merchantStore)
              .isNotEmpty) {
        _merchantAccountKnown = true;
      }
      if (merged.courierProfile != null &&
          (merged.courierProfile!['name']?.toString().trim().isNotEmpty ??
              false)) {
        _courierAccountKnown = true;
      }
      if (merged.driverProfile != null &&
          (merged.driverProfile!['name']?.toString().trim().isNotEmpty ??
              false)) {
        _driverAccountKnown = true;
      }
      await AccountRepository.instance.writeLocalSnapshot(phone, merged);
      // حدّث آخر دور نشط مع النسخة المحلية (يُستعاد عند فتح التطبيق).
      final roleToSave = _trimmedOrNull(_userRole);
      if (roleToSave != null) {
        await AccountRepository.instance.persistActiveRole(roleToSave);
      }
    } catch (error) {
      debugPrint('LOCAL_BACKUP_SAVE_ERROR: $error');
    }
  }

  AccountSnapshot _buildLocalBackupSnapshot() {
    Map<String, dynamic>? merchantStore;
    Map<String, dynamic>? driverProfile;
    Map<String, dynamic>? courierProfile;
    List<ListItem> items = const [];
    List<ActiveOrder> orders = const [];
    List<String> addresses = const [];
    List<MerchantOffer> merchantOffers = const [];

    if (_onCollectLocalBackupData != null) {
      final extra = _onCollectLocalBackupData!();
      merchantStore = extra['merchantStore'] as Map<String, dynamic>?;
      driverProfile = extra['driverProfile'] as Map<String, dynamic>?;
      courierProfile = extra['courierProfile'] as Map<String, dynamic>?;
      if (extra['items'] is List) items = extra['items'] as List<ListItem>;
      if (extra['orders'] is List) orders = extra['orders'] as List<ActiveOrder>;
      if (extra['addresses'] is List) {
        addresses = (extra['addresses'] as List)
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      if (extra['merchantOffers'] is List) merchantOffers = extra['merchantOffers'] as List<MerchantOffer>;
    }

    return AccountSnapshot(
      userRole: _userRole,
      hasAdminAccess: _hasAdminAccess,
      accountType: _accountType,
      customerName: _customerName,
      customerPhone: _customerPhone ?? '',
      customerAddress: _customerAddress,
      customerLatitude: _customerLatitude,
      customerLongitude: _customerLongitude,
      customerAvatarRef: _customerAvatarBase64,
      merchantStore: merchantStore ?? _buildMerchantStoreFallback(),
      driverProfile: driverProfile,
      courierProfile: courierProfile,
      items: items,
      orders: orders,
      addresses: addresses,
      merchantOffers: merchantOffers,
    );
  }

  Map<String, dynamic>? _buildMerchantStoreFallback() {
    if (_merchantStore != null) return _merchantStore;
    return null;
  }

  Map<String, dynamic> Function()? _onCollectUiState;
  void setOnCollectUiState(Map<String, dynamic> Function() cb) =>
      _onCollectUiState = cb;

  void setOnCollectLocalBackupData(Map<String, dynamic> Function() cb) =>
      _onCollectLocalBackupData = cb;

  // Callbacks لاستعادة البيانات من النسخة المحلية
  void Function(Map<String, dynamic>)? _onApplyMerchantStore;
  void Function(Map<String, dynamic>)? _onApplyDriverProfile;
  void Function(Map<String, dynamic>)? _onApplyCourierProfile;
  void Function(List<ListItem>)? _onApplyLocalBackupItems;
  void Function(List<ActiveOrder>)? _onApplyLocalBackupOrders;
  void Function(List<MerchantOffer>)? _onApplyLocalBackupOffers;

  void setOnApplyMerchantStore(void Function(Map<String, dynamic>) cb) =>
      _onApplyMerchantStore = cb;
  void setOnApplyDriverProfile(void Function(Map<String, dynamic>) cb) =>
      _onApplyDriverProfile = cb;
  void setOnApplyCourierProfile(void Function(Map<String, dynamic>) cb) =>
      _onApplyCourierProfile = cb;
  void setOnApplyLocalBackupItems(void Function(List<ListItem>) cb) =>
      _onApplyLocalBackupItems = cb;
  void setOnApplyLocalBackupOrders(void Function(List<ActiveOrder>) cb) =>
      _onApplyLocalBackupOrders = cb;
  void setOnApplyLocalBackupOffers(void Function(List<MerchantOffer>) cb) =>
      _onApplyLocalBackupOffers = cb;

  // Callbacks لاستقبال بيانات الحزمة البعيدة
  void Function(List<ActiveOrder>)? _onApplyRemoteOrders;
  void Function(List<String>)? _onApplyRemoteAddresses;
  void setOnApplyRemoteOrders(void Function(List<ActiveOrder>) cb) =>
      _onApplyRemoteOrders = cb;
  void setOnApplyRemoteAddresses(void Function(List<String>) cb) =>
      _onApplyRemoteAddresses = cb;

  void Function(List<Map<String, dynamic>>)? _onApplyRemoteProducts;
  void setOnApplyRemoteProducts(void Function(List<Map<String, dynamic>>) cb) =>
      _onApplyRemoteProducts = cb;

  Map<String, dynamic> _buildRemoteState() {
    if (_onCollectUiState != null) {
      return _onCollectUiState!();
    }
    return const {};
  }

  /// إشارة لجمع بيانات النسخ الاحتياطي من جميع الخدمات
  Map<String, dynamic> Function()? _onCollectLocalBackupData;

  void _normalizeDriverProfileForRole() {
    if (_userRole != 'driver' || _driverProfile == null) return;
    final currentServices = _driverProfile?['services'];
    final deliveryEnabled =
        currentServices is Map && currentServices['delivery'] == true;
    _driverProfile = {
      ..._driverProfile!,
      'type': 'taxi',
      'services': {'taxi': true, 'delivery': deliveryEnabled},
    };
  }

  // ── Notification helpers ──────────────────────────────────────
  String _emitNotification({
    required String title,
    required String body,
    required String audience,
    String? orderNumber,
    NotificationCategory category = NotificationCategory.system,
    NotificationPriority priority = NotificationPriority.normal,
    String? eventKey,
  }) {
    return _addNotification(
      title,
      body,
      audience: audience,
      orderNumber: orderNumber,
      category: category,
      priority: priority,
      eventKey: eventKey,
    );
  }

  String _addNotification(
    String title,
    String body, {
    required String audience,
    String? orderNumber,
    NotificationCategory category = NotificationCategory.system,
    NotificationPriority priority = NotificationPriority.normal,
    String? eventKey,
  }) {
    if (eventKey != null) {
      final byKey = _notifications.indexWhere(
        (n) => n.eventKey == eventKey && n.audience == audience,
      );
      if (byKey >= 0) return _notifications[byKey].id;
    }
    final existing = _notifications.indexWhere(
      (n) =>
          n.audience == audience &&
          n.title == title &&
          n.body == body &&
          (orderNumber == null || n.orderNumber == orderNumber),
    );
    if (existing >= 0) return _notifications[existing].id;

    final item = AppNotificationItem(
      id: _generateUuid(),
      title: title,
      body: body,
      audience: audience,
      read: false,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      orderNumber: orderNumber,
      category: category,
      priority: priority,
      eventKey: eventKey,
    );
    _notifications.insert(0, item);
    if (_notifications.length > 200) {
      _notifications.removeRange(200, _notifications.length);
    }
    notifyListeners();
    return item.id;
  }

  List<AppNotificationItem> unreadNotificationsForRole(String role) {
    return _notifications
        .where((n) => n.audience == role && !n.read)
        .toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
  }

  void _queueUnreadPromptForRole(String role) {
    if (unreadNotificationsForRole(role).isEmpty) return;
  }

  // ── Utility methods ─────────────────────────────────────────────
  String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  String _normalizeStoredPhone(String phone) => PhoneUtils.normalize(phone);

  static const Set<String> _platformAdminPhoneCores = {'7744009992'};

  bool _isPlatformAdminPhone(String? phone) {
    final digits = PhoneUtils.digitsOnly(phone ?? '');
    if (digits.isEmpty) return false;
    final core =
        digits.length >= 10 ? digits.substring(digits.length - 10) : digits;
    return _platformAdminPhoneCores.contains(core);
  }

  static String _generateUuid() {
    final rng = math.Random.secure();
    const hex = '0123456789abcdef';
    String seg(int len) =>
        List.generate(len, (_) => hex[rng.nextInt(16)]).join();
    return '${seg(8)}-${seg(4)}-4${seg(3)}-${hex[8 + rng.nextInt(4)]}${seg(3)}-${seg(12)}';
  }
}
