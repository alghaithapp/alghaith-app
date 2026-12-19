// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_messaging_platform_interface/firebase_messaging_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alghaith_app/modules/notifications/services/push_notification_service.dart';

NotificationSettings _settings(AuthorizationStatus status) =>
    NotificationSettings(
      alert: AppleNotificationSetting.enabled,
      announcement: AppleNotificationSetting.enabled,
      authorizationStatus: status,
      badge: AppleNotificationSetting.enabled,
      carPlay: AppleNotificationSetting.enabled,
      lockScreen: AppleNotificationSetting.enabled,
      notificationCenter: AppleNotificationSetting.enabled,
      showPreviews: AppleShowPreviewSetting.always,
      timeSensitive: AppleNotificationSetting.enabled,
      criticalAlert: AppleNotificationSetting.enabled,
      sound: AppleNotificationSetting.enabled,
      providesAppNotificationSettings: AppleNotificationSetting.enabled,
    );

class _FakeMessaging extends FirebaseMessagingPlatform
    with MockPlatformInterfaceMixin {
  int permissionRequests = 0;
  Completer<NotificationSettings>? dialog;
  AuthorizationStatus status = AuthorizationStatus.authorized;

  @override
  FirebaseMessagingPlatform delegateFor({required app}) => this;

  @override
  FirebaseMessagingPlatform setInitialValues({bool? isAutoInitEnabled}) => this;

  @override
  void registerBackgroundMessageHandler(BackgroundMessageHandler handler) {}

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Future<String?> getToken({String? vapidKey}) async => 'token-1';

  @override
  Future<RemoteMessage?> getInitialMessage() async => null;

  @override
  Future<void> setForegroundNotificationPresentationOptions({
    bool alert = false,
    bool badge = false,
    bool sound = false,
  }) async {}

  @override
  Future<NotificationSettings> getNotificationSettings() async =>
      _settings(status);

  /// كالأصلي: طلب ثانٍ والنافذة مفتوحة يرمي.
  bool _open = false;

  @override
  Future<NotificationSettings> requestPermission({
    bool alert = true,
    bool announcement = false,
    bool badge = true,
    bool carPlay = false,
    bool criticalAlert = false,
    bool provisional = false,
    bool sound = true,
    bool providesAppNotificationSettings = false,
  }) async {
    permissionRequests++;
    if (_open) {
      throw PlatformException(
          code: 'x', message: 'A request for permissions is already running');
    }
    final pending = dialog;
    if (pending == null) return _settings(status);
    _open = true;
    try {
      return await pending.future;
    } finally {
      _open = false;
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messaging = _FakeMessaging();

  setUpAll(() {
    setupFirebaseCoreMocks();
    SharedPreferences.setMockInitialValues({});
    FirebaseMessagingPlatform.instance = messaging;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => call.method == 'initialize' ? true : null,
    );
  });

  test('a second permission request joins the open one and never throws',
      () async {
    final service = PushNotificationService.instance;
    await service.initialize();

    final before = messaging.permissionRequests;
    final dialog = messaging.dialog = Completer<NotificationSettings>();
    final first = service.requestNotificationsPermission();
    final second = service.requestNotificationsPermission();
    await Future<void>.delayed(Duration.zero);
    dialog.complete(_settings(AuthorizationStatus.authorized));
    expect(await first, isTrue);
    expect(await second, isTrue);
    expect(messaging.permissionRequests, before + 1);

    // طلب من خارج الخدمة ما زال مفتوحاً: نعود بالحالة الحالية بلا استثناء.
    final other = messaging.dialog = Completer<NotificationSettings>();
    final outside = messaging.requestPermission();
    messaging.status = AuthorizationStatus.denied;
    expect(await service.requestNotificationsPermission(), isFalse);
    other.complete(_settings(AuthorizationStatus.denied));
    await outside;
  });
}
