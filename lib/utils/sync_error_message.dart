import '../../../core/network/api_exception.dart';

String syncErrorMessage(Object error) {
  final raw = error.toString();
  final lower = raw.toLowerCase();

  final isSessionExpired = raw.contains('Missing authorization token') ||
      raw.contains('Invalid authorization token') ||
      raw.contains('Token expired') ||
      raw.contains('token expired') ||
      raw.contains('جلسة الدخول منتهية') ||
      raw.contains('انتهت جلسة') ||
      lower.contains('jwt expired') ||
      lower.contains('jwt malformed') ||
      raw.contains('401') ||
      (error is ApiException && error.statusCode == 401);

  if (isSessionExpired) {
    return 'انتهت جلسة الدخول — سيتم إعادة تسجيل الدخول تلقائياً.';
  }
  if (raw.contains('Network error') ||
      lower.contains('socketexception') ||
      lower.contains('timed out') ||
      lower.contains('timeout')) {
    return 'فشل الاتصال بالإنترنت أو بالخادم. حاول مرة أخرى.';
  }

  // أزل بادئات Dart الإنجليزية حتى لا تظهر للمستخدم.
  var cleaned = raw
      .replaceFirst(RegExp(r'^Bad state:\s*'), '')
      .replaceFirst(RegExp(r'^Exception:\s*'), '')
      .replaceFirst(RegExp(r'^StateError:\s*'), '')
      .replaceFirst(RegExp(r'^ApiException:\s*'), '')
      .trim();

  // لا تعرض نص خادم إنجليزي خام عن التوكن/الصلاحية.
  if (cleaned.toLowerCase().contains('authorization') ||
      cleaned.toLowerCase().contains('token expired') ||
      cleaned.toLowerCase().contains('unauthorized')) {
    return 'انتهت جلسة الدخول — سيتم إعادة تسجيل الدخول تلقائياً.';
  }

  if (cleaned.isNotEmpty) return cleaned;
  return 'تعذرت المزامنة الآن. تحقق من الاتصال ثم أعد المحاولة.';
}
