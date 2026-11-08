/// أي تطبيق يعمل الآن من نفس الكود: الغيث (الزبائن) أو كابتن الغيث (السائقون والمندوبون).
/// يُضبط مرة واحدة في نقطة الدخول قبل أي تهيئة (main.dart / main_captain.dart).
class AppFlavor {
  AppFlavor._();

  static bool isCaptain = false;

  static String get appTitle => isCaptain ? 'كابتن الغيث' : 'الغيث';

  static String get androidPackage =>
      isCaptain ? 'com.alghaith.captain' : 'com.alghaith.app';
}
