// ignore_for_file: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_messaging_platform_interface/firebase_messaging_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alghaith_app/modules/driver/services/driver_service.dart';
import 'package:alghaith_app/modules/notifications/services/push_notification_service.dart';
import 'package:alghaith_app/modules/taxi/providers/taxi_provider.dart';
import 'package:alghaith_app/modules/taxi/services/driver_presence_service.dart';
import 'package:alghaith_app/modules/taxi/utils/driver_readiness.dart';

class _Driver extends Mock implements DriverService {}

class _Taxi extends Mock implements TaxiProvider {}

class _FakeGeolocator extends GeolocatorPlatform
    with MockPlatformInterfaceMixin {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.always;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      const Stream.empty();

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      Future.error(const LocationServiceDisabledException());
}

class _FakeMessaging extends FirebaseMessagingPlatform
    with MockPlatformInterfaceMixin {
  int tokenDeletes = 0;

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
  }) async =>
      _settings;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const phone = '9647700000000';
  final messaging = _FakeMessaging();

  setUpAll(() {
    setupFirebaseCoreMocks();
    SharedPreferences.setMockInitialValues({});
    FirebaseMessagingPlatform.instance = messaging;
    GeolocatorPlatform.instance = _FakeGeolocator();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => true,
    );
  });

  test('a deferred token save does not lock the driver out', () async {
    var online = false;
    final driver = _Driver();
    final taxi = _Taxi();
    when(() => driver.driverProfile).thenReturn({
      'latitude': 33.3,
      'longitude': 44.4,
      'taxiType': 'economic',
      'available': false,
    });
    when(() => taxi.isOnline).thenAnswer((_) => online);
    when(() => taxi.hydrateOnline(any())).thenAnswer((call) {
      online = call.positionalArguments.first as bool;
    });
    when(() => taxi.setOnline(any(), force: any(named: 'force')))
        .thenAnswer((call) async {
      online = call.positionalArguments.first as bool;
    });
    when(() => taxi.setOnline(any())).thenAnswer((call) async {
      online = call.positionalArguments.first as bool;
    });

    var answer = http.Response('{"success":false,"deferred":true}', 200);
    Future<T> withServer<T>(Future<T> Function() body) => http.runWithClient(
          body,
          () => MockClient((request) async {
            if (request.method == 'PUT' &&
                request.url.path.endsWith('/db/device-token')) {
              return answer;
            }
            return http.Response('{"success":true}', 200);
          }),
        );
    Future<({bool ok, String messageAr})> goOnline() => withServer(
          () => DriverReadiness.requestGoOnline(
            driver: driver,
            taxiProvider: taxi,
            phone: phone,
          ),
        );

    final deferred = await goOnline();
    expect(deferred.ok, isTrue);
    expect(deferred.messageAr, PushBindResult.saveFailedAr);
    expect(online, isTrue);

    // الفحص الدوري أثناء العطل: لا يحذف التوكن، ويبقي التنبيه ظاهراً.
    final deletes = messaging.tokenDeletes;
    final status = await withServer(
      () => DriverReadiness.syncDriverOnlineFromReadiness(
        driver: driver,
        taxiProvider: taxi,
        phone: phone,
      ),
    );
    expect(status.pushTokenOk, isFalse);
    expect(status.issues, [DriverReadinessIssue.pushTokenMissing]);
    expect(messaging.tokenDeletes, deletes);
    expect(online, isTrue);

    // خطأ خادم صريح: الاتصال اليدوي يُرفض كما كان قبل التعديل.
    answer = http.Response('{"message":"x"}', 500);
    expect((await goOnline()).ok, isFalse);
    expect(messaging.tokenDeletes, deletes);

    answer = http.Response('{"token":"token-1"}', 200);
    final saved = await goOnline();
    expect(saved.ok, isTrue);
    expect(saved.messageAr, 'أنت متصل الآن وستصلك إشعارات الطلبات.');

    await withServer(
      () => DriverPresenceService.instance
          .stop(phone: phone, taxiProvider: taxi),
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}
