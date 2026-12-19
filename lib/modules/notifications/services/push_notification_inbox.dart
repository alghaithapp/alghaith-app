import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_flavor.dart';
import '../../../core/network/api_client.dart';
import '../../auth/storage/local_session_store.dart';
import '../../taxi/services/taxi_api_service.dart';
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
    // لا ننتظر ensureInitialized: طلب الإذن لا يحتاجها، وفشلها يجب ألا يمنعه.
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    try {
      await androidPlugin?.requestNotificationsPermission();
    } catch (error) {
      debugPrint('Push: Android notification permission request failed: $error');
    }
  }

  static bool get _isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// cancel() قد يرمي بعد أن يزيل الإشعار فعلاً (ذاكرة Gson في نسخة الإصدار)،
  /// فلا يجوز أن يقطع العودة للتطبيق أو فتح الإشعار أو إلغاء المكالمة.
  static Future<void> _safeCancel(int id, {String? tag}) async {
    try {
      await _localNotifications.cancel(id, tag: tag);
    } catch (error) {
      debugPrint('Push: cancel notification failed: $error');
    }
  }

  /// طلبات رفضها الكابتن أو حوّلها أو ألغاها — لا تنبيه عنها بعد ذلك.
  static final Set<String> _declinedDriverRequests = {};

  static bool isDriverDeclined(String requestId) =>
      _declinedDriverRequests.contains(requestId.trim());

  static void markDriverDeclined(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) return;
    _declinedDriverRequests.add(id);
    cancelTaxiRequestNotification(id);
  }

  /// فشل الرفض/التحويل على الخادم — يعود الطلب كما كان.
  static void unmarkDriverDeclined(String requestId) =>
      _declinedDriverRequests.remove(requestId.trim());

  /// مهلة التنبيه المحلي على iOS: إن وصل Push الطلب خلالها فتنبيه النظام يكفي.
  @visibleForTesting
  static Duration iosPushWait = const Duration(seconds: 6);
  static const Duration _driverPushMemory = Duration(seconds: 30);
  static final Map<String, DateTime> _driverPushSeen = {};
  static final Map<String, Timer> _pendingDriverAlerts = {};

  /// وصل Push طلب الكابتن (أو فُتح منه): يُسقط التنبيه المحلي المؤجَّل.
  static void noteDriverTaxiPush(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) return;
    final now = DateTime.now();
    _driverPushSeen
        .removeWhere((_, at) => now.difference(at) > _driverPushMemory);
    _driverPushSeen[id] = now;
    _pendingDriverAlerts.remove(id)?.cancel();
  }

  static final Map<String, DateTime> _recentDriverRequestAlerts = {};

  /// الأجرة تأتي نصاً من Push ورقماً من القائمة — توحَّد قبل المقارنة.
  static String _driverRoundKey(String requestId, Object? fare) =>
      '$requestId|${num.tryParse('${fare ?? ''}')?.toInt() ?? 0}';

  static bool _wasDriverRequestAlertedRecently(String roundKey) {
    final now = DateTime.now();
    _recentDriverRequestAlerts.removeWhere(
      // نافذة قصيرة: الإشعار ومرافقه يصلان خلال ثوانٍ، وإعادة البث بعد التحويل تبقى تُنبِّه.
      (_, at) => now.difference(at) > const Duration(seconds: 20),
    );
    if (_recentDriverRequestAlerts.containsKey(roundKey)) return true;
    _recentDriverRequestAlerts[roundKey] = now;
    return false;
  }

  /// يزيل إشعار النظام العادي لطلب التكسي (بلا أزرار) بعد عرض الإشعار الكامل.
  /// يُكرَّر لأن إشعار النظام قد يصل بعد رسالة البيانات المرافقة.
  static Future<void> _replaceSystemTaxiNotification(String tag) async {
    if (!Platform.isAndroid || tag.isEmpty) return;
    for (final delay in const [
      Duration.zero,
      Duration(seconds: 2),
      Duration(seconds: 5),
    ]) {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      await _safeCancel(0, tag: tag);
    }
  }

  static int _notificationCounter = 0;

  static int _nextNotificationId() {
    _notificationCounter++;
    return DateTime.now().millisecondsSinceEpoch.hashCode ^ _notificationCounter;
  }

  /// هل يعرض النظام نفسه إشعاراً لهذه الرسالة؟ رسالة فيها notification تظهر
  /// تلقائياً والتطبيق في الخلفية (أندرويد وiOS)، وعلى iOS أيضاً والتطبيق مفتوح
  /// (خيارات العرض الأمامي). أندرويد لا يعرضها والتطبيق مفتوح.
  static bool systemShowsBanner(RemoteMessage message, {required bool foreground}) {
    if (message.notification == null) return false;
    if (!foreground) return true;
    return _isIOS;
  }

  static Future<void> handleIncoming(
    RemoteMessage message, {
    bool foreground = false,
  }) async {
    await ensureInitialized();
    final systemShows = systemShowsBanner(message, foreground: foreground);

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
    // رفع الأجرة بلا وسم ولا رسالة مرافقة: في خلفية أندرويد يبقى إشعار النظام
    // وحده (إشعار محلي فوقه يكرّره ولا يمكن استبداله).
    final isHurryBump = eventKey == 'taxi:hurry_bump';
    final isTaxiForDriver =
        category == 'taxi' &&
        audience == 'driver' &&
        (eventKey.contains(':pool_new') ||
            eventKey.contains(':pool_returned') ||
            (isHurryBump && (_isIOS || foreground || !systemShows)));
    final isTaxiForCustomer =
        category == 'taxi' &&
        audience != 'driver' &&
        eventKey.startsWith('taxi:');

    if (isTaxiForDriver && requestId.isNotEmpty) {
      // رسالة البيانات المرافقة لأندرويد فقط — iOS يعرض تنبيه APNs بنفسه.
      final isCompanion = _isTruthyFlag(message.data['companion']);
      if (isCompanion && !Platform.isAndroid) return;
      // iOS: تنبيه النظام ظاهر أصلاً — إشعار محلي فوقه يكرّره.
      if (_isIOS && systemShows) {
        noteDriverTaxiPush(requestId);
        return;
      }
      final systemTag =
          (message.data['systemNotificationTag'] ?? 'taxi_req_$requestId')
              .toString();
      // الإشعار العادي + المرافق قد يصلان معاً والتطبيق مفتوح — تنبيه واحد فقط.
      // رفع الأجرة جولة جديدة ولو خلال ثوانٍ، فمفتاحها يشمل الأجرة.
      // والتطبيق مفتوح لا ننتظر الإزالة المؤجلة حتى لا تتأخر نافذة الطلب.
      Future<void> replaceSystem() async {
        final replacing = _replaceSystemTaxiNotification(systemTag);
        if (foreground) {
          unawaited(replacing);
        } else {
          await replacing;
        }
      }

      final roundKey = _driverRoundKey(requestId, message.data['fare']);
      if (isDriverDeclined(requestId) ||
          _wasDriverRequestAlertedRecently(roundKey)) {
        await replaceSystem();
        return;
      }
      final isAdminCustomer = _isTruthyFlag(message.data['isAdminCustomer']);
      final displayTitle = isAdminCustomer &&
              !title.contains('الادمن') &&
              !title.contains('الإدارة')
          ? (title.trim().isEmpty
              ? '🚕 الادمن'
              : '$title — الادمن')
          : title;
      var displayBody = isAdminCustomer && body.trim().isEmpty
          ? 'طلب الادمن — افتح التطبيق لعرض التفاصيل.'
          : body;
      final awayLabel =
          (message.data['driverAwayLabel'] ?? '').toString().trim();
      if (awayLabel.isNotEmpty && !displayBody.contains('يبعد عنك')) {
        displayBody = displayBody.trim().isEmpty
            ? awayLabel
            : '$awayLabel · $displayBody';
      }
      // حتى والتطبيق مفتوح: إشعار خارجي في شريط الإشعارات.
      await _showTaxiNotification(
        id: requestId.hashCode,
        title: displayTitle,
        body: displayBody,
        requestId: requestId,
        requestData: taxiRequestDataFromMessageData(message.data, requestId),
      );
      await replaceSystem();
      return;
    }

    if (isTaxiForCustomer) {
      const externalEvents = {
        'taxi:driver_accepted',
        'taxi:driver_arrived',
        'taxi:trip_completed',
        'taxi:trip_cancelled',
        'taxi:cancel_approved',
      };
      if (!externalEvents.contains(eventKey)) {
        return;
      }
      if (!systemShows) {
        final notifId = eventKey.hashCode ^
            (requestId.isNotEmpty ? requestId.hashCode : _nextNotificationId());
        await _showCustomerTaxiStatusNotification(
          id: notifId.abs() % 2147483647,
          title: title,
          body: body,
          eventKey: eventKey,
          requestId: requestId,
          payload: _encodePushPayload(message.data),
        );
      }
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
      // تطبيق الكابتن بلا مكالمات داخلية — لا رنين لمكالمة لا يمكن الرد عليها.
      if (AppFlavor.isCaptain) return;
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
      if (systemShows) return;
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
    // إشعار فيه notification: يعرضه النظام في الخلفية، والبانر الداخلي في المقدمة.
    if (message.notification == null) {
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
            : _encodePushPayload(message.data),
      );
    }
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
  static double _toDoubleOrZero(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString().trim() ?? '') ?? 0;
  }

  static int _toIntOrZero(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString().trim() ?? '') ?? 0;
  }

  /// تحويل بيانات رسالة FCM إلى خريطة متوافقة مع TaxiRequest.fromMap.
  /// عامة — تُستخدم عند فتح التطبيق من إشعار (FCM) للعرض الفوري.
  static Map<String, dynamic>? taxiRequestDataFromMessageData(
    Map<String, dynamic> data,
    String requestId,
  ) {
    final id = requestId.trim().isNotEmpty
        ? requestId.trim()
        : (data['id'] ?? data['requestId'] ?? data['orderId'] ?? '')
            .toString()
            .trim();
    if (id.isEmpty) return null;

    final pickupAddress = (data['pickupAddress']?.toString() ?? '').trim();
    final dropoffAddress = (data['dropoffAddress']?.toString() ?? '').trim();
    final pickupLat = _toDoubleOrZero(data['pickupLat']);
    final pickupLng = _toDoubleOrZero(data['pickupLng']);
    final dropoffLat = _toDoubleOrZero(data['dropoffLat']);
    final dropoffLng = _toDoubleOrZero(data['dropoffLng']);
    final hasCoords = pickupLat != 0 ||
        pickupLng != 0 ||
        dropoffLat != 0 ||
        dropoffLng != 0;
    final hasAddress = pickupAddress.isNotEmpty || dropoffAddress.isNotEmpty;

    // حتى مع بيانات جزئية نُرجع خريطة كافية للعرض الفوري عند فتح الإشعار.
    return {
      'id': id,
      'requestId': id,
      'requestNumber': (data['requestNumber']?.toString() ?? '').trim(),
      'customerName': (data['customerName']?.toString() ?? '').trim(),
      'pickupAddress': hasAddress
          ? pickupAddress
          : (hasCoords
              ? '${pickupLat.toStringAsFixed(5)}, ${pickupLng.toStringAsFixed(5)}'
              : ''),
      'dropoffAddress': dropoffAddress,
      'pickupLat': pickupLat,
      'pickupLng': pickupLng,
      'dropoffLat': dropoffLat,
      'dropoffLng': dropoffLng,
      'distanceKm': _toDoubleOrZero(data['distanceKm']),
      'taxiType': (data['taxiType']?.toString() ?? 'economic').trim(),
      'fare': _toIntOrZero(data['fare']),
      'fareEconomic': _toIntOrZero(data['fareEconomic']),
      'fareSuper': _toIntOrZero(data['fareSuper']),
      'noteAr': (data['noteAr']?.toString() ?? '').trim(),
      'isAdminCustomer': _isTruthyFlag(data['isAdminCustomer']),
      'createdViaAdmin': _isTruthyFlag(data['createdViaAdmin']),
      'serviceKind': (data['serviceKind']?.toString() ?? '').trim(),
      'tripType': (data['tripType']?.toString() ?? 'one_way').trim(),
      'statusKey': (data['statusKey']?.toString() ?? 'pending').trim(),
      'statusAr': (data['statusAr']?.toString() ?? 'بانتظار سائق').trim(),
      'createdAt': (data['createdAt']?.toString() ?? '').trim(),
      'priorityCaptainPhone':
          (data['priorityCaptainPhone']?.toString() ?? '').trim(),
      'priorityExclusiveUntil':
          (data['priorityExclusiveUntil']?.toString() ?? '').trim(),
      'priorityRadarOpened': _isTruthyFlag(data['priorityRadarOpened']),
    };
  }

  /// ترميز payload الإشعار ببيانات الطلب كاملة للعرض الفوري عند الفتح.
  static String _encodeTaxiPayload(Map<String, dynamic>? data, String requestId) {
    final map = data ?? {'id': requestId, 'requestId': requestId};
    return 'taxi_request:${jsonEncode(map)}';
  }

  static Future<void> _showTaxiNotification({
    required int id,
    required String title,
    required String body,
    required String requestId,
    Map<String, dynamic>? requestData,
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

    final actions = Platform.isAndroid
        ? <AndroidNotificationAction>[
            const AndroidNotificationAction(
              'taxi_accept',
              'قبول',
              showsUserInterface: true,
              cancelNotification: true,
            ),
            const AndroidNotificationAction(
              'taxi_reject',
              'رفض',
              showsUserInterface: true,
              cancelNotification: true,
            ),
          ]
        : null;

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
          sound: NotificationSound.taxiRequestAndroidDetails.sound,
          category: AndroidNotificationCategory.alarm,
          visibility: NotificationVisibility.public,
          ticker: safeTitle,
          ongoing: Platform.isAndroid,
          onlyAlertOnce: false,
          channelShowBadge: true,
          autoCancel: !Platform.isAndroid,
          actions: actions,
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
      payload: _encodeTaxiPayload(requestData, requestId),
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
    Map<String, dynamic>? requestData,
  }) async {
    final id = requestId.trim();
    if (id.isEmpty || isDriverDeclined(id)) return;
    final safeTitle = (title ?? '').trim().isNotEmpty
        ? title!.trim()
        : (isAdminCustomer ? '🚕 الادمن' : '🚕 طلب تكسي');
    final safeBody = (body ?? '').trim().isNotEmpty
        ? body!.trim()
        : (isAdminCustomer
            ? 'طلب الادمن — افتح التطبيق لعرض التفاصيل.'
            : 'لديك طلب خدمة توصيل، افتح التطبيق لعرض التفاصيل.');
    Future<void> show() => _showTaxiNotification(
          id: id.hashCode,
          title: safeTitle,
          body: safeBody,
          requestId: id,
          requestData: requestData,
        );
    if (!_isIOS) {
      // يُسجَّل حتى لا يعيد الـ Push المتأخر صوت التنبيه نفسه.
      _wasDriverRequestAlertedRecently(
        _driverRoundKey(id, requestData?['fare']),
      );
      await show();
      return;
    }
    // iOS: القائمة/السوكيت تسبق APNs عادةً، والتنبيهان معاً يصلان الكابتن
    // مرتين. ننتظر قليلاً، ويبقى المحلي احتياطاً إن لم يصل Push.
    _pendingDriverAlerts.remove(id)?.cancel();
    final seenAt = _driverPushSeen[id];
    if (seenAt != null &&
        DateTime.now().difference(seenAt) <= _driverPushMemory) {
      return;
    }
    _pendingDriverAlerts[id] = Timer(iosPushWait, () async {
      _pendingDriverAlerts.remove(id);
      try {
        await show();
      } catch (error) {
        debugPrint('Push: delayed taxi alert failed: $error');
      }
    });
  }

  /// يُستدعى عند نتيجة قبول/رفض من زر الإشعار — يحدّث الواجهة.
  static void Function(String requestId, bool accepted, bool success)? onTaxiRequestAction;

  /// استخراج معرّف الطلب من payload الإشعار (يدعم JSON و الصيغة القديمة).
  static String _taxiRequestIdFromPayload(String payload) {
    final decoded = _decodeTaxiPayload(payload);
    if (decoded != null) {
      return (decoded['id'] ?? decoded['requestId'] ?? '').toString().trim();
    }
    return payload.replaceFirst('taxi_request:', '').trim();
  }

  /// فك ترميز بيانات الطلب من payload الإشعار (JSON).
  static Map<String, dynamic>? _decodeTaxiPayload(String payload) {
    if (!payload.startsWith('taxi_request:')) return null;
    final raw = payload.replaceFirst('taxi_request:', '');
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  /// معالج الضغط على الإشعار — فتح نافذة طلب التكسي
  static void _onNotificationAction(NotificationResponse response) {
    final payload = response.payload ?? '';
    final actionId = response.actionId ?? '';

    // أزرار قبول/رفض داخل إشعار طلب التكسي
    if (actionId == 'taxi_accept' && payload.startsWith('taxi_request:')) {
      final reqId = _taxiRequestIdFromPayload(payload);
      if (reqId.isNotEmpty) {
        debugPrint('PushAction: قبول الطلب $reqId من زر الإشعار');
        _handleTaxiAction(reqId, accepted: true);
      }
      return;
    }
    if (actionId == 'taxi_reject' && payload.startsWith('taxi_request:')) {
      final reqId = _taxiRequestIdFromPayload(payload);
      if (reqId.isNotEmpty) {
        debugPrint('PushAction: رفض الطلب $reqId من زر الإشعار');
        _handleTaxiAction(reqId, accepted: false);
      }
      return;
    }

    if (payload.startsWith('taxi_request:')) {
      final decoded = _decodeTaxiPayload(payload);
      if (decoded != null) {
        debugPrint('PushAction: فتح طلب تكسي ${decoded['id']} من الإشعار');
        onTaxiNotificationTapped?.call(decoded);
      } else {
        final reqId = _taxiRequestIdFromPayload(payload);
        if (reqId.isNotEmpty) {
          debugPrint('PushAction: فتح طلب تكسي $reqId من الإشعار (قديم)');
          onTaxiNotificationTapped?.call({'id': reqId, 'requestId': reqId});
        }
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
      return;
    }
    if (payload.startsWith(_pushPayloadPrefix)) {
      try {
        final decoded = jsonDecode(payload.substring(_pushPayloadPrefix.length));
        if (decoded is Map) {
          onPushPayloadTapped?.call(Map<String, dynamic>.from(decoded));
        }
      } catch (error) {
        debugPrint('PushAction: failed to decode push payload: $error');
      }
    }
  }

  static const String _pushPayloadPrefix = 'push:';

  /// بيانات رسالة FCM كاملة داخل payload الإشعار المحلي — حتى يوجَّه الضغط عليه
  /// كما يوجَّه الضغط على إشعار النظام.
  static String _encodePushPayload(Map<String, dynamic> data) {
    final clean = <String, String>{};
    data.forEach((key, value) {
      if (value != null) clean[key] = value.toString();
    });
    return '$_pushPayloadPrefix${jsonEncode(clean)}';
  }

  /// الضغط على إشعار محلي عام (طلب، حالة رحلة...) — يوجَّه مثل إشعار النظام.
  static void Function(Map<String, dynamic> data)? onPushPayloadTapped;

  static bool _launchNotificationConsumed = false;

  /// إشعار محلي فتح التطبيق وهو مغلق تماماً: onDidReceiveNotificationResponse
  /// لا يُستدعى لهذا الضغط، فنقرؤه هنا مرة واحدة بعد جاهزية الواجهة.
  static Future<void> consumeLaunchNotification() async {
    if (_launchNotificationConsumed) return;
    _launchNotificationConsumed = true;
    try {
      await ensureInitialized();
      final details = await _localNotifications.getNotificationAppLaunchDetails();
      final response = details?.notificationResponse;
      if (details?.didNotificationLaunchApp != true || response == null) return;
      _onNotificationAction(response);
    } catch (error) {
      debugPrint('PushAction: launch notification read failed: $error');
    }
  }

  /// تنفيذ قبول/رفض الطلب مباشرة من زر الإشعار — حتى لو التطبيق في الخلفية.
  static Future<void> _handleTaxiAction(String requestId, {required bool accepted}) async {
    var success = false;
    try {
      // استعادة الجلسة المخزنة لتتمكن من استدعاء API
      final session = await LocalSessionStore.instance.readSession();
      if (session != null && session.token != null && session.token!.isNotEmpty) {
        ApiClient.instance.setSessionToken(session.token);
      } else {
        debugPrint('PushAction: لا توجد جلسة مخزنة لتنفيذ القبول/الرفض.');
        onTaxiRequestAction?.call(requestId, accepted, false);
        return;
      }

      if (accepted) {
        await TaxiApiService.acceptRequest(requestId);
      } else {
        markDriverDeclined(requestId);
        await TaxiApiService.rejectRequest(requestId);
      }
      success = true;
      debugPrint('PushAction: نجح ${accepted ? 'قبول' : 'رفض'} الطلب $requestId');
      // أزل إشعار الطلب من الشريط بعد القبول/الرفض.
      cancelTaxiRequestNotification(requestId);
    } catch (error) {
      if (!accepted) unmarkDriverDeclined(requestId);
      debugPrint('PushAction: فشل ${accepted ? 'قبول' : 'رفض'} الطلب $requestId: $error');
    }
    onTaxiRequestAction?.call(requestId, accepted, success);
  }

  static void Function(Map<String, dynamic> data)? onChatMessageTapped;

  /// إزالة إشعار طلب التكسي من شريط الإشعارات (عند القبول/الإلغاء/انتهاء الصلاحية).
  static void cancelTaxiRequestNotification(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) return;
    _pendingDriverAlerts.remove(id)?.cancel();
    unawaited(_safeCancel(id.hashCode));
    // إشعار النظام العادي إن بقي (لم يستيقظ التطبيق لاستبداله).
    if (Platform.isAndroid) {
      unawaited(_safeCancel(0, tag: 'taxi_req_$id'));
    }
  }

  /// Callback عندما يضغط السائق على الإشعار لفتح نافذة الطلب.
  /// يحمل بيانات الطلب كاملة للعرض الفوري دون انتظار الخادم.
  static void Function(Map<String, dynamic> data)? onTaxiNotificationTapped;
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
    await _safeCancel(incomingCallNotificationId(key));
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
      await _safeCancel(summaryNotificationId);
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
      title.isNotEmpty ? title : 'الغيث',
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          NotificationSound.channelId,
          NotificationSound.channelName,
          channelDescription: NotificationSound.androidDetails.channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: NotificationSound.iosDetails,
      ),
      payload: payload,
    );
  }

  static Future<void> _showCustomerTaxiStatusNotification({
    required int id,
    required String title,
    required String body,
    required String eventKey,
    required String requestId,
    String? payload,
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
    final safeTitle = title.isNotEmpty ? title : 'تحديث رحلة التكسي';
    final safeBody = body.isNotEmpty ? body : 'لديك تحديث على رحلة التكسي.';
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
          tag: '$eventKey:$requestId',
          groupKey: 'taxi_customer_$requestId',
          onlyAlertOnce: false,
          autoCancel: true,
          visibility: NotificationVisibility.public,
          styleInformation: BigTextStyleInformation(
            safeBody,
            contentTitle: safeTitle,
          ),
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
          threadIdentifier: requestId.isNotEmpty
              ? 'taxi-trip-$requestId'
              : 'taxi-customer-status',
        ),
      ),
      payload: payload ?? requestId,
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
