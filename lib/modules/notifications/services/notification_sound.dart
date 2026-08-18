import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationSound {
  NotificationSound._();

  static const String channelId = 'alghaith_orders_v7';
  static const String channelName = 'طلبات الغيث';

  // ملاحظة: لا نحدد sound هنا عمداً حتى يستخدم أندرويد صوت الإشعارات
  // الافتراضي للنظام على الجهاز بدل صوت مخصص.
  static const AndroidNotificationChannel androidChannel =
      AndroidNotificationChannel(
    channelId,
    channelName,
    description: 'إشعارات الطلبات والتوصيل',
    importance: Importance.high,
    playSound: true,
  );

  static const AndroidNotificationDetails androidDetails =
      AndroidNotificationDetails(
    channelId,
    channelName,
    channelDescription: 'إشعارات الطلبات والتوصيل',
    importance: Importance.high,
    priority: Priority.high,
    playSound: true,
  );

  static const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
    presentSound: true,
    threadIdentifier: 'alghaith_unread',
  );

  // v5: بدون fullScreenIntent للتوافق مع سياسة Google Play.
  static const String incomingCallChannelId = 'alghaith_incoming_calls_v5';
  static const String incomingCallChannelName = 'المكالمات الواردة';

  static const AndroidNotificationChannel incomingCallAndroidChannel =
      AndroidNotificationChannel(
    incomingCallChannelId,
    incomingCallChannelName,
    description: 'رنين المكالمات الصوتية داخل التطبيق',
    importance: Importance.max,
    playSound: true,
    sound: RawResourceAndroidNotificationSound('alghaith_incoming_call'),
  );

  static const AndroidNotificationDetails incomingCallAndroidDetails =
      AndroidNotificationDetails(
    incomingCallChannelId,
    incomingCallChannelName,
    channelDescription: 'رنين المكالمات الصوتية داخل التطبيق',
    importance: Importance.max,
    priority: Priority.max,
    playSound: true,
    sound: RawResourceAndroidNotificationSound('alghaith_incoming_call'),
    category: AndroidNotificationCategory.call,
    ongoing: true,
    autoCancel: false,
  );

  static const DarwinNotificationDetails incomingCallIosDetails =
      DarwinNotificationDetails(
    presentSound: true,
    presentAlert: true,
    presentBadge: true,
    sound: 'alghaith_incoming_call.wav',
    interruptionLevel: InterruptionLevel.timeSensitive,
  );

  // قناة منفصلة لطلبات التكسي — v3: fullScreenIntent لعرض «طلب تكسي» (ليس مكالمة).
  static const String taxiRequestChannelId = 'alghaith_taxi_requests_v3';
  static const String taxiRequestChannelName = 'طلبات التكسي';

  static const AndroidNotificationChannel taxiRequestAndroidChannel =
      AndroidNotificationChannel(
    taxiRequestChannelId,
    taxiRequestChannelName,
    description: 'تنبيهات طلبات التكسي الجديدة للكابتن',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    sound: RawResourceAndroidNotificationSound('alghaith_notify'),
  );

  static const AndroidNotificationDetails taxiRequestAndroidDetails =
      AndroidNotificationDetails(
    taxiRequestChannelId,
    taxiRequestChannelName,
    channelDescription: 'تنبيهات طلبات التكسي الجديدة للكابتن',
    importance: Importance.max,
    priority: Priority.max,
    playSound: true,
    enableVibration: true,
    sound: RawResourceAndroidNotificationSound('alghaith_notify'),
    category: AndroidNotificationCategory.alarm,
    visibility: NotificationVisibility.public,
    ticker: 'طلب تكسي جديد',
    fullScreenIntent: true,
    onlyAlertOnce: false,
    channelShowBadge: true,
    autoCancel: false,
    ongoing: true,
  );
}
