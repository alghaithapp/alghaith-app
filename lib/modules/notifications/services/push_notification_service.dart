import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../../core/config/app_flavor.dart';
import '../../../firebase_options.dart';
import '../../../services/supabase_service.dart';
import '../../../core/utils/phone_utils.dart';
import '../../taxi/services/taxi_driver_background_sync.dart';
import 'push_notification_inbox.dart';

/// نتيجة محاولة ربط توكن الإشعارات — لعرض رسالة واضحة للمستخدم.
class PushBindResult {
  final bool ok;
  final String messageAr;
  final bool openSettings;

  const PushBindResult({
    required this.ok,
    required this.messageAr,
    this.openSettings = false,
  });
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await AppFlavor.detectFromPackage();
  if (!DefaultFirebaseOptions.isConfigured) return;
  if (Firebase.apps.isEmpty) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } catch (error) {
      final text = error.toString();
      if (!text.contains('duplicate-app')) {
        debugPrint('Push background: Firebase init failed: $error');
        return;
      }
    }
  }
  await PushNotificationInbox.handleIncoming(message);
  await TaxiDriverBackgroundSync.handleBackgroundPush(message);
}

class PushNotificationService {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();

  bool _initialized = false;
  bool _backgroundHandlerRegistered = false;
  bool _messageListenersAttached = false;
  Future<void>? _initInFlight;
  String? _lastInitError;
  String? _currentToken;
  String? _boundPhone;
  DateTime? _lastTokenSelfHealAt;
  // آخر تسجيل ناجح (رقم|توكن) — لا نعيد إرسال التوكن نفسه للخادم كل لحظة.
  String? _lastRegisteredKey;
  DateTime? _lastRegisteredAt;
  static const Duration _registerFreshFor = Duration(minutes: 5);
  // أُبطل التوكن عند الخروج ولم يُسجَّل غيره بعد — خروج ثانٍ لا يفعل شيئاً.
  bool _tokenRevoked = false;

  bool get isAvailable => _initialized;
  String? get boundPhone => _boundPhone;
  String? get lastInitError => _lastInitError;

  Future<void> initialize() async {
    if (_initialized || kIsWeb || !DefaultFirebaseOptions.isConfigured) {
      if (!DefaultFirebaseOptions.isConfigured) {
        debugPrint('Push: Firebase is not configured — external notifications disabled.');
      }
      return;
    }

    // قفل واحد يمنع سباق التهيئة (main + شاشة السائق + زر إصلاح)
    // الذي كان يترك _initialized=false بعد duplicate-app.
    final inFlight = _initInFlight;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final future = _initializeOnce();
    _initInFlight = future;
    try {
      await future;
    } finally {
      if (!_initialized) {
        _initInFlight = null;
      }
    }
  }

  Future<void> _ensureFirebaseApp() async {
    if (Firebase.apps.isNotEmpty) return;
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } on FirebaseException catch (error) {
      if (error.code == 'duplicate-app') return;
      rethrow;
    } catch (error) {
      final text = error.toString();
      if (text.contains('duplicate-app')) return;
      rethrow;
    }
  }

  Future<void> _initializeOnce() async {
    try {
      await _ensureFirebaseApp();

      if (!_backgroundHandlerRegistered) {
        FirebaseMessaging.onBackgroundMessage(
          firebaseMessagingBackgroundHandler,
        );
        _backgroundHandlerRegistered = true;
      }

      final messaging = FirebaseMessaging.instance;

      // المستمعون أولاً: لا يتوقف استقبال الإشعارات أو الضغط عليها إن تأخر
      // المستخدم في الرد على نافذة الإذن أو تأخرت تهيئة الإشعارات المحلية.
      if (!_messageListenersAttached) {
        FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
        FirebaseMessaging.onMessageOpenedApp.listen(_handleOpenedMessage);
        messaging.onTokenRefresh.listen((token) {
          _currentToken = token;
          _lastRegisteredKey = null;
          final phone = _boundPhone;
          if (phone != null && phone.isNotEmpty) {
            unawaited(_registerTokenWithRetry(phone, token));
          }
        });
        PushNotificationInbox.onPushPayloadTapped = _handleOpenedData;
        _messageListenersAttached = true;
      }

      await PushNotificationInbox.ensureInitialized().timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          debugPrint('Push: local notifications init timed out — continuing.');
        },
      );
      await PushNotificationInbox.requestAndroidCallPermissions().timeout(
        const Duration(seconds: 8),
        onTimeout: () {},
      );

      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // نافذة الإذن قد تبقى مفتوحة طويلاً — لا نوقف التهيئة بانتظارها.
      final settings = await messaging
          .requestPermission(
            alert: true,
            badge: true,
            sound: true,
            provisional: false,
          )
          .then<NotificationSettings?>((value) => value)
          .timeout(const Duration(seconds: 12), onTimeout: () => null);
      debugPrint(
        'Push: permission=${settings?.authorizationStatus.name ?? 'pending'}',
      );

      final initialMessage = await messaging.getInitialMessage().timeout(
        const Duration(seconds: 3),
        onTimeout: () => null,
      );
      if (initialMessage != null) {
        await PushNotificationInbox.clearUnread();
        _handleOpenedMessage(initialMessage);
      }

      // اعتبر التهيئة ناجحة قبل جلب التوكن — التوكن يُعاد لاحقاً في الربط.
      _initialized = true;
      _lastInitError = null;
      _currentToken = await _getMessagingTokenWithRetry();
      debugPrint('Push: initialized token=${_currentToken != null}');
    } catch (error) {
      _lastInitError = error.toString();
      debugPrint('Push: initialization failed: $error');
      // إن كان Firebase جاهزاً بالفعل نسمح بمتابعة الربط بدل الحجز الأبدي.
      if (Firebase.apps.isNotEmpty) {
        _initialized = true;
        debugPrint('Push: recovered — Firebase app exists, continuing without full init.');
      }
    }
  }

  Future<void> onAppResumed() async {
    if (!_initialized) return;
    await PushNotificationInbox.clearUnread();
    final phone = _boundPhone?.trim();
    if (phone == null || phone.isEmpty) return;
    try {
      await SupabaseService.markPushInboxOpened(phone: phone);
    } catch (error) {
      debugPrint('Push: failed to mark inbox opened: $error');
    }
  }

  bool get hasToken =>
      _currentToken != null && _currentToken!.trim().isNotEmpty;

  bool get isFirebaseConfigured => DefaultFirebaseOptions.isConfigured;

  Future<bool> areNotificationsAuthorized() async {
    if (kIsWeb || !DefaultFirebaseOptions.isConfigured) return false;
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized) return false;

    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    final status = settings.authorizationStatus;
    return status == AuthorizationStatus.authorized ||
        status == AuthorizationStatus.provisional;
  }

  Future<bool> requestNotificationsPermission() async {
    if (kIsWeb || !DefaultFirebaseOptions.isConfigured) return false;
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized) return false;

    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  /// ربط توكن FCM بالمستخدم مع إعادة المحاولة والتحقق من الخادم.
  Future<bool> ensureUserBinding(String phone) async {
    if (kIsWeb || !DefaultFirebaseOptions.isConfigured) return false;
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized) return false;

    final normalized = PhoneUtils.normalize(phone);
    if (normalized.isEmpty) return false;

    // ثبّت الرقم مبكراً — حتى لو تأخر ظهور التوكن (iOS APNs مثلاً)،
    // معالج onTokenRefresh سيعرف الرقم ويعيد تسجيل التوكن فور وصوله.
    _boundPhone = normalized;

    // سُجّل التوكن نفسه لهذا الرقم قبل قليل — لا داعي لإرساله مجدداً.
    final known = _currentToken;
    final lastAt = _lastRegisteredAt;
    if (known != null &&
        _lastRegisteredKey == '$normalized|$known' &&
        lastAt != null &&
        DateTime.now().difference(lastAt) < _registerFreshFor) {
      return true;
    }

    // احتياط: توكن حُفظ من كود أندرويد الأصلي عند تبديله والتطبيق مقفول.
    // إن فشل تسجيله من الخدمة الأصلية (جلسة قديمة) نعيد تسجيله هنا.
    final pendingToken = await _readNativePendingToken();
    if (pendingToken != null && pendingToken.isNotEmpty) {
      _currentToken = pendingToken;
      _boundPhone = normalized;
      final registered = await _registerToken(normalized, pendingToken);
      if (registered) {
        await _clearNativePendingToken();
        return true;
      }
    }

    for (var attempt = 0; attempt < 3; attempt++) {
      final token = _currentToken ?? await _getMessagingTokenWithRetry();
      if (token == null || token.trim().isEmpty) {
        await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
        continue;
      }
      _currentToken = token;
      _boundPhone = normalized;
      final registered = await _registerToken(normalized, token);
      if (!registered) {
        await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
        continue;
      }
      try {
        await SupabaseService.markPushInboxOpened(phone: normalized);
      } catch (_) {}
      // التحقق من وجود التوكن عند الخادم محدود التكرار — التسجيل (PUT) أعلاه
      // يضمن الحضور؛ GET الدوري ضروري فقط لكشف الحذف من جهة أخرى.
      final lastHeal = _lastTokenSelfHealAt;
      final verifyNow = lastHeal == null ||
          DateTime.now().difference(lastHeal) > const Duration(minutes: 30);
      if (!verifyNow) return true;
      try {
        final status = await SupabaseService.getDeviceTokenStatus(phone: normalized);
        final serverTokens = (status['tokens'] is List)
            ? (status['tokens'] as List)
                  .map((item) => (item ?? '').toString().trim())
                  .where((item) => item.isNotEmpty)
                  .toSet()
            : <String>{};
        final hasToken = status['hasToken'] == true ||
            status['hasToken'] == 1 ||
            status['hasToken']?.toString() == 'true';
        if (hasToken && serverTokens.contains(token)) {
          _lastTokenSelfHealAt = DateTime.now();
          return true;
        }
        // التوكن الحالي غير مسجل عند الخادم (حُذف أو استُبدل بجهاز آخر) —
        // أعد تسجيله فوراً بدل انتظار إعادة تشغيل التطبيق.
        debugPrint('Push: self-heal — re-registering token for $normalized');
        final reRegistered = await _registerToken(normalized, token);
        _lastTokenSelfHealAt = DateTime.now();
        return reRegistered || hasToken;
      } catch (_) {
        return true;
      }
    }
    return hasToken;
  }

  /// إعادة ربط قوية مع رسالة عربية للمستخدم (زر إصلاح عند الكابتن).
  Future<PushBindResult> forceRebindForUser(
    String phone, {
    bool deleteExistingToken = true,
  }) async {
    if (kIsWeb || !DefaultFirebaseOptions.isConfigured) {
      return const PushBindResult(
        ok: false,
        messageAr: 'Firebase غير مُعد في هذا البناء. تواصل مع الدعم.',
      );
    }
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized) {
      final detail = _lastInitError?.trim();
      return PushBindResult(
        ok: false,
        messageAr: detail == null || detail.isEmpty
            ? 'تعذر تهيئة الإشعارات. أعد فتح التطبيق وحاول مجدداً.'
            : 'تعذر تهيئة الإشعارات: $detail',
      );
    }

    final normalized = PhoneUtils.normalize(phone);
    if (normalized.isEmpty) {
      return const PushBindResult(
        ok: false,
        messageAr: 'لا يوجد رقم هاتف في الجلسة. أعد تسجيل الدخول.',
      );
    }

    // 1) إذن الإشعارات أولاً — بدونها أندرويد 13+ لا يعرض شيئاً.
    final permitted = await requestNotificationsPermission();
    if (!Platform.isIOS) {
      try {
        await PushNotificationInbox.requestAndroidCallPermissions();
      } catch (_) {}
    }
    if (!permitted && !await areNotificationsAuthorized()) {
      return const PushBindResult(
        ok: false,
        messageAr:
            'الإشعارات مرفوضة. اسمح بالإشعارات من النافذة، أو فعّلها من إعدادات التطبيق.',
        openSettings: true,
      );
    }

    // 2) جدّد التوكن من Firebase إن لزم.
    if (deleteExistingToken) {
      try {
        await FirebaseMessaging.instance.deleteToken();
      } catch (error) {
        debugPrint('Push: deleteToken failed: $error');
      }
      _currentToken = null;
    }

    String? lastError;
    for (var attempt = 0; attempt < 4; attempt++) {
      final token = await _getMessagingTokenWithRetry();
      if (token == null || token.trim().isEmpty) {
        lastError = 'تعذر الحصول على رمز الجهاز من Firebase';
        await Future<void>.delayed(Duration(milliseconds: 500 * (attempt + 1)));
        continue;
      }
      _currentToken = token;
      _boundPhone = normalized;

      final registered = await _registerToken(normalized, token);
      if (!registered) {
        lastError =
            'تعذر حفظ رمز الجهاز على الخادم. تحقق من الإنترنت ثم حاول مجدداً.';
        await Future<void>.delayed(Duration(milliseconds: 400 * (attempt + 1)));
        continue;
      }

      try {
        await SupabaseService.markPushInboxOpened(phone: normalized);
      } catch (_) {}

      try {
        final status =
            await SupabaseService.getDeviceTokenStatus(phone: normalized);
        final hasToken = status['hasToken'] == true ||
            status['hasToken'] == 1 ||
            status['hasToken']?.toString() == 'true';
        debugPrint(
          'Push: force rebind hasToken=$hasToken count=${status['count']}',
        );
      } catch (error) {
        debugPrint('Push: token status check failed: $error');
      }

      return const PushBindResult(
        ok: true,
        messageAr: 'تم ربط الجهاز بالإشعارات بنجاح.',
      );
    }

    return PushBindResult(
      ok: false,
      messageAr: lastError ??
          'فشل ربط الإشعارات. تأكد من خدمات Google Play والإنترنت ثم حاول مجدداً.',
      openSettings: true,
    );
  }

  Future<bool> bindToUser(String phone) async {
    return ensureUserBinding(phone);
  }

  /// فك ربط الجهاز عند الخروج. [sessionToken] جلسة الحساب الخارج — يُرسل بها
  /// الحذف صراحة لأن الجلسة العامة تُمسح فوراً عند الخروج.
  Future<void> unbindFromUser({String? phone, String? sessionToken}) async {
    final targetPhone = (phone ?? _boundPhone)?.trim();
    _boundPhone = null;
    _lastRegisteredKey = null;
    _lastRegisteredAt = null;
    if (!_initialized || _tokenRevoked) return;
    String? token = _currentToken;
    if (token == null || token.isEmpty) {
      try {
        token = await FirebaseMessaging.instance.getToken().timeout(
              const Duration(seconds: 5),
              onTimeout: () => null,
            );
      } catch (_) {}
    }
    if (targetPhone != null &&
        targetPhone.isNotEmpty &&
        token != null &&
        token.isNotEmpty) {
      try {
        await _deleteTokenOnServer(
          phone: targetPhone,
          token: token,
          sessionToken: sessionToken,
        );
      } catch (error) {
        debugPrint('Push: failed to delete token: $error');
      }
    }
    // إبطال التوكن عند Firebase نفسه: حتى لو فشل الحذف من الخادم (جلسة منتهية
    // أو بلا إنترنت) لا يصل لهذا الجهاز أي إشعار للحساب السابق، ويحذفه الخادم
    // عند أول إرسال. الدخول التالي يأخذ توكناً جديداً.
    try {
      await FirebaseMessaging.instance.deleteToken().timeout(
            const Duration(seconds: 8),
          );
    } catch (error) {
      debugPrint('Push: deleteToken on logout failed: $error');
    }
    _currentToken = null;
    _tokenRevoked = true;
    await _clearNativePendingToken();
  }

  Future<void> _deleteTokenOnServer({
    required String phone,
    required String token,
    String? sessionToken,
  }) async {
    final session = sessionToken?.trim() ?? '';
    final baseUrl = AppConfig.normalizedDatabaseUrl;
    if (session.isEmpty || baseUrl.isEmpty) {
      await SupabaseService.deleteDeviceToken(phone: phone, token: token);
      return;
    }
    final uri = Uri.parse('$baseUrl/db/device-token').replace(
      queryParameters: {'token': token},
    );
    final response = await http.delete(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $session',
      },
    ).timeout(const Duration(seconds: 8));
    if (response.statusCode >= 400) {
      throw Exception('delete device-token ${response.statusCode}');
    }
  }

  Future<String?> _readNativePendingToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('pending_fcm_token');
    } catch (_) {
      return null;
    }
  }

  Future<void> _clearNativePendingToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('pending_fcm_token');
    } catch (_) {}
  }

  Future<bool> _registerToken(String phone, String token) async {
    try {
      await SupabaseService.saveDeviceToken(
        phone: phone,
        token: token,
        platform: _platformLabel() ?? 'unknown',
      );
      await _clearNativePendingToken();
      _lastRegisteredKey = '$phone|$token';
      _lastRegisteredAt = DateTime.now();
      _tokenRevoked = false;
      debugPrint('Push: token registered for $phone');
      return true;
    } catch (error) {
      debugPrint('Push: failed to register token: $error');
      // احتفظ بالتوكن محلياً — يُعاد تسجيله عند أول فرصة
      // (إعادة تشغيل التطبيق / العودة له / المؤقت الدوري).
      await _persistNativePendingToken(token);
      return false;
    }
  }

  /// تسجيل مع إعادة محاولة — يُستخدم عند تبديل التوكن من Firebase
  /// حيث كان الفشل اللحظي (شبكة) يفقد التوكن الجديد نهائياً.
  Future<bool> _registerTokenWithRetry(String phone, String token) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      final registered = await _registerToken(phone, token);
      if (registered) return true;
      await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
    }
    return false;
  }

  Future<void> _persistNativePendingToken(String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pending_fcm_token', token);
    } catch (_) {}
  }

  Future<String?> _getMessagingTokenWithRetry() async {
    final messaging = FirebaseMessaging.instance;
    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        final token = await messaging.getToken().timeout(
          const Duration(seconds: 10),
          onTimeout: () => null,
        );
        if (token != null && token.trim().isNotEmpty) {
          return token;
        }
      } catch (error) {
        debugPrint('Push: token attempt ${attempt + 1} failed: $error');
      }
      if (!kIsWeb && Platform.isIOS) {
        // iOS: لا نتخطى الحصول على التوكن إذا لم يصل APNs بعد —
        // نجرب getToken مباشرة في كل محاولة، ونسجل حالة APNs للتشخيص.
        final apnsToken = await messaging.getAPNSToken().timeout(
          const Duration(seconds: 5),
          onTimeout: () => null,
        );
        debugPrint('Push: iOS APNs token available=${apnsToken != null}');
      }
      await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
    }
    return null;
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    final eventKey = message.data['eventKey']?.toString() ?? '';
    final category = message.data['category']?.toString() ?? '';
    final requestId = message.data['orderId']?.toString() ?? '';

    // طلب موقع حي للرادار — ردّ صامت بموقع طازج، بلا إشعار ولا صندوق وارد.
    if (eventKey == 'taxi:location_ping') {
      unawaited(TaxiDriverBackgroundSync.reportLiveLocation());
      return;
    }

    // المكالمة أولاً — لا تعتمد على معالجة الإشعار المحلي.
    if (eventKey == 'call:incoming' || eventKey == 'call:cancelled') {
      onIncomingCall?.call(Map<String, dynamic>.from(message.data));
    }

    await PushNotificationInbox.handleIncoming(message, foreground: true);

    onForegroundInApp?.call(message);

    if (eventKey == 'chat:new') {
      onChatMessage?.call(Map<String, dynamic>.from(message.data));
    }

    if (category == 'admin' ||
        eventKey.startsWith('admin:broadcast') ||
        eventKey == 'admin:manual_push') {
      onAdminMessage?.call(message);
    }

    if (eventKey.contains(':approved') || eventKey.contains(':rejected')) {
      await PushNotificationInbox.onCourierStatusPush?.call();
    }
    if (category == 'delivery') {
      await PushNotificationInbox.onCourierStatusPush?.call();
    }
    if (category == 'taxi') {
      await PushNotificationInbox.onTaxiStatusPush
          ?.call(Map<String, dynamic>.from(message.data));
      if (eventKey == 'taxi:pool_new') {
        await PushNotificationInbox.onTaxiIncomingPush?.call();
      }
    }

    // للدور driver: إشعار طلب تكسي جديد — اعرض نافذة قبول/رفض
    final audience = message.data['audience']?.toString() ?? '';
    if (audience == 'driver' &&
        (eventKey.contains(':pool_new') || eventKey.contains(':pool_returned')) &&
        requestId.isNotEmpty) {
      // سيتم معالجة طلب التكسي الجديد من خلال الـ Provider
      debugPrint('Push: taxi request $requestId — handled via provider');
    }
  }

  void _handleOpenedMessage(RemoteMessage message) {
    _handleOpenedData(Map<String, dynamic>.from(message.data));
  }

  /// فتح إشعار (نظام أو محلي) — التوجيه نفسه في الحالتين.
  void _handleOpenedData(Map<String, dynamic> data) {
    debugPrint('Push: opened $data');
    unawaited(PushNotificationInbox.clearUnread());
    unawaited(PushNotificationInbox.onCourierStatusPush?.call());
    final category = data['category']?.toString() ?? '';
    if (category == 'taxi') {
      unawaited(PushNotificationInbox.onTaxiStatusPush?.call(data));
    }

    // إبلاغ الـ Provider بفتح إشعار للقيام بالتوجيه
    if (_onNotificationOpened != null) {
      _onNotificationOpened!(data);
    } else {
      _lastOpenedNotificationData = data;
    }
  }

  Map<String, dynamic>? _lastOpenedNotificationData;

  /// مفتاح Root Navigator لإظهار النوافذ المنبثقة من الإشعارات
  static GlobalKey<NavigatorState>? _rootNavigatorKey;

  /// تعيين مفتاح Root Navigator (يُستدعى من main.dart)
  static void setRootNavigatorKey(GlobalKey<NavigatorState> key) {
    _rootNavigatorKey = key;
  }

  static GlobalKey<NavigatorState>? get rootNavigatorKey => _rootNavigatorKey;
  void Function(Map<String, dynamic> data)? _onNotificationOpened;
  void Function(Map<String, dynamic> data)? onIncomingCall;
  void Function(Map<String, dynamic> data)? onChatMessage;
  void Function(RemoteMessage message)? onAdminMessage;
  void Function(RemoteMessage message)? onForegroundInApp;

  void setOnNotificationOpened(void Function(Map<String, dynamic> data) callback) {
    _onNotificationOpened = callback;
    if (_lastOpenedNotificationData != null) {
      callback(_lastOpenedNotificationData!);
      _lastOpenedNotificationData = null;
    }
  }

  String? _platformLabel() {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      default:
        return 'unknown';
    }
  }

  Future<void> subscribeToTopic(String topic) async {
    if (!_initialized) return;
    try {
      await FirebaseMessaging.instance.subscribeToTopic(topic);
      debugPrint('Push: subscribed to topic $topic');
    } catch (e) {
      debugPrint('Push: failed to subscribe to topic $topic: $e');
    }
  }

  Future<void> unsubscribeFromTopic(String topic) async {
    if (!_initialized) return;
    try {
      await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
      debugPrint('Push: unsubscribed from topic $topic');
    } catch (e) {
      debugPrint('Push: failed to unsubscribe from topic $topic: $e');
    }
  }
}
