import 'package:flutter/foundation.dart';

enum MaintenanceTargetPlatform { all, android, ios }

class MaintenancePolicy {
  final bool enabled;
  final MaintenanceTargetPlatform targetPlatform;
  final String messageAr;
  final String messageEn;
  final bool allowAdminBypass;

  const MaintenancePolicy({
    required this.enabled,
    required this.targetPlatform,
    required this.messageAr,
    required this.messageEn,
    required this.allowAdminBypass,
  });

  static MaintenanceTargetPlatform targetPlatformFromMap(Map<String, dynamic> map) {
    final raw = map['targetPlatform'] ?? map['target_platform'];
    switch ((raw ?? 'all').toString().trim().toLowerCase()) {
      case 'android':
        return MaintenanceTargetPlatform.android;
      case 'ios':
        return MaintenanceTargetPlatform.ios;
      default:
        return MaintenanceTargetPlatform.all;
    }
  }

  bool appliesToCurrentDevice() {
    if (!enabled) return false;
    switch (targetPlatform) {
      case MaintenanceTargetPlatform.all:
        return !kIsWeb;
      case MaintenanceTargetPlatform.android:
        return !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
      case MaintenanceTargetPlatform.ios:
        return !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    }
  }

  factory MaintenancePolicy.fromMap(Map<String, dynamic> map) {
    final enabledRaw = map['enabled'];
    final bypassRaw = map['allowAdminBypass'] ?? map['allow_admin_bypass'];

    return MaintenancePolicy(
      enabled: enabledRaw == true ||
          enabledRaw == 1 ||
          enabledRaw == 'true' ||
          enabledRaw == '1',
      targetPlatform: targetPlatformFromMap(map),
      messageAr: map['messageAr']?.toString() ??
          map['message_ar']?.toString() ??
          'المنصة قيد الصيانة حالياً. نعمل على تحسين الخدمة ونعود قريباً.',
      messageEn: map['messageEn']?.toString() ??
          map['message_en']?.toString() ??
          'The platform is under maintenance.',
      allowAdminBypass: bypassRaw != false &&
          bypassRaw != 0 &&
          bypassRaw != 'false' &&
          bypassRaw != '0',
    );
  }
}
