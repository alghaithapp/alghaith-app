import 'dart:async';

import 'package:flutter/material.dart';

import '../core/storage/app_state_policy.dart';
import '../models/app_notification.dart';
import '../modules/auth/services/auth_service.dart';
import '../modules/notifications/services/notification_hub.dart';
import '../modules/notifications/widgets/in_app_notification_banner.dart';
import '../services/supabase_service.dart';
import 'app_navigation_state.dart';
import 'app_notification_inbox_state.dart';
import 'app_ui_preferences.dart';

/// Shell state: theme, in-app notifications inbox, and deep-link tab routing.
class AppShellProvider extends ChangeNotifier {
  AppShellProvider({AuthService? authService})
      : auth = authService ?? AuthService();
  // لا نُعيد بث Auth هنا — الشاشات تراقب AuthService مباشرة عبر MultiProvider.

  final AuthService auth;

  final AppNavigationState navigation = AppNavigationState();
  final AppUiPreferences ui = AppUiPreferences();
  final AppNotificationInboxState notificationInbox =
      AppNotificationInboxState();

  late final NotificationHub notificationHub =
      NotificationHub(_emitNotification);

  // ── UI / theme ───────────────────────────────────────────────────
  String get lang => ui.lang;
  bool get hasSelectedLanguage => true;
  bool get skippedCustomerSetup => ui.skippedCustomerSetup;

  ThemeMode get themeMode => ui.themeMode;
  bool get darkMode => ui.darkMode;
  bool get inAppAlertsEnabled => ui.inAppAlertsEnabled;

  void setLanguage(String value) {
    ui.setLanguage(value);
    notifyListeners();
  }

  void markSkippedCustomerSetup() {
    ui.skippedCustomerSetup = true;
    notifyListeners();
  }

  Future<void> setDarkMode(bool enabled) async {
    ui.darkMode = enabled;
    notifyListeners();
    await _persistUiState();
  }

  Future<void> toggleDarkMode() => setDarkMode(!ui.darkMode);

  Future<void> setInAppAlertsEnabled(bool enabled) async {
    ui.inAppAlertsEnabled = enabled;
    if (!enabled) {
      notificationInbox.clearUnreadPrompt();
    }
    notifyListeners();
    await _persistUiState();
  }

  void applyRemoteState(Map<String, dynamic> state) {
    ui.applyRemoteState(state);
    notifyListeners();
  }

  Map<String, dynamic> collectUiState() => ui.toRemoteState();

  Future<void> _persistUiState() async {
    final phone = _trimmedOrNull(auth.authPhone);
    if (phone == null) return;
    try {
      await SupabaseService.saveUserState(
        phone,
        AppStatePolicy.stripForRemotePersist(ui.toRemoteState()),
      );
    } catch (error) {
      debugPrint('PERSIST_UI_STATE_ERROR: $error');
    }
  }

  Future<void> persistUiState() => _persistUiState();

  // ── Notifications ────────────────────────────────────────────────
  /// كل الإشعارات المرتبطة بالحساب — لا تُفلتر حسب الدور الحالي.
  List<AppNotificationItem> get notifications {
    if (!auth.hasPhoneSession) return const [];
    final items = List<AppNotificationItem>.from(notificationInbox.items)
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return List.unmodifiable(items);
  }

  int get unreadNotificationCount {
    if (!auth.hasPhoneSession) return 0;
    return notificationInbox.items.where((n) => !n.read).length;
  }

  List<AppNotificationItem> unreadNotificationsForRole(String role) {
    return notificationInbox.unreadForRole(role);
  }

  String? takePendingUnreadPromptRole() {
    return notificationInbox.takePendingUnreadPromptRole();
  }

  String addNotification(
    String title,
    String body, {
    required String audience,
    String? orderNumber,
    NotificationCategory category = NotificationCategory.system,
    NotificationPriority priority = NotificationPriority.normal,
    String? eventKey,
    String? id,
    int? createdAtMs,
  }) {
    final result = notificationInbox.insert(
      title,
      body,
      audience: audience,
      orderNumber: orderNumber,
      category: category,
      priority: priority,
      eventKey: eventKey,
      id: id,
      createdAtMs: createdAtMs,
    );
    notifyListeners();
    _presentInboxBanner(result.id, result.wasAdded);
    return result.id;
  }

  Future<void> syncUserNotificationsFromServer() async {
    final phone = _trimmedOrNull(auth.authPhone);
    if (phone == null || !SupabaseService.isConfigured) return;
    try {
      final rows = await SupabaseService.loadUserNotifications(phone: phone);
      final items = rows
          .map((row) => AppNotificationItem.fromServerMap(row))
          .where((item) => item.id.isNotEmpty)
          .toList();
      final added = notificationInbox.mergeServerItems(items);
      if (added.isNotEmpty) {
        notifyListeners();
        if (inAppAlertsEnabled) {
          final cutoff = DateTime.now().millisecondsSinceEpoch - 120000;
          for (final item in added) {
            if (!item.read && item.createdAtMs >= cutoff) {
              unawaited(showBannerForInboxItem(item));
            }
          }
        }
      }
    } catch (error) {
      debugPrint('SYNC_USER_NOTIFICATIONS_ERROR: $error');
    }
  }

  void ingestAdminBroadcastPush(Map<String, dynamic> data) {
    final audience = notificationAudienceForRole(auth.userRole) ?? 'customer';
    final title = data['title']?.toString().trim().isNotEmpty == true
        ? data['title'].toString().trim()
        : 'رسالة من الإدارة';
    final body = data['body']?.toString().trim() ?? '';
    final eventKey = data['eventKey']?.toString().trim();
    final broadcastId = data['broadcastId']?.toString().trim();
    addNotification(
      title,
      body,
      audience: audience,
      category: NotificationCategory.admin,
      priority: NotificationPriority.normal,
      eventKey: eventKey?.isNotEmpty == true
          ? eventKey
          : (broadcastId?.isNotEmpty == true
              ? 'admin:broadcast:$broadcastId'
              : 'admin:broadcast'),
    );
  }

  void markNotificationRead(String id) {
    if (!notificationInbox.markRead(id)) return;
    notifyListeners();
    final phone = _trimmedOrNull(auth.authPhone);
    if (phone != null && id.contains('-')) {
      unawaited(
        SupabaseService.markUserNotificationsRead(phone: phone, ids: [id]),
      );
    }
  }

  void markAllNotificationsRead() {
    if (!auth.hasPhoneSession) return;
    if (!notificationInbox.markAllRead()) return;
    notifyListeners();
    final phone = _trimmedOrNull(auth.authPhone);
    if (phone != null) {
      unawaited(SupabaseService.markUserNotificationsRead(phone: phone));
    }
  }

  void markNotificationsReadForOrder(String orderNumber, String audience) {
    if (!notificationInbox.markReadForOrder(orderNumber, audience)) return;
    notifyListeners();
  }

  void markNotificationReadByTitleBody(
    String title,
    String body,
    String audience,
  ) {
    if (!notificationInbox.markReadByTitleBody(title, body, audience)) return;
    notifyListeners();
  }

  // ── Navigation ───────────────────────────────────────────────────
  void requestMainShellTab(int index) {
    navigation.requestMainShellTab(index);
    notifyListeners();
  }

  int? takePendingMainTab() => navigation.takePendingMainTab();

  void requestRealEstateCustomerPublish() {
    navigation.requestRealEstateCustomerPublish();
    notifyListeners();
  }

  void clearRealEstateCustomerPublish() {
    navigation.clearRealEstateCustomerPublish();
    notifyListeners();
  }

  bool takePendingRealEstateCustomerPublish() =>
      navigation.takePendingRealEstateCustomerPublish();

  void requestProfessionalCustomerPublish({required String professionId}) {
    navigation.requestProfessionalCustomerPublish(professionId: professionId);
    notifyListeners();
  }

  void clearProfessionalCustomerPublish() {
    navigation.clearProfessionalCustomerPublish();
    notifyListeners();
  }

  bool takePendingProfessionalCustomerPublish() =>
      navigation.takePendingProfessionalCustomerPublish();

  void requestRestaurantCustomerPublish() {
    navigation.requestRestaurantCustomerPublish();
    notifyListeners();
  }

  void clearRestaurantCustomerPublish() {
    navigation.clearRestaurantCustomerPublish();
    notifyListeners();
  }

  bool takePendingRestaurantCustomerPublish() =>
      navigation.takePendingRestaurantCustomerPublish();

  void requestShoppingCustomerPublish({required String subCategoryId}) {
    navigation.requestShoppingCustomerPublish(subCategoryId: subCategoryId);
    notifyListeners();
  }

  void clearShoppingCustomerPublish() {
    navigation.clearShoppingCustomerPublish();
    notifyListeners();
  }

  bool takePendingShoppingCustomerPublish() =>
      navigation.takePendingShoppingCustomerPublish();

  void requestCustomerStoreManage({String mode = 'product'}) {
    navigation.requestCustomerStoreManage(mode: mode);
    notifyListeners();
  }

  void clearCustomerStoreManage() {
    navigation.clearCustomerStoreManage();
    notifyListeners();
  }

  String? takePendingCustomerStoreManage() =>
      navigation.takePendingCustomerStoreManage();

  void requestPharmacyCustomerPublish() {
    navigation.requestPharmacyCustomerPublish();
    notifyListeners();
  }

  void clearPharmacyCustomerPublish() {
    navigation.clearPharmacyCustomerPublish();
    notifyListeners();
  }

  bool takePendingPharmacyCustomerPublish() =>
      navigation.takePendingPharmacyCustomerPublish();

  void requestBeautyCustomerPublish(String subCategory) {
    navigation.requestBeautyCustomerPublish(subCategory);
    notifyListeners();
  }

  void clearBeautyCustomerPublish() {
    navigation.clearBeautyCustomerPublish();
    notifyListeners();
  }

  String? takePendingBeautyCustomerPublish() =>
      navigation.takePendingBeautyCustomerPublish();

  int? takePendingMerchantTab() => navigation.takePendingMerchantTab();

  int? takePendingDeliveryTab() => navigation.takePendingDeliveryTab();

  int? takePendingDriverTab() => navigation.takePendingDriverTab();

  bool takePendingDriverSalaryCashoutOpen() =>
      navigation.takePendingDriverSalaryCashoutOpen();

  void setPendingOrderId(String role, String? orderId) {
    navigation.setPendingOrderId(role, orderId);
  }

  String? takePendingOrderId(String role) =>
      navigation.takePendingOrderId(role);

  void requestTabForRole(String role, int index) {
    navigation.requestTabForRole(role, index);
    notifyListeners();
  }

  /// فتح إشعار من صندوق الإشعارات داخل التطبيق.
  void openNotificationItem(AppNotificationItem item) {
    final eventKey = item.eventKey?.trim() ?? '';
    final orderId = _extractOrderIdFromEventKey(eventKey);
    handleNotificationOpen({
      'eventKey': eventKey,
      'audience': item.audience,
      'role': _normalizeNotificationRole(item.audience),
      if (orderId != null && orderId.isNotEmpty) 'orderId': orderId,
      if (item.orderNumber != null && item.orderNumber!.trim().isNotEmpty)
        'orderNumber': item.orderNumber!.trim(),
    });
  }

  void handleNotificationOpen(Map<String, dynamic> data) {
    final eventKey = data['eventKey']?.toString() ?? '';
    final role = _normalizeNotificationRole(
      data['role']?.toString() ??
          data['audience']?.toString() ??
          auth.userRole ??
          'customer',
    );
    final orderId = data['orderId']?.toString().trim() ??
        _extractOrderIdFromEventKey(eventKey);
    final category = data['category']?.toString().trim().toLowerCase() ?? '';
    final hasOrderId = orderId != null && orderId.isNotEmpty;

    debugPrint(
      'Push: handleNotificationOpen event=$eventKey targetRole=$role orderId=$orderId',
    );

    if (eventKey == 'call:incoming' || eventKey == 'chat:new') {
      return;
    }

    if (eventKey == 'salary_cashout:new_request' ||
        category == 'salary_cashout') {
      if (role == 'driver') {
        requestTabForRole('driver', 1);
        navigation.requestDriverSalaryCashoutOpen();
        notifyListeners();
      }
      return;
    }

    if (hasOrderId) {
      setPendingOrderId(role, orderId);
    }

    if (role == 'driver' &&
        (category == 'delivery' || eventKey.startsWith('driver:')) &&
        (eventKey.contains(':accepted') ||
            eventKey.contains(':picked_up') ||
            eventKey.contains(':on_way') ||
            eventKey.contains(':delivered') ||
            eventKey.contains(':cancelled'))) {
      requestTabForRole('driver', 2);
      return;
    }

    final isNewOrder = eventKey.endsWith(':new') ||
        eventKey.contains('order:new') ||
        eventKey.contains('request:new') ||
        eventKey.contains(':pool_new') ||
        eventKey.contains(':pool_returned');
    final isCancelledOrUpdated = eventKey.contains('order:cancelled') ||
        eventKey.contains('order:updated') ||
        eventKey.contains(':cancel') ||
        eventKey.contains(':cancelled') ||
        eventKey.contains(':rejected') ||
        eventKey.contains(':accepted') ||
        eventKey.contains(':completed') ||
        eventKey.contains(':delivering') ||
        eventKey.contains(':preparing') ||
        eventKey.contains(':adjustment') ||
        eventKey.contains(':picked_up') ||
        eventKey.contains(':on_way') ||
        eventKey.contains(':delivered') ||
        eventKey.contains(':timeout');

    if (isNewOrder) {
      if (role == 'merchant') {
        if (auth.userRole == 'merchant') {
          requestTabForRole('merchant', 1);
        } else {
          // صاحب المتجر بحساب الزبون — افتح إدارة المتجر لا دور التاجر.
          requestCustomerStoreManage(mode: 'product');
        }
      }
      if (role == 'delivery') requestTabForRole('delivery', 1);
      if (role == 'driver') requestTabForRole('driver', 1);
      if (role == 'customer') requestTabForRole('customer', 3);
    } else if (isCancelledOrUpdated) {
      if (role == 'customer') requestTabForRole('customer', 3);
      if (role == 'merchant') {
        if (auth.userRole == 'merchant') {
          requestTabForRole('merchant', 1);
        } else {
          requestCustomerStoreManage(mode: 'product');
        }
      }
      if (role == 'delivery') requestTabForRole('delivery', 1);
      if (role == 'driver') requestTabForRole('driver', 1);
    } else if (eventKey.contains('approval:approved') ||
        eventKey.endsWith(':approved')) {
      if (role == 'merchant') requestTabForRole('merchant', 0);
      if (role == 'delivery') requestTabForRole('delivery', 0);
      if (role == 'driver') requestTabForRole('driver', 0);
    } else if (eventKey.contains('taxi')) {
      if (role == 'driver') requestTabForRole('driver', 1);
      if (role == 'customer') requestTabForRole('customer', 0);
    } else {
      if (role == 'customer') requestTabForRole('customer', 3);
      if (role == 'merchant') {
        if (auth.userRole == 'merchant') {
          requestTabForRole('merchant', 1);
        } else {
          requestCustomerStoreManage(mode: 'product');
        }
      }
      if (role == 'delivery') requestTabForRole('delivery', 1);
      if (role == 'driver') requestTabForRole('driver', 1);
    }
  }

  String _normalizeNotificationRole(String? raw) {
    final role = (raw ?? '').trim().toLowerCase();
    if (role == 'courier') return 'delivery';
    if (role == 'merchant' ||
        role == 'customer' ||
        role == 'delivery' ||
        role == 'driver' ||
        role == 'admin') {
      return role;
    }
    return auth.userRole ?? 'customer';
  }

  void reset() {
    notificationInbox.reset();
    navigation.reset();
    notifyListeners();
  }

  String _emitNotification({
    required String title,
    required String body,
    required String audience,
    String? orderNumber,
    NotificationCategory category = NotificationCategory.system,
    NotificationPriority priority = NotificationPriority.normal,
    String? eventKey,
  }) {
    final result = notificationInbox.insert(
      title,
      body,
      audience: audience,
      orderNumber: orderNumber,
      category: category,
      priority: priority,
      eventKey: eventKey,
    );
    notifyListeners();
    _presentInboxBanner(result.id, result.wasAdded);
    return result.id;
  }

  void _presentInboxBanner(String id, bool wasAdded) {
    if (!wasAdded || !inAppAlertsEnabled) return;
    AppNotificationItem? item;
    for (final candidate in notificationInbox.items) {
      if (candidate.id == id) {
        item = candidate;
        break;
      }
    }
    if (item == null) return;
    unawaited(showBannerForInboxItem(item));
  }

  static const _orderEventActions = {
    'new',
    'cancel_requested',
    'customer_cancelled',
    'adjustment_pending',
    'accepted',
    'preparing',
    'cancel_rejected',
    'cancel_approved',
    'timeout',
    'rejected',
    'adjustment_rejected',
    'adjustment_accepted',
    'cancelled',
    'delivering',
    'completed',
    'picked_up',
    'on_way',
    'delivered',
    'pool_new',
    'pool_returned',
    'courier_accepted',
  };

  String? _extractOrderIdFromEventKey(String eventKey) {
    if (eventKey.isEmpty) return null;
    final parts = eventKey.split(':');
    if (parts.length < 3) return null;
    final candidate = parts[1].trim();
    final action = parts[2].trim();
    if (candidate.isEmpty || candidate.contains(' ')) return null;
    // تجاهل مفاتيح الحساب مثل merchant:07xx:approved
    if (!_orderEventActions.contains(action) && !candidate.contains('-')) {
      return null;
    }
    if (_orderEventActions.contains(action) || candidate.contains('-')) {
      return candidate;
    }
    return null;
  }

  String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}
