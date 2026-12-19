// ignore_for_file: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_messaging_platform_interface/firebase_messaging_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alghaith_app/modules/notifications/services/push_notification_inbox.dart';
import 'package:alghaith_app/modules/notifications/services/push_notification_service.dart';

class _FakeMessaging extends FirebaseMessagingPlatform
    with MockPlatformInterfaceMixin {
  static const _settings = NotificationSettings(
    alert: AppleNotificationSetting.enabled,
    announcement: AppleNotificationSetting.enabled,
    authorizationStatus: AuthorizationStatus.authorized,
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

  /// الإشعار الذي فتح التطبيق وهو مغلق.
  @override
  Future<RemoteMessage?> getInitialMessage() async =>
      const RemoteMessage(data: {'eventKey': 'order:1:accepted'});

  @override
  Future<void> setForegroundNotificationPresentationOptions({
    bool alert = false,
    bool badge = false,
    bool sound = false,
  }) async {}

  @override
  Future<NotificationSettings> getNotificationSettings() async => _settings;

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
  }) async =>
      _settings;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var cancels = 0;

  setUpAll(() {
    setupFirebaseCoreMocks();
    SharedPreferences.setMockInitialValues({});
    FirebaseMessagingPlatform.instance = _FakeMessaging();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    // يحاكي بناء الإصدار بلا قواعد Gson: cancel يرمي «Missing type parameter».
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        if (call.method == 'cancel') {
          cancels++;
          throw PlatformException(
              code: 'error', message: 'Missing type parameter.');
        }
        if (call.method == 'initialize') return true;
        return null;
      },
    );
  });

  test('a failing cancel() aborts neither launch tap, resume nor call cancel',
      () async {
    final service = PushNotificationService.instance;
    final opened = <Map<String, dynamic>>[];
    service.setOnNotificationOpened(opened.add);

    await service.initialize();
    expect(opened.single['eventKey'], 'order:1:accepted');
    expect(service.lastInitError, isNull);
    expect(service.hasToken, isTrue);

    final before = cancels;
    await service.onAppResumed();
    await PushNotificationInbox.dismissIncomingCallNotification(
        callLogId: '7');
    // غير منتظَرة: خطأها يجب ألا يطفو كخطأ غير معالج.
    PushNotificationInbox.cancelTaxiRequestNotification('r1');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(cancels, greaterThanOrEqualTo(before + 3));
  });
}
