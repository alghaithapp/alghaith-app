import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_sound.dart';

class PushNotificationInbox {
  PushNotificationInbox._();

  static Future<void> Function()? onCourierStatusPush;
  static Future<void> Function(Map<String, dynamic> data)? onTaxiStatusPush;
  static Future<void> Function()? onTaxiIncomingPush;

  static const int summaryNotificationId = 900001;
  static const String unreadCountKey = 'push_unread_count';
  static const String inboxItemsKey = 'push_inbox_items';
  static const int maxStoredItems = 40;

  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static bool _pluginReady = false;

  static Future<void> ensureInitialized() async {
    if (_pluginReady) return;

    const androidSettings = AndroidInitializationSettings('@drawable/ic_notification');
    const iosSettings = DarwinInitializationSettings();
    await _localNotifications.initialize(
      const InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      ),
      onDidReceiveNotificationResponse: _onNotificationAction,
    );

    if (Platform.isAndroid) {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        NotificationSound.androidChannel,
      );
      await androidPlugin?.createNotificationChannel(
        NotificationSound.incomingCallAndroidChannel,
      );
      await androidPlugin?.createNotificationChannel(
        NotificationSound.taxiRequestAndroidChannel,
      );
    }

    _pluginReady = true;
  }

  /// تُطلب من الـ main isolate فقط؛ لا تستدعَ داخل FCM background isolate.
  static Future<void> requestAndroidCallPermissions() async {
    if (!Platform.isAndroid) return;
    await ensureInitialized();
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    try {
      // إشعارات عادية فقط — بدون USE_FULL_SCREEN_INTENT (سياسة Google Play).
      await androidPlugin?.requestNotificationsPermission();
    } catch (error) {
      debugPrint('Push: Android notification permission request failed: $error');
    }
  }

  static int _notificationCounter = 0;

  static int _nextNotificationId() {
    _notificationCounter++;
    return DateTime.now().millisecondsSinceEpoch.hashCode ^ _notificationCounter;
  }

  static Future<void> handleIncoming(RemoteMessage message) async {
    await ensureInitialized();

    final title = _readTitle(message);
    final body = _readBody(message);
    final eventKey = message.data['eventKey']?.toString() ?? '';
    final category = message.data['category']?.toString() ?? '';
    final audience = message.data['audience']?.toString() ?? '';
    final requestId = (message.data['orderId'] ?? message.data['requestId'])
            ?.toString()
            .trim() ??
        '';
    final isIncomingCall = eventKey == 'call:incoming';
    final isCancelledCall = eventKey == 'call:cancelled';
    final isTaxiForDriver =
        category == 'taxi' &&
        audience == 'driver' &&
        (eventKey.contains(':pool_new') || eventKey.contains(':pool_returned'));
    final isTaxiForCustomer =
        category == 'taxi' &&
        audience != 'driver' &&
        eventKey.startsWith('taxi:');

    if (isTaxiForDriver && requestId.isNotEmpty) {
      final isAdminCustomer = _isTruthyFlag(message.data['isAdminCustomer']);
      final displayTitle = isAdminCustomer && !title.contains('الإدارة')
          ? (title.trim().isEmpty
              ? 'طلب تكسي من الإدارة'
              : '$title — من الإدارة')
          : title;
      final displayBody = isAdminCustomer && body.trim().isEmpty
          ? 'طلب من إدارة الغيث — افتح التطبيق لعرض التفاصيل.'
          : body;
      // حتى والتطبيق مفتوح: إشعار خارجي في شريط الإشعارات.
      await _showTaxiNotification(
        id: requestId.hashCode,
        title: displayTitle,
        body: displayBody,
        requestId: requestId,
      );
      return;
    }

    if (isTaxiForCustomer) {
      final notifId = _nextNotificationId();
      await _showNotificationWithSound(
        id: notifId,
        title: title,
        body: body,
        payload: requestId,
      );
      await _saveToInbox(title, body, requestId, eventKey);
      return;
    }

    if (isCancelledCall) {
      await dismissIncomingCallNotification(
        threadId: message.data['threadId']?.toString() ?? requestId,
        channelName: message.data['channelName']?.toString(),
        callLogId: message.data['callLogId']?.toString(),
      );
      return;
    }

    if (isIncomingCall) {
      if (message.notification == null) {
        await _showIncomingCallNotification(
          id: incomingCallNotificationId(
            _incomingCallNotificationKey(message.data),
          ),
          title: title,
          body: body,
          payload: _encodeCallPayload(message.data),
        );
      }
      return;
    }

    if (eventKey == 'chat:new') {
      final threadId = message.data['threadId']?.toString() ?? requestId;
      await _showChatNotification(
        id: 'chat:$threadId'.hashCode,
        title: title,
        body: body,
        payload: _encodeChatPayload(message.data),
      );
      return;
    }

    if (body.isEmpty && title == 'الغيث') return;

    final isDeliveryPool =
        category == 'delivery' &&
        requestId.isNotEmpty &&
        (eventKey.contains(':pool_new') || eventKey.contains(':pool_returned'));
    final notifId = _nextNotificationId();
    await _showNotificationWithSound(
      id: notifId,
      title: title,
      body: body,
      payload: isDeliveryPool
          ? 'delivery_order:${jsonEncode({
              'eventKey': eventKey,
              'orderId': requestId,
              'audience': audience,
              'category': 'delivery',
            })}'
          : message.data['orderId'],
    );
    await _saveToInbox(title, body, requestId, eventKey);
  }

  static Future<void> _saveToInbox(String title, String body, String orderId, String eventKey) async {
    final prefs = await SharedPreferences.getInstance();
    final count = (prefs.getInt(unreadCountKey) ?? 0) + 1;
    await prefs.setInt(unreadCountKey, count);

    final items = _readItems(prefs);
    items.insert(0, {
      'title': title,
      'body': body,
      'orderId': orderId,
      'eventKey': eventKey,
      'receivedAt': DateTime.now().toIso8601String(),
    });
    if (items.length > maxStoredItems) {
      items.removeRange(maxStoredItems, items.length);
    }
    await prefs.setString(inboxItemsKey, jsonEncode(items));
  }

  /// إظهار إشعار طلب تكسي خارجي (شريط الإشعارات) حتى والتطبيق مفتوح.
  static Future<void> _showTaxiNotification({
    required int id,
    required String title,
    required String body,
    required String requestId,
  }) async {
    await ensureInitialized();
    if (Platform.isAndroid) {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        NotificationSound.taxiRequestAndroidChannel,
      );
    }

    final safeTitle =
        title.isNotEmpty ? title : '🚕 طلب تكسي جديد';
    final safeBody = body.isNotEmpty
        ? body
        : 'لديك طلب خدمة توصيل، افتح التطبيق لعرض التفاصيل.';

    await _localNotifications.show(
      id,
      safeTitle,
      safeBody,
      NotificationDetails(
        android: AndroidNotificationDetails(
          NotificationSound.taxiRequestChannelId,
          NotificationSound.taxiRequestChannelName,
          channelDescription:
              NotificationSound.taxiRequestAndroidDetails.channelDescription,
          importance: Importance.max,
          priority: Priority.max,
          playSound: true,
          enableVibration: true,
          category: AndroidNotificationCategory.alarm,
          visibility: NotificationVisibility.public,
          ticker: safeTitle,
          onlyAlertOnce: false,
          channelShowBadge: true,
          autoCancel: true,
          styleInformation: BigTextStyleInformation(
            safeBody,
            contentTitle: safeTitle,
            summaryText: 'طلب تكسي',
          ),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
      payload: 'taxi_request:$requestId',
    );

    // تخزين الإشعار في صندوق الإشعارات أيضاً
    final prefs = await SharedPreferences.getInstance();
    final count = (prefs.getInt(unreadCountKey) ?? 0) + 1;
    await prefs.setInt(unreadCountKey, count);
    final items = _readItems(prefs);
    items.insert(0, {
      'title': safeTitle,
      'body': safeBody,
      'orderId': requestId,
      'eventKey': 'driver:$requestId:pool_new',
      'receivedAt': DateTime.now().toIso8601String(),
    });
    if (items.length > maxStoredItems) {
      items.removeRange(maxStoredItems, items.length);
    }
    await prefs.setString(inboxItemsKey, jsonEncode(items));
  }

  /// تنبيه محلي للكابتن عند ظهور طلب جديد (من Push أو من Polling/Realtime).
  static Future<void> alertDriverNewTaxiRequest({
    required String requestId,
    String? title,
    String? body,
    bool isAdminCustomer = false,
  }) async {
    final id = requestId.trim();
    if (id.isEmpty) return;
    final safeTitle = (title ?? '').trim().isNotEmpty
        ? title!.trim()
        : (isAdminCustomer ? '🚕 طلب تكسي من الإدارة' : '🚕 طلب تكسي');
    final safeBody = (body ?? '').trim().isNotEmpty
        ? body!.trim()
        : (isAdminCustomer
            ? 'طلب من إدارة الغيث — افتح التطبيق لعرض التفاصيل.'
            : 'لديك طلب خدمة توصيل، افتح التطبيق لعرض التفاصيل.');
    await _showTaxiNotification(
      id: id.hashCode,
      title: safeTitle,
      body: safeBody,
      requestId: id,
    );
  }

  /// معالج الضغط على الإشعار — فتح نافذة طلب التكسي
  static void _onNotificationAction(NotificationResponse response) {
    final payload = response.payload ?? '';
    if (payload.startsWith('taxi_request:')) {
      final reqId = payload.replaceFirst('taxi_request:', '');
      if (reqId.isNotEmpty) {
        debugPrint('PushAction: فتح طلب تكسي $reqId من الإشعار');
        onTaxiNotificationTapped?.call(reqId);
      }
      return;
    }
    if (payload.startsWith('call:')) {
      try {
        final raw = payload.replaceFirst('call:', '');
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          onIncomingCallTapped?.call(Map<String, dynamic>.from(decoded));
        }
      } catch (error) {
        debugPrint('PushAction: failed to decode call payload: $error');
      }
      return;
    }
    if (payload.startsWith('chat:')) {
      try {
        final raw = payload.replaceFirst('chat:', '');
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          onChatMessageTapped?.call(Map<String, dynamic>.from(decoded));
        }
      } catch (error) {
        debugPrint('PushAction: failed to decode chat payload: $error');
      }
      return;
    }
    if (payload.startsWith('delivery_order:')) {
      try {
        final raw = payload.replaceFirst('delivery_order:', '');
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          onDeliveryNotificationTapped?.call(Map<String, dynamic>.from(decoded));
        }
      } catch (error) {
        debugPrint('PushAction: failed to decode delivery payload: $error');
      }
    }
  }

  static void Function(Map<String, dynamic> data)? onChatMessageTapped;

  /// Callback عندما يضغط السائق على الإشعار لفتح نافذة الطلب
  static void Function(String requestId)? onTaxiNotificationTapped;
  static void Function(Map<String, dynamic> data)? onIncomingCallTapped;
  static void Function(Map<String, dynamic> data)? onDeliveryNotificationTapped;

  static String _encodeCallPayload(Map<String, dynamic> data) {
    return 'call:${jsonEncode({
      'eventKey': 'call:incoming',
      'threadType': data['threadType'] ?? 'order',
      'threadId': data['threadId'] ?? '',
      'channelName': data['channelName'] ?? '',
      'callerName': data['callerName'] ?? '',
      'callerPhone': data['callerPhone'] ?? '',
      'callLogId': data['callLogId'] ?? '',
    })}';
  }

  static String _encodeChatPayload(Map<String, dynamic> data) {
    return 'chat:${jsonEncode({
      'eventKey': 'chat:new',
      'threadType': data['threadType'] ?? 'order',
      'threadId': data['threadId'] ?? '',
      'senderName': data['senderName'] ?? '',
      'senderPhone': data['senderPhone'] ?? '',
    })}';
  }

  static Future<void> _showChatNotification({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    await _localNotifications.show(
      id,
      title.isNotEmpty ? title : 'رسالة جديدة',
      body.isNotEmpty ? body : 'وصلتك رسالة داخل التطبيق',
      NotificationDetails(
        android: NotificationSound.androidDetails,
        iOS: NotificationSound.iosDetails,
      ),
      payload: payload,
    );
  }

  static String _incomingCallNotificationKey(Map<String, dynamic> data) {
    final callLogId = data['callLogId']?.toString().trim() ?? '';
    if (callLogId.isNotEmpty) return 'id:$callLogId';
    final channelName = data['channelName']?.toString().trim() ?? '';
    if (channelName.isNotEmpty) return 'channel:$channelName';
    return 'thread:${data['threadId']?.toString().trim() ?? ''}';
  }

  static int incomingCallNotificationId(String key) {
    return 'call:$key'.hashCode;
  }

  static Future<void> dismissIncomingCallNotification({
    String? threadId,
    String? channelName,
    String? callLogId,
  }) async {
    if (!_pluginReady) return;
    final key = _incomingCallNotificationKey({
      'threadId': threadId,
      'channelName': channelName,
      'callLogId': callLogId,
    });
    if (key.endsWith(':')) return;
    await _localNotifications.cancel(incomingCallNotificationId(key));
  }

  static Future<void> _showIncomingCallNotification({
    required int id,
    required String title,
    required String body,
    required String payload,
  }) async {
    if (Platform.isAndroid) {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        NotificationSound.incomingCallAndroidChannel,
      );
    }

    await _localNotifications.show(
      id,
      title.isNotEmpty ? title : 'مكالمة واردة',
      body.isNotEmpty ? body : 'اضغط للرد',
      NotificationDetails(
        android: AndroidNotificationDetails(
          NotificationSound.incomingCallChannelId,
          NotificationSound.incomingCallChannelName,
          channelDescription:
              NotificationSound.incomingCallAndroidDetails.channelDescription,
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          sound:
              const RawResourceAndroidNotificationSound('alghaith_incoming_call'),
          category: AndroidNotificationCategory.call,
          ongoing: true,
          autoCancel: false,
          ticker: 'مكالمة واردة',
          visibility: NotificationVisibility.public,
          timeoutAfter: 45000,
        ),
        iOS: NotificationSound.incomingCallIosDetails,
      ),
      payload: payload,
    );
  }

  static Future<void> clearUnread() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(unreadCountKey, 0);
    await prefs.remove(inboxItemsKey);
    if (_pluginReady) {
      await _localNotifications.cancel(summaryNotificationId);
    }
  }

  static Future<int> unreadCount() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(unreadCountKey) ?? 0;
  }

  static Future<void> _showNotificationWithSound({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await _localNotifications.show(
      id,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          NotificationSound.channelId,
          NotificationSound.channelName,
          channelDescription: NotificationSound.androidDetails.channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          groupKey: 'alghaith_group',
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: NotificationSound.iosDetails,
      ),
      payload: payload,
    );
  }

  static String _readTitle(RemoteMessage message) {
    final fromData = message.data['title']?.trim();
    if (fromData != null && fromData.isNotEmpty) return fromData;
    return message.notification?.title?.trim() ?? 'الغيث';
  }

  static String _readBody(RemoteMessage message) {
    final fromData = message.data['body']?.trim();
    if (fromData != null && fromData.isNotEmpty) return fromData;
    return message.notification?.body?.trim() ?? '';
  }

  static bool _isTruthyFlag(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final raw = value?.toString().trim().toLowerCase() ?? '';
    return raw == '1' || raw == 'true' || raw == 'yes';
  }

  static List<Map<String, dynamic>> _readItems(SharedPreferences prefs) {
    final raw = prefs.getString(inboxItemsKey);
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Map<String, dynamic>>[];
      return decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    } catch (error) {
      debugPrint('Push inbox decode failed: $error');
      return <Map<String, dynamic>>[];
    }
  }
}
