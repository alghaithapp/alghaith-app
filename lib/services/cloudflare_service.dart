import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/network/api_client.dart';
import '../modules/auth/services/phone_auth_api.dart';

class CloudflareService {
  const CloudflareService._();

  static const Duration _uploadTimeout = Duration(seconds: 120);

  /// رفع صورة إلى Cloudflare R2 عبر Worker (مع fallback لـ Supabase Storage).
  static Future<String?> uploadFile(File file, {String bucket = 'uploads'}) async {
    try {
      final baseUrl = PhoneAuthApi().baseUrl.trim();
      if (baseUrl.isEmpty) {
        debugPrint('CLOUDFLARE_UPLOAD: Missing PHONE_AUTH_BASE_URL');
        return null;
      }

      final uri = Uri.parse('$baseUrl/upload');
      final token = ApiClient.instance.sessionToken;
      if (token == null || token.isEmpty) {
        debugPrint('CLOUDFLARE_UPLOAD: Missing session token');
        return null;
      }

      final request = http.MultipartRequest('POST', uri);
      request.headers['Authorization'] = 'Bearer $token';
      request.fields['bucket'] = bucket;

      final mimeType = _mimeTypeForPath(file.path);
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          file.path,
          contentType: http.MediaType.parse(mimeType),
        ),
      );

      final streamedResponse =
          await request.send().timeout(_uploadTimeout);
      final response = await http.Response.fromStream(streamedResponse);
      final decoded = _decodeBody(response.body);

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded is Map &&
          decoded['success'] == true) {
        final url = decoded['url']?.toString().trim();
        if (url != null && url.isNotEmpty) {
          return url;
        }
      }

      final message = decoded is Map
          ? decoded['message']?.toString()
          : response.body;
      debugPrint(
        'CLOUDFLARE_UPLOAD_FAILED (${response.statusCode}): $message',
      );
      return null;
    } catch (error) {
      debugPrint('CLOUDFLARE_UPLOAD_ERROR: $error');
      return null;
    }
  }

  static dynamic _decodeBody(String body) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return body;
    }
  }

  static String _mimeTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.heic') || lower.endsWith('.heif')) {
      return 'image/heic';
    }
    if (lower.endsWith('.mp4')) return 'video/mp4';
    if (lower.endsWith('.mov')) return 'video/quicktime';
    if (lower.endsWith('.webm')) return 'video/webm';
    if (lower.endsWith('.m4v')) return 'video/x-m4v';
    if (lower.endsWith('.m4a') || lower.endsWith('.aac')) return 'audio/mp4';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    return 'image/jpeg';
  }
}
