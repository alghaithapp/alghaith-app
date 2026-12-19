// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alghaith_app/modules/notifications/services/push_notification_inbox.dart';
import 'package:alghaith_app/modules/taxi/models/taxi_request.dart';
import 'package:alghaith_app/modules/taxi/providers/taxi_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final shown = <int>[];
  Future<void> wait() =>
      Future<void>.delayed(const Duration(milliseconds: 200));

  RemoteMessage push(String id, String eventKey, {String fare = '5000'}) =>
      RemoteMessage(
        notification: const RemoteNotification(title: 't', body: 'b'),
        data: {
          'category': 'taxi',
          'audience': 'driver',
          'eventKey': eventKey,
          'requestId': id,
          'orderId': id,
          'fare': fare,
        },
      );

  int showsOf(String id) => shown.where((n) => n == id.hashCode).length;

  setUp(() {
    shown.clear();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        if (call.method == 'show') {
          shown.add((call.arguments as Map)['id'] as int);
        }
        return call.method == 'initialize' ? true : null;
      },
    );
  });

  test('android: alert is immediate and a fare raise is not swallowed',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    AndroidFlutterLocalNotificationsPlugin.registerWith();

    await PushNotificationInbox.alertDriverNewTaxiRequest(requestId: 'p');
    expect(showsOf('p'), 1);

    Future<void> fg(RemoteMessage m) =>
        PushNotificationInbox.handleIncoming(m, foreground: true);
    await fg(push('h', 'taxi:pool_new'));
    await fg(push('h', 'taxi:pool_new'));
    expect(showsOf('h'), 1);
    await fg(push('h', 'taxi:hurry_bump', fare: '6000'));
    await fg(push('h', 'taxi:hurry_bump', fare: '6000'));
    expect(showsOf('h'), 2);

    // في الخلفية إشعار النظام وحده (بلا وسم يمكن استبداله).
    await PushNotificationInbox.handleIncoming(
        push('bg', 'taxi:hurry_bump', fare: '6000'));
    expect(showsOf('bg'), 0);

    PushNotificationInbox.markDriverDeclined('no');
    await fg(push('no', 'taxi:hurry_bump', fare: '6000'));
    await PushNotificationInbox.alertDriverNewTaxiRequest(requestId: 'no');
    expect(showsOf('no'), 0);
  });

  test('ios: the local alert waits and is dropped when the push arrives',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    IOSFlutterLocalNotificationsPlugin.registerWith();
    PushNotificationInbox.iosPushWait = const Duration(milliseconds: 80);

    // لا Push: يظهر المحلي بعد المهلة.
    await PushNotificationInbox.alertDriverNewTaxiRequest(requestId: 'i1');
    expect(showsOf('i1'), 0);
    await wait();
    expect(showsOf('i1'), 1);

    // Push خلال المهلة.
    await PushNotificationInbox.alertDriverNewTaxiRequest(requestId: 'i2');
    await PushNotificationInbox.handleIncoming(push('i2', 'taxi:pool_new'),
        foreground: true);
    // Push قبل القائمة.
    await PushNotificationInbox.handleIncoming(push('i3', 'taxi:hurry_bump'),
        foreground: true);
    await PushNotificationInbox.alertDriverNewTaxiRequest(requestId: 'i3');
    // أُغلق الطلب خلال المهلة (قبول / أخذه غيره).
    await PushNotificationInbox.alertDriverNewTaxiRequest(requestId: 'i4');
    PushNotificationInbox.cancelTaxiRequestNotification('i4');
    await wait();
    expect(showsOf('i2') + showsOf('i3') + showsOf('i4'), 0);
  });

  test('a taken request returns when pending again; a rejected one never does',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    AndroidFlutterLocalNotificationsPlugin.registerWith();

    var listed = <String>[];
    var rejectStatus = 200;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/incoming-requests')) {
        return http.Response(
          jsonEncode([
            for (final id in listed)
              {'id': id, 'statusKey': 'pending', 'transferCount': 1},
          ]),
          200,
        );
      }
      return http.Response('{}', rejectStatus);
    });

    await http.runWithClient(() async {
      final taxi = TaxiProvider();
      addTearDown(taxi.dispose);
      List<String> ids() => taxi.incomingRequests.map((r) => r.id).toList();

      listed = ['t1'];
      await taxi.fetchIncomingRequests();
      expect(taxi.incomingRequests.single.renewRound, 1);

      taxi.handleIncomingTaken('t1');
      // Push متأخر من الجولة السابقة لا يعيد فتحه.
      expect(
        taxi.injectIncomingRequest(
            TaxiRequest.fromMap({'id': 't1', 'statusKey': 'pending'})),
        isFalse,
      );
      final fresh = <String>[];
      taxi.onNewIncomingRequests = (r) => fresh.addAll(r.map((e) => e.id));
      await taxi.fetchIncomingRequests();
      expect(ids(), ['t1']);
      expect(fresh, ['t1']);

      // الإلغاء الحقيقي يبقى مخفياً.
      taxi.handleIncomingCancelled('t1');
      await taxi.fetchIncomingRequests();
      expect(ids(), isEmpty);

      listed = ['r1'];
      expect(await taxi.rejectRequest('r1'), isTrue);
      await taxi.fetchIncomingRequests();
      expect(ids(), isEmpty);
      expect(PushNotificationInbox.isDriverDeclined('r1'), isTrue);

      // فشل الرفض على الخادم: يعود الطلب كما كان.
      rejectStatus = 500;
      expect(await taxi.rejectRequest('r2'), isFalse);
      expect(PushNotificationInbox.isDriverDeclined('r2'), isFalse);
    }, () => client);
  });
}
