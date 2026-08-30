import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../core/config/app_config.dart';
import '../models/app_update_policy.dart';
import 'store_version_lookup.dart';

enum AppUpdateCheckStatus {
  upToDate,
  updateAvailable,
  checkFailed,
}

class AppUpdateCheckResult {
  final AppUpdateCheckStatus status;
  final bool requiresUpdate;
  final bool isForceUpdate;
  final AppUpdatePolicy? policy;
  final int currentBuildNumber;
  final String currentVersionName;
  final String? storeUrl;
  final String? availableVersionLabel;
  final String? updateSource;

  const AppUpdateCheckResult({
    required this.status,
    required this.requiresUpdate,
    this.isForceUpdate = false,
    required this.currentBuildNumber,
    required this.currentVersionName,
    this.policy,
    this.storeUrl,
    this.availableVersionLabel,
    this.updateSource,
  });
}

class AppUpdateService {
  const AppUpdateService._();

  static const Duration policyTimeout = Duration(seconds: 8);

  /// تحديث إجباري فقط عندما تفعّله الإدارة بعد نشر الإصدار في المتجر.
  static Future<AppUpdateCheckResult> evaluate() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final currentBuildNumber =
        int.tryParse(packageInfo.buildNumber.trim()) ?? 0;
    final currentVersionName = packageInfo.version.trim();

    final policy = await _loadPolicy();
    if (policy == null || !policy.forceUpdateEnabled) {
      return AppUpdateCheckResult(
        status: AppUpdateCheckStatus.upToDate,
        requiresUpdate: false,
        currentBuildNumber: currentBuildNumber,
        currentVersionName: currentVersionName,
        policy: policy,
      );
    }

    final requiresUpdate = currentBuildNumber < policy.minBuildNumber;
    return AppUpdateCheckResult(
      status: requiresUpdate
          ? AppUpdateCheckStatus.updateAvailable
          : AppUpdateCheckStatus.upToDate,
      requiresUpdate: requiresUpdate,
      isForceUpdate: requiresUpdate,
      policy: policy,
      currentBuildNumber: currentBuildNumber,
      currentVersionName: currentVersionName,
      storeUrl: _resolveStoreUrl(policy),
      availableVersionLabel: requiresUpdate
          ? '${policy.minVersionName} (${policy.minBuildNumber})'
          : null,
      updateSource: 'force_policy',
    );
  }

  /// تحديث اختياري: يعتمد على إصدار المتجر الفعلي (بعد موافقة المتجر).
  static Future<AppUpdateCheckResult> evaluateOptionalUpdate() async {
    final packageInfo = await PackageInfo.fromPlatform();
    final currentBuildNumber =
        int.tryParse(packageInfo.buildNumber.trim()) ?? 0;
    final currentVersionName = packageInfo.version.trim();
    final policy = await _loadPolicy();
    final storeVersion = await StoreVersionLookup.fetch(
      currentVersion: currentVersionName,
    );

    var requiresUpdate = false;
    String? availableVersionLabel;
    String? updateSource;

    if (storeVersion != null &&
        areVersionSchemesCompatible(currentVersionName, storeVersion.version)) {
      final storeIsNewer = compareVersionStrings(
            currentVersionName,
            storeVersion.version,
          ) <
          0;
      if (storeIsNewer) {
        requiresUpdate = true;
        availableVersionLabel = storeVersion.label;
        updateSource = storeVersion.source;
      } else if (storeVersion.buildNumber != null &&
          storeVersion.buildNumber! > currentBuildNumber) {
        requiresUpdate = true;
        availableVersionLabel = storeVersion.label;
        updateSource = storeVersion.source;
      }
    } else if (storeVersion != null) {
      debugPrint(
        'APP_UPDATE_OPTIONAL_SKIP_STORE: installed=$currentVersionName '
        'store=${storeVersion.version} (incompatible scheme)',
      );
    }

    if (!requiresUpdate && policy != null) {
      final publishedName = policy.publishedLatestVersionName.trim();
      final publishedBuild = policy.publishedLatestBuildNumber;
      final publishedCompatible = publishedName.isEmpty ||
          areVersionSchemesCompatible(currentVersionName, publishedName);

      if (publishedCompatible && publishedBuild > currentBuildNumber) {
        requiresUpdate = true;
        availableVersionLabel =
            '${policy.publishedLatestVersionName} (${policy.publishedLatestBuildNumber})';
        updateSource = 'published_policy';
      } else if (publishedCompatible &&
          publishedName.isNotEmpty &&
          compareVersionStrings(currentVersionName, publishedName) < 0) {
        requiresUpdate = true;
        availableVersionLabel = publishedName;
        updateSource = 'published_policy';
      }
    }

    if (!requiresUpdate) {
      return AppUpdateCheckResult(
        status: AppUpdateCheckStatus.upToDate,
        requiresUpdate: false,
        currentBuildNumber: currentBuildNumber,
        currentVersionName: currentVersionName,
        policy: policy,
        storeUrl: policy != null ? _resolveStoreUrl(policy) : null,
      );
    }

    return AppUpdateCheckResult(
      status: AppUpdateCheckStatus.updateAvailable,
      requiresUpdate: true,
      isForceUpdate: false,
      policy: policy,
      currentBuildNumber: currentBuildNumber,
      currentVersionName: currentVersionName,
      storeUrl: policy != null ? _resolveStoreUrl(policy) : null,
      availableVersionLabel: availableVersionLabel,
      updateSource: updateSource,
    );
  }

  /// فحص يدوي من الإعدادات.
  static Future<AppUpdateCheckResult> evaluateForManualCheck() async {
    final force = await evaluate();
    if (force.requiresUpdate) return force;

    final optional = await evaluateOptionalUpdate();
    if (optional.requiresUpdate) return optional;

    final policy = optional.policy;
    final storeVersion = await StoreVersionLookup.fetch(
      currentVersion: optional.currentVersionName,
    );
    if (policy == null && storeVersion == null) {
      return AppUpdateCheckResult(
        status: AppUpdateCheckStatus.checkFailed,
        requiresUpdate: false,
        currentBuildNumber: optional.currentBuildNumber,
        currentVersionName: optional.currentVersionName,
      );
    }

    return optional;
  }

  static Future<AppUpdatePolicy?> _loadPolicy() async {
    try {
      final baseUrl = AppConfig.normalizedDatabaseUrl;
      if (baseUrl.isEmpty) return null;

      final uri = Uri.parse('$baseUrl/app/update-policy');
      final response = await http
          .get(uri, headers: const {'Content-Type': 'application/json'})
          .timeout(policyTimeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        debugPrint(
          'APP_UPDATE_POLICY_SKIPPED: status ${response.statusCode}',
        );
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      return AppUpdatePolicy.fromMap(decoded);
    } catch (error) {
      debugPrint('APP_UPDATE_POLICY_OFFLINE: $error');
      return null;
    }
  }

  static String? _resolveStoreUrl(AppUpdatePolicy policy) {
    if (!kIsWeb && Platform.isIOS) {
      return policy.iosStoreUrl.trim().isNotEmpty
          ? policy.iosStoreUrl.trim()
          : null;
    }
    if (!kIsWeb && Platform.isAndroid) {
      return policy.androidStoreUrl.trim().isNotEmpty
          ? policy.androidStoreUrl.trim()
          : null;
    }
    final android = policy.androidStoreUrl.trim();
    final ios = policy.iosStoreUrl.trim();
    if (android.isNotEmpty) return android;
    if (ios.isNotEmpty) return ios;
    return null;
  }
}
