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
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = _sessionToken;
    if (authenticated && token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    // إعادة المحاولة عند أخطاء الشبكة/المهلة — فقط GET (الطلبات غير المتحولة).
    final maxAttempts = method == 'GET' ? 3 : 1;

    late http.Response response;
    var attempt = 0;
    while (true) {
      attempt++;
      try {
        switch (method) {
          case 'GET':
            response = await http
                .get(uri, headers: headers)
                .timeout(AppConfig.apiTimeout);
          case 'PUT':
            response = await http
                .put(uri,
                    headers: headers,
                    body: body == null ? null : jsonEncode(body))
                .timeout(AppConfig.apiTimeout);
          case 'POST':
            response = await http
                .post(uri,
                    headers: headers,
                    body: body == null ? null : jsonEncode(body))
                .timeout(AppConfig.apiTimeout);
          case 'DELETE':
            response = await http
                .delete(uri, headers: headers)
                .timeout(AppConfig.apiTimeout);
          default:
            throw ApiException('تعذر تنفيذ الطلب حالياً.');
        }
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
    if (response.statusCode == 401) {
      final lower = response.body.toLowerCase();
      final isTokenIssue = lower.contains('token expired') ||
          lower.contains('invalid authorization') ||
          lower.contains('missing authorization') ||
          lower.contains('jwt expired') ||
          lower.contains('jwt malformed') ||
          lower.contains('unauthorized');
      // مهم: لا نعتبر 401 «انتهاء جلسة» إلا إذا كان هناك توكن فعلي.
      // أثناء شاشة تسجيل الدخول لا يوجد توكن، وقد ترد 401 لطلبات خلفية
      // (missing authorization) — فلا يجوز طرد المستخدم للرئيسية كضيف.
      if (isTokenIssue && _sessionToken != null) {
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
}
