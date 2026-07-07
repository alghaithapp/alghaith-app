import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/storage/app_state_policy.dart';
import '../models/app_notification.dart';
import '../modules/auth/services/auth_service.dart';
import '../modules/notifications/services/notification_hub.dart';
import '../services/supabase_service.dart';
import 'app_navigation_state.dart';
import 'app_notification_inbox_state.dart';
import 'app_ui_preferences.dart';

/// Shell state: theme, in-app notifications inbox, and deep-link tab routing.
class AppShellProvider extends ChangeNotifier {
  AppShellProvider({AuthService? authService})
      : auth = authService ?? AuthService() {
    auth.addListener(notifyListeners);
  }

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
  List<AppNotificationItem> get notifications {
    final audience = auth.userRole;
    if (audience == null) return const [];
    return notificationInbox.forAudience(audience);
  }

  int get unreadNotificationCount {
    final audience = auth.userRole;
    if (audience == null) return 0;
    return notificationInbox.unreadCountFor(audience);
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
    final notificationId = notificationInbox.add(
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
    return notificationId;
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
      if (notificationInbox.mergeServerItems(items)) {
        notifyListeners();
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
    final audience = auth.userRole;
    if (audience == null) return;
    if (!notificationInbox.markAllReadForAudience(audience)) return;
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

  int? takePendingMerchantTab() => navigation.takePendingMerchantTab();

  int? takePendingDeliveryTab() => navigation.takePendingDeliveryTab();

  int? takePendingDriverTab() => navigation.takePendingDriverTab();

  void setPendingOrderId(String role, String? orderId) {
    navigation.setPendingOrderId(role, orderId);
  }

  String? takePendingOrderId(String role) =>
      navigation.takePendingOrderId(role);

  void requestTabForRole(String role, int index) {
    navigation.requestTabForRole(role, index);
    notifyListeners();
  }

  void handleNotificationOpen(Map<String, dynamic> data) {
    final eventKey = data['eventKey']?.toString() ?? '';
    final role = data['role']?.toString() ?? auth.userRole ?? 'customer';
    final orderId = data['orderId']?.toString().trim() ??
        _extractOrderIdFromEventKey(eventKey);
    final hasOrderId = orderId != null && orderId.isNotEmpty;

    debugPrint(
      'Push: handleNotificationOpen event=$eventKey targetRole=$role orderId=$orderId',
    );

    if (eventKey == 'call:incoming') {
      return;
    }

    if (hasOrderId) {
      setPendingOrderId(role, orderId);
    }

    if (eventKey.contains('order:new') || eventKey.contains('request:new')) {
      if (role == 'merchant') requestTabForRole('merchant', 1);
      if (role == 'delivery') requestTabForRole('delivery', 1);
      if (role == 'driver') requestTabForRole('driver', 1);
    } else if (eventKey.contains('order:cancelled') ||
        eventKey.contains('order:updated')) {
      if (role == 'customer') requestTabForRole('customer', 3);
      if (role == 'merchant') requestTabForRole('merchant', 1);
    } else if (eventKey.contains('approval:approved')) {
      if (role == 'merchant') requestTabForRole('merchant', 0);
      if (role == 'delivery') requestTabForRole('delivery', 0);
      if (role == 'driver') requestTabForRole('driver', 0);
    } else if (eventKey.contains('taxi')) {
      if (role == 'driver') requestTabForRole('driver', 1);
      if (role == 'customer') requestTabForRole('customer', 0);
    } else {
      if (role == 'customer') requestTabForRole('customer', 3);
      if (role == 'merchant') requestTabForRole('merchant', 1);
      if (role == 'delivery') requestTabForRole('delivery', 1);
      if (role == 'driver') requestTabForRole('driver', 1);
    }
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
    final id = notificationInbox.add(
      title,
      body,
      audience: audience,
      orderNumber: orderNumber,
      category: category,
      priority: priority,
      eventKey: eventKey,
    );
    notifyListeners();
    return id;
  }

  String? _extractOrderIdFromEventKey(String eventKey) {
    if (eventKey.isEmpty) return null;
    final parts = eventKey.split(':');
    if (parts.length >= 3) {
      final candidate = parts[1].trim();
      if (candidate.isNotEmpty && !candidate.contains(' ')) return candidate;
    }
    return null;
  }

  String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}
