import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/config/app_flavor.dart';

class StoreVersionInfo {
  final String version;
  final int? buildNumber;
  final String source;

  const StoreVersionInfo({
    required this.version,
    required this.source,
    this.buildNumber,
  });

  String get label {
    if (buildNumber != null && buildNumber! > 0) {
      return '$version ($buildNumber)';
    }
    return version;
  }
}

class StoreVersionLookup {
  const StoreVersionLookup._();

  static const Duration timeout = Duration(seconds: 10);
  static const String iosBundleId = 'com.alghaith.app';
  static const String iosAppId = '6776741811';
  static String get androidPackageId => AppFlavor.androidPackage;

  static Future<StoreVersionInfo?> fetch({String? currentVersion}) async {
    if (kIsWeb) return null;
    try {
      if (Platform.isIOS) {
        return await _fetchIos(currentVersion: currentVersion);
      }
      if (Platform.isAndroid) {
        return await _fetchAndroid(currentVersion: currentVersion);
      }
    } catch (error) {
      debugPrint('STORE_VERSION_LOOKUP_ERROR: $error');
    }
    return null;
  }

  static Future<StoreVersionInfo?> _fetchIos({String? currentVersion}) async {
    final uris = [
      Uri.parse(
        'https://itunes.apple.com/lookup?bundleId=$iosBundleId&country=iq',
      ),
      Uri.parse('https://itunes.apple.com/lookup?id=$iosAppId&country=iq'),
      Uri.parse('https://itunes.apple.com/lookup?bundleId=$iosBundleId'),
    ];

    for (final uri in uris) {
      final info = await _fetchItunes(uri);
      if (info == null) continue;
      if (currentVersion != null &&
          currentVersion.trim().isNotEmpty &&
          !areVersionSchemesCompatible(currentVersion, info.version)) {
        debugPrint(
          'STORE_VERSION_LOOKUP_SKIP_IOS: store=${info.version} '
          'incompatible with installed=$currentVersion',
        );
        return null;
      }
      return info;
    }
    return null;
  }

  static Future<StoreVersionInfo?> _fetchItunes(Uri uri) async {
    final response = await http.get(uri).timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return null;
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return null;
    final results = decoded['results'];
    if (results is! List || results.isEmpty) return null;

    final first = results.first;
    if (first is! Map<String, dynamic>) return null;
    final version = (first['version'] ?? '').toString().trim();
    if (version.isEmpty) return null;

    return StoreVersionInfo(
      version: version,
      source: 'app_store',
    );
  }

  static Future<StoreVersionInfo?> _fetchAndroid({
    String? currentVersion,
  }) async {
    final uris = [
      Uri.parse(
        'https://play.google.com/store/apps/details?id=$androidPackageId&hl=ar',
      ),
      Uri.parse(
        'https://play.google.com/store/apps/details?id=$androidPackageId&hl=en',
      ),
    ];

    for (final uri in uris) {
      final response = await http
          .get(
            uri,
            headers: const {
              'User-Agent':
                  'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
              'Accept-Language': 'ar,en;q=0.9',
            },
          )
          .timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        continue;
      }

      final version = _parsePlayStoreVersion(
        response.body,
        preferSimilarTo: currentVersion,
      );
      if (version == null || version.isEmpty) continue;

      return StoreVersionInfo(
        version: version,
        source: 'play_store',
      );
    }
    return null;
  }

  static String? _parsePlayStoreVersion(
    String html, {
    String? preferSimilarTo,
  }) {
    final patterns = <RegExp>[
      RegExp(r'itemprop="softwareVersion"[^>]*content="([^"]+)"'),
      RegExp(r'itemprop="softwareVersion"[^>]*>([^<]+)<'),
      RegExp(r'\[\[\["([0-9]+(?:\.[0-9]+){1,3})"\]\]'),
      RegExp(r'Current Version</div><span[^>]*><div[^>]*><span[^>]*>([^<]+)<'),
    ];

    final found = <String>{};
    for (final pattern in patterns) {
      for (final match in pattern.allMatches(html)) {
        final value = match.group(1)?.trim() ?? '';
        if (value.isNotEmpty && _looksLikeAppVersion(value)) {
          found.add(value);
        }
      }
    }
    if (found.isEmpty) return null;

    final prefer = preferSimilarTo?.trim() ?? '';
    final compatible = prefer.isEmpty
        ? found.toList()
        : found
            .where((version) => areVersionSchemesCompatible(prefer, version))
            .toList();
    final pool = compatible.isNotEmpty ? compatible : found.toList();
    pool.sort(compareVersionStrings);
    return pool.last;
  }
}

/// هل يمكن مقارنة إصداري المتجر والجهاز بأمان؟
/// يمنع المقارنة الخاطئة مثل `1.2.378` (أندرويد) مع `2.84` (آيفون).
bool areVersionSchemesCompatible(String left, String right) {
  final leftParts = _versionParts(left);
  final rightParts = _versionParts(right);
  if (leftParts.isEmpty || rightParts.isEmpty) return false;

  // أرقام كبرى غير منطقية لتطبيقنا (مثل إصدار متصفح في HTML).
  if (leftParts.first > 50 || rightParts.first > 50) return false;

  final leftDepth = leftParts.length;
  final rightDepth = rightParts.length;
  final depthDelta = (leftDepth - rightDepth).abs();

  // مخططات مختلفة بوضوح: 1.2.378 مقابل 2.84
  if (depthDelta >= 1 && leftParts.first != rightParts.first) {
    return false;
  }

  // فرق كبير في الـ major مع أعماق مختلفة = مخططان منفصلان.
  if (depthDelta >= 1 && (leftParts.first - rightParts.first).abs() >= 1) {
    return false;
  }

  return true;
}

bool _looksLikeAppVersion(String raw) {
  final parts = _versionParts(raw);
  if (parts.isEmpty) return false;
  if (parts.first <= 0 || parts.first > 50) return false;
  return true;
}

int compareVersionStrings(String left, String right) {
  final leftParts = _versionParts(left);
  final rightParts = _versionParts(right);
  final maxLength = leftParts.length > rightParts.length
      ? leftParts.length
      : rightParts.length;

  for (var index = 0; index < maxLength; index++) {
    final a = index < leftParts.length ? leftParts[index] : 0;
    final b = index < rightParts.length ? rightParts[index] : 0;
    if (a != b) return a.compareTo(b);
  }
  return 0;
}

List<int> _versionParts(String raw) {
  return raw
      .split('.')
      .map((part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
      .toList();
}
