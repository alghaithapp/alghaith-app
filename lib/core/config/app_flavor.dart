import 'package:package_info_plus/package_info_plus.dart';

/// أي تطبيق يعمل الآن من نفس الكود: الغيث (الزبائن) أو كابتن الغيث (السائقون والمندوبون).
/// يُضبط مرة واحدة في نقطة الدخول قبل أي تهيئة (main.dart / main_captain.dart).
class AppFlavor {
  AppFlavor._();

  static const String captainPackage = 'com.alghaith.captain';

  static bool isCaptain = false;

  static String get appTitle => isCaptain ? 'كابتن الغيث' : 'الغيث';

  static String get androidPackage =>
      isCaptain ? captainPackage : 'com.alghaith.app';

  /// معالج إشعارات الخلفية يعمل في isolate منفصل لا تمر به نقطة الدخول،
  /// فيُستنتج التطبيق من اسم الحزمة.
  static Future<void> detectFromPackage() async {
    if (isCaptain) return;
    try {
      final info = await PackageInfo.fromPlatform();
      isCaptain = info.packageName == captainPackage;
    } catch (_) {}
  }
}
