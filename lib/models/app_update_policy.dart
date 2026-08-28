class AppUpdatePolicy {
  final int minBuildNumber;
  final String minVersionName;
  final bool forceUpdateEnabled;
  final int latestBuildNumber;
  final String latestVersionName;
  final int publishedLatestBuildNumber;
  final String publishedLatestVersionName;
  final String messageAr;
  final String optionalUpdateMessageAr;
  final String androidStoreUrl;
  final String iosStoreUrl;

  const AppUpdatePolicy({
    required this.minBuildNumber,
    required this.minVersionName,
    required this.forceUpdateEnabled,
    required this.latestBuildNumber,
    required this.latestVersionName,
    required this.publishedLatestBuildNumber,
    required this.publishedLatestVersionName,
    required this.messageAr,
    required this.optionalUpdateMessageAr,
    required this.androidStoreUrl,
    required this.iosStoreUrl,
  });

  factory AppUpdatePolicy.fromMap(Map<String, dynamic> map) {
    return AppUpdatePolicy(
      minBuildNumber: (map['minBuildNumber'] as num?)?.toInt() ??
          (map['min_build_number'] as num?)?.toInt() ??
          1,
      minVersionName: map['minVersionName']?.toString() ??
          map['min_version_name']?.toString() ??
          '',
      forceUpdateEnabled: map['forceUpdateEnabled'] == true ||
          map['force_update_enabled'] == true ||
          map['forceUpdate'] == true,
      latestBuildNumber: (map['latestBuildNumber'] as num?)?.toInt() ??
          (map['latest_build_number'] as num?)?.toInt() ??
          0,
      latestVersionName: map['latestVersionName']?.toString() ??
          map['latest_version_name']?.toString() ??
          '',
      publishedLatestBuildNumber:
          (map['publishedLatestBuildNumber'] as num?)?.toInt() ??
              (map['published_latest_build_number'] as num?)?.toInt() ??
              (map['latestBuildNumber'] as num?)?.toInt() ??
              0,
      publishedLatestVersionName:
          map['publishedLatestVersionName']?.toString() ??
              map['published_latest_version_name']?.toString() ??
              map['latestVersionName']?.toString() ??
              '',
      messageAr: map['messageAr']?.toString() ??
          map['message_ar']?.toString() ??
          'يجب تحديث التطبيق للمتابعة.',
      optionalUpdateMessageAr: map['optionalUpdateMessageAr']?.toString() ??
          map['optional_update_message_ar']?.toString() ??
          'يتوفر تحديث جديد للتطبيق في المتجر.',
      androidStoreUrl: map['androidStoreUrl']?.toString() ??
          map['android_store_url']?.toString() ??
          '',
      iosStoreUrl: map['iosStoreUrl']?.toString() ??
          map['ios_store_url']?.toString() ??
          '',
    );
  }
}
