import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../services/app_config_service.dart';
import '../config/app_config.dart';
import 'api_exception.dart';

/// عميل HTTP واحد لكل طلبات Railway (/db/*).
class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  String? _sessionToken;
  bool _sessionExpiredNotified = false;

  /// يُستدعى عند اكتشاف انتهاء صلاحية توكن الجلسة (401) — يسجّل الخروج
  /// تلقائياً ويوجه المستخدم لشاشة الدخول بدل ظهور نص تقني.
  static void Function()? onSessionExpired;

  /// يُستدعى بعد تجديد التوكن صامتاً عبر /auth/upgrade-session ليُخزَّن محلياً.
  static void Function(String token)? onSessionRefreshed;

  /// dedupe — طلب واحد فقط لترقية الجلسة مهما تزامنت طلبات 401.
  Future<bool>? _sessionUpgrade;

  void setSessionToken(String? token) {
    final normalized = token?.trim();
    _sessionToken =
        normalized == null || normalized.isEmpty ? null : normalized;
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

    late http.Response response;
    var attempt = 0;
    while (true) {
      attempt++;
      try {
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
        _sessionToken != null &&
        await _tryUpgradeSession(baseUrl)) {
      try {
        response = await _sendOnce(method, uri, body, authenticated);
      } catch (error) {
        if (error is ApiException) rethrow;
        throw ApiException(AppConfigService.instance.networkErrorMessage);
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
      if (_sessionToken != null) {
        if (!_sessionExpiredNotified) {
          _sessionExpiredNotified = true;
          onSessionExpired?.call();
        }
        throw ApiException(
          'انتهت جلسة الدخول — سيتم إعادة تسجيل الدخول تلقائياً.',
          statusCode: 401,
        );
      }
    }

    if (response.statusCode == 403 &&
        decoded != null &&
        (decoded['code'] == 'ACCOUNT_SUSPENDED' ||
            decoded['code'] == 'ACCOUNT_BLOCKED')) {
      if (!_sessionExpiredNotified) {
        _sessionExpiredNotified = true;
        onSessionExpired?.call();
      }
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

  Future<bool> _tryUpgradeSession(String baseUrl) {
    return _sessionUpgrade ??=
        _doUpgradeSession(baseUrl).whenComplete(() => _sessionUpgrade = null);
  }

  /// ترقية الجلسة صامتاً: التوكن الملغى عبر epoch يبقى صالح التوقيع،
  /// و/auth/upgrade-session لا يفحص الـepoch فيصدر توكناً جديداً سليماً.
  /// التوكن المنتهي فعلياً (exp/توقيع) يفشل هنا — فنبقي مسار انتهاء الجلسة.
  Future<bool> _doUpgradeSession(String baseUrl) async {
    final token = _sessionToken;
    if (token == null || token.isEmpty) return false;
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
      if (res.statusCode < 200 || res.statusCode >= 300) return false;
      final decoded = jsonDecode(res.body);
      final next = decoded is Map ? decoded['token']?.toString().trim() : null;
      if (next == null || next.isEmpty || next == token) return false;
      _sessionToken = next;
      _sessionExpiredNotified = false;
      try {
        onSessionRefreshed?.call(next);
      } catch (_) {}
      return true;
    } catch (_) {
      return false;
    }
  }
}
