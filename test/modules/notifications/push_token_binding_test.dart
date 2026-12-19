// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';

import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_messaging_platform_interface/firebase_messaging_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alghaith_app/modules/notifications/services/push_notification_service.dart';

class _FakeMessaging extends FirebaseMessagingPlatform
    with MockPlatformInterfaceMixin {
  int permissionRequests = 0;
  int tokenDeletes = 0;
  bool failPermissionRequest = false;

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

  @override
  Future<void> deleteToken() async => tokenDeletes++;

  @override
  Future<RemoteMessage?> getInitialMessage() async => null;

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
  }) async {
    permissionRequests++;
    if (failPermissionRequest) {
      throw PlatformException(code: 'permission_request_in_progress');
    }
    return _settings;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const phone = '9647700000000';
  const pendingKey = 'pending_fcm_token';
  final messaging = _FakeMessaging();
  var uploads = 0;
  late http.Response Function() uploadAnswer;

  http.Response saved() =>
      http.Response('{"phone":"$phone","token":"token-1"}', 200);
  http.Response deferred(bool success) =>
      http.Response(jsonEncode({'success': success, 'deferred': true}), 200);

  Future<T> withServer<T>(Future<T> Function() body) => http.runWithClient(
        body,
        () => MockClient((request) async {
          if (request.method == 'PUT' &&
              request.url.path.endsWith('/db/device-token')) {
            uploads++;
            return uploadAnswer();
          }
          if (request.url.path.endsWith('/db/device-token/status')) {
            return http.Response(
                '{"hasToken":true,"tokens":["token-1"]}', 200);
          }
          return http.Response('{"success":true}', 200);
        }),
      );

  Future<String?> pendingToken() async =>
      (await SharedPreferences.getInstance()).getString(pendingKey);

  setUpAll(() {
    setupFirebaseCoreMocks();
    SharedPreferences.setMockInitialValues({});
    FirebaseMessagingPlatform.instance = messaging;
    // يحاكي بناء الإصدار الذي حُذفت أيقونته: initialize ترمي invalid_icon.
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => throw PlatformException(code: 'invalid_icon'),
    );
  });

  // خدمة واحدة بحالة مشتركة: الخطوات متسلسلة عمداً.
  test('permission is requested and the token counts only once saved',
      () async {
    final service = PushNotificationService.instance;

    // فشل الإشعارات المحلية لا يمنع طلب الإذن ولا جاهزية الخدمة.
    messaging.failPermissionRequest = true;
    await withServer(service.initialize);
    expect(messaging.permissionRequests, 1);
    expect(service.isAvailable, isTrue);

    // تعذّر طلب الإذن عند التهيئة ← يُعاد عند ربط المستخدم.
    messaging.failPermissionRequest = false;

    // خادم قديم يقول success مع deferred: لم يُحفظ شيء.
    uploadAnswer = () => deferred(true);
    expect(await withServer(() => service.ensureUserBinding(phone)), isFalse);
    expect(messaging.permissionRequests, 2);
    expect(await pendingToken(), 'token-1');

    uploadAnswer = () => deferred(false);
    expect(await withServer(() => service.ensureUserBinding(phone)), isFalse);
    expect(messaging.permissionRequests, 2);

    // إعادة الربط أثناء التأجيل: لا حذف للتوكن ولا فتح للإعدادات.
    final rebind = await withServer(() => service.forceRebindForUser(phone));
    expect(rebind.ok, isFalse);
    expect(rebind.deferred, isTrue);
    expect(rebind.openSettings, isFalse);
    expect(messaging.tokenDeletes, 0);

    uploadAnswer = () => http.Response('{"message":"x"}', 500);
    expect(await withServer(() => service.ensureUserBinding(phone)), isFalse);
    expect(await pendingToken(), 'token-1');

    final failed = await withServer(() => service.forceRebindForUser(phone));
    expect(failed.ok, isFalse);
    expect(failed.deferred, isFalse);
    expect(messaging.tokenDeletes, 0);

    // عاد الخادم: يُرفع المعلّق ويُمسح.
    uploadAnswer = saved;
    expect(await withServer(() => service.ensureUserBinding(phone)), isTrue);
    expect(await pendingToken(), isNull);

    // تأكيد حديث — لا رفع جديد.
    final before = uploads;
    expect(await withServer(() => service.ensureUserBinding(phone)), isTrue);
    expect(uploads, before);

    // والخادم سليم يعود «إصلاح» ليجدّد التوكن كما كان.
    final ok = await withServer(() => service.forceRebindForUser(phone));
    expect(ok.ok, isTrue);
    expect(messaging.tokenDeletes, 1);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
