import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../services/app_config_service.dart';
import '../config/app_config.dart';
import 'api_exception.dart';

enum _SessionRenewal { renewed, rejected, unavailable }

/// عميل HTTP واحد لكل طلبات Railway (/db/*).
class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  String? _sessionToken;
  bool _sessionExpiredNotified = false;

  /// يُستدعى عند اكتشاف انتهاء صلاحية توكن الجلسة (401) — يسجّل الخروج
  /// تلقائياً ويوجه المستخدم لشاشة الدخول بدل ظهور نص تقني.
  ///
  /// يُرجع false إذا لم يُعالَج البلاغ الآن (الحساب قيد التحميل) ليُعاد مع أول
  /// 401 لاحق — وإلا بقي المستخدم «داخلاً» وكل طلباته مرفوضة.
  static bool Function()? onSessionExpired;

  /// رمز الخطأ عند تعذّر تجديد الجلسة مؤقتاً (شبكة/خادم) — الجلسة محفوظة.
  static const renewalUnavailableCode = 'SESSION_RENEWAL_UNAVAILABLE';

  static const _renewAfter = Duration(days: 7);
  static const _renewRetryDelay = Duration(minutes: 15);
  DateTime? _nextProactiveRenewal;

  /// يُستدعى بعد تجديد التوكن صامتاً عبر /auth/upgrade-session ليُخزَّن محلياً.
  static void Function(String token)? onSessionRefreshed;

  /// dedupe — طلب واحد فقط لترقية الجلسة مهما تزامنت طلبات 401.
  Future<_SessionRenewal>? _sessionUpgrade;
  String? _sessionUpgradeToken;

  /// التوكن الذي حلّ محله التوكن الحالي بتجديد ناجح.
  String? _renewedFromToken;

  void setSessionToken(String? token) {
    final normalized = token?.trim();
    final next = normalized == null || normalized.isEmpty ? null : normalized;
    if (next != _sessionToken) {
      _renewedFromToken = null;
      _nextProactiveRenewal = null;
    }
    _sessionToken = next;
    _sessionExpiredNotified = false;
  }

  String? get sessionToken => _sessionToken;

  Future<dynamic> get(
    String path, {
    Map<String, String>? queryParameters,
    bool authenticated = true,
  }) {
    return _request(
      'GET',
      path,
      queryParameters: queryParameters,
      authenticated: authenticated,
    );
  }

  Future<dynamic> put(String path, {Object? body}) {
    return _request('PUT', path, body: body);
  }

  Future<dynamic> post(String path, {Object? body}) {
    return _request('POST', path, body: body);
  }

  Future<dynamic> delete(
    String path, {
    Map<String, String>? queryParameters,
  }) {
    return _request('DELETE', path, queryParameters: queryParameters);
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? queryParameters,
    Object? body,
    bool authenticated = true,
  }) async {
    final baseUrl = AppConfig.normalizedDatabaseUrl;
    if (baseUrl.isEmpty) {
      throw ApiException(AppConfigService.instance.serverErrorMessage);
    }

    final uri = Uri.parse('$baseUrl$path')
        .replace(queryParameters: queryParameters);

    // إعادة المحاولة عند أخطاء الشبكة/المهلة — فقط GET (الطلبات غير المتحولة).
    final maxAttempts = method == 'GET' ? 3 : 1;

    if (authenticated) _renewSessionIfAging(baseUrl);

    // التوكن الذي أُرسل فعلاً — قد يتجدّد أو يتغيّر الحساب قبل وصول الرد.
    var sentToken = _sessionToken;
    late http.Response response;
    var attempt = 0;
    while (true) {
      attempt++;
      try {
        sentToken = _sessionToken;
        response = await _sendOnce(method, uri, body, authenticated);
        break;
      } catch (error) {
        if (error is ApiException) rethrow;
        debugPrint('ApiClient network error (attempt $attempt): $error');
        if (attempt >= maxAttempts) {
          throw ApiException(AppConfigService.instance.networkErrorMessage);
        }
        // مهلة تصاعدية بسيطة قبل إعادة المحاولة (1ث، 2ث).
        await Future<void>.delayed(Duration(seconds: attempt));
      }
    }

    // التوكن قد يكون ملغى عبر epoch (تسجيل خروج سابق / جلسة على جهاز آخر)
    // بينما توقيعه وتاريخه ما زالا صالحين — نرقّيه صامتاً ونعيد الطلب مرة
    // قبل إعلان انتهاء الجلسة للمستخدم.
    if (response.statusCode == 401 &&
        authenticated &&
        sentToken != null &&
        _sessionToken != null) {
      final _SessionRenewal renewal;
      if (_sessionToken == sentToken) {
        renewal = await _tryUpgradeSession(baseUrl);
      } else {
        // جُدّدت الجلسة نفسها أثناء الطلب ← أعد الإرسال. أما تبدّل الحساب فلا:
        // لا يُنفَّذ طلب حساب بتوكن حساب آخر.
        renewal = sentToken == _renewedFromToken
            ? _SessionRenewal.renewed
            : _SessionRenewal.rejected;
      }
      if (renewal == _SessionRenewal.unavailable) {
        // انقطاع مؤقت أثناء التجديد ليس انتهاء جلسة — لا نُخرج المستخدم.
        throw ApiException(
          AppConfigService.instance.networkErrorMessage,
          statusCode: 503,
          code: renewalUnavailableCode,
        );
      }
      if (renewal == _SessionRenewal.renewed && _sessionToken != null) {
        try {
          sentToken = _sessionToken;
          response = await _sendOnce(method, uri, body, authenticated);
        } catch (error) {
          if (error is ApiException) rethrow;
          throw ApiException(AppConfigService.instance.networkErrorMessage);
        }
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return null;
      try {
        return jsonDecode(response.body);
      } catch (_) {
        final preview = response.body.trim();
        if (preview.length > 80) {
          throw ApiException(AppConfigService.instance.genericErrorMessage);
        }
        throw ApiException(AppConfigService.instance.genericErrorMessage);
      }
    }

    var message = AppConfigService.instance.genericErrorMessage;
    String? code;
    Map<String, dynamic>? decoded;
    try {
      final rawDecoded = jsonDecode(response.body);
      if (rawDecoded is Map) {
        decoded = Map<String, dynamic>.from(rawDecoded);
      }
      if (decoded != null && decoded['message'] is String) {
        final backendMessage = (decoded['message'] as String).trim();
        if (backendMessage.isNotEmpty) message = backendMessage;
      }
      if (decoded != null && decoded['code'] is String) {
        final backendCode = (decoded['code'] as String).trim();
        if (backendCode.isNotEmpty) code = backendCode;
      }
    } catch (_) {}

    // انتهاء صلاحية الجلسة: سجّل خروجاً تلقائياً + رسالة ودية بدل النص التقني.
    // أي 401 مع وجود توكن يعني جلسة منتهية أو ملغاة — لا نطابق نصوصاً لأن
    // رد SESSION_REVOKED رسالته عربية وكانت تفلت من المطابقة فتموت الجلسة
    // صامتاً حتى يسجّل المستخدم الخروج يدوياً.
    if (response.statusCode == 401) {
      // مهم: لا نعتبر 401 «انتهاء جلسة» إلا إذا كان هناك توكن فعلي.
      // أثناء شاشة تسجيل الدخول لا يوجد توكن، وقد ترد 401 لطلبات خلفية
      // (missing authorization) — فلا يجوز طرد المستخدم للرئيسية كضيف.
      // رد على توكن سابق (تبدّل الحساب أثناء الطلب) لا يُسقط الجلسة الحالية.
      if (_sessionToken != null && _sessionToken == sentToken) {
        _notifySessionExpired();
        throw ApiException(
          'انتهت جلسة الدخول. سجّل الدخول مجدداً.',
          statusCode: 401,
        );
      }
    }

    if (response.statusCode == 403 &&
        decoded != null &&
        (decoded['code'] == 'ACCOUNT_SUSPENDED' ||
            decoded['code'] == 'ACCOUNT_BLOCKED')) {
      _notifySessionExpired();
      // نعرض سبب الحظر القادم من السيرفر (بدون تثبيت رسالة داخل التطبيق).
      throw ApiException(
        message.isEmpty ? 'حسابك موقوف — تواصل مع الدعم.' : message,
        statusCode: 403,
        code: decoded['code']?.toString(),
      );
    }

    throw ApiException(message, statusCode: response.statusCode, code: code);
  }

  /// إرسال فعلي واحد — يبني الترويسات من التوكن الحالي في كل استدعاء
  /// حتى تلتقط إعادة الإرسال بعد ترقية الجلسة التوكن الجديد.
  Future<http.Response> _sendOnce(
    String method,
    Uri uri,
    Object? body,
    bool authenticated,
  ) {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = _sessionToken;
    if (authenticated && token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    switch (method) {
      case 'GET':
        return http.get(uri, headers: headers).timeout(AppConfig.apiTimeout);
      case 'PUT':
        return http
            .put(uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body))
            .timeout(AppConfig.apiTimeout);
      case 'POST':
        return http
            .post(uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body))
            .timeout(AppConfig.apiTimeout);
      case 'DELETE':
        return http
            .delete(uri, headers: headers)
            .timeout(AppConfig.apiTimeout);
      default:
        throw ApiException('تعذر تنفيذ الطلب حالياً.');
    }
  }

  void _notifySessionExpired() {
    if (_sessionExpiredNotified) return;
    _sessionExpiredNotified = onSessionExpired?.call() ?? false;
  }

  /// يجدّد الجلسة في الخلفية قبل انتهائها. فشله لا يؤثر على الطلب الحالي.
  void _renewSessionIfAging(String baseUrl) {
    final token = _sessionToken;
    // العُزل الخلفية لا تحفظ التوكن الجديد — التجديد للتطبيق الرئيسي فقط.
    if (token == null || onSessionRefreshed == null) return;
    final now = DateTime.now();
    final notBefore = _nextProactiveRenewal;
    if (notBefore != null && now.isBefore(notBefore)) return;
    if (!shouldRenewSession(token, now)) return;
    _nextProactiveRenewal = now.add(_renewRetryDelay);
    unawaited(_tryUpgradeSession(baseUrl));
  }

  /// توكن قديم بلا معرّف جهاز (عمره 30 يوماً) أو مضى على إصداره أسبوع.
  @visibleForTesting
  static bool shouldRenewSession(String token, DateTime now) {
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(token.split('.').first))),
      );
      if (payload is! Map) return false;
      final issuedAt = payload['iat'];
      if (issuedAt is! num) return false;
      if (payload['sid'] == null) return true;
      final age = now.millisecondsSinceEpoch ~/ 1000 - issuedAt.toInt();
      return age >= _renewAfter.inSeconds;
    } catch (_) {
      return false;
    }
  }

  Future<_SessionRenewal> _tryUpgradeSession(String baseUrl) {
    final running = _sessionUpgrade;
    if (running != null && _sessionUpgradeToken == _sessionToken) {
      return running;
    }
    _sessionUpgradeToken = _sessionToken;
    late final Future<_SessionRenewal> current;
    current = _doUpgradeSession(baseUrl).whenComplete(() {
      if (identical(_sessionUpgrade, current)) _sessionUpgrade = null;
    });
    return _sessionUpgrade = current;
  }

  /// تجديد الجلسة صامتاً. الخادم يرفض الملغاة والمحظورة والمتجاوزة للمهلة
  /// (401/403)؛ وأي شيء آخر عطل مؤقت لا يعني انتهاء الجلسة.
  Future<_SessionRenewal> _doUpgradeSession(String baseUrl) async {
    final token = _sessionToken;
    if (token == null || token.isEmpty) return _SessionRenewal.rejected;
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/upgrade-session'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(AppConfig.apiTimeout);
      if (res.statusCode == 401 || res.statusCode == 403) {
        return _SessionRenewal.rejected;
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        return _SessionRenewal.unavailable;
      }
      final decoded = jsonDecode(res.body);
      final next = decoded is Map ? decoded['token']?.toString().trim() : null;
      if (next == null || next.isEmpty) return _SessionRenewal.unavailable;
      // خرج المستخدم أو بدّل الحساب أثناء التجديد — لا نعيد الجلسة القديمة.
      if (_sessionToken != token) return _SessionRenewal.rejected;
      _renewedFromToken = token;
      _sessionToken = next;
      _sessionExpiredNotified = false;
      try {
        onSessionRefreshed?.call(next);
      } catch (_) {}
      return _SessionRenewal.renewed;
    } catch (_) {
      return _SessionRenewal.unavailable;
    }
  }
}
