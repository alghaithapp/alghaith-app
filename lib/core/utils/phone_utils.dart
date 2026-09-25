/// توحيد أرقام الهاتف العراقية — استخدم هذا في كل الطبقات.
class PhoneUtils {
  const PhoneUtils._();

  /// يحوّل الأرقام العربية (٠١٢…) والفارسية (۰۱۲…) إلى أرقام لاتينية.
  static String toWesternDigits(String input) {
    final buffer = StringBuffer();
    for (final codeUnit in input.runes) {
      if (codeUnit >= 0x0660 && codeUnit <= 0x0669) {
        buffer.writeCharCode(0x0030 + (codeUnit - 0x0660));
      } else if (codeUnit >= 0x06F0 && codeUnit <= 0x06F9) {
        buffer.writeCharCode(0x0030 + (codeUnit - 0x06F0));
      } else {
        buffer.writeCharCode(codeUnit);
      }
    }
    return buffer.toString();
  }

  /// يستخرج الأرقام فقط بعد تحويلها إلى صيغة لاتينية.
  static String digitsOnly(String input) {
    return toWesternDigits(input).replaceAll(RegExp(r'\D'), '');
  }

  /// يحوّل الرقم إلى صيغة دولية موحّدة مع `+`.
  /// `07…` → 964… ، `09…` → 98… ، والأرقام الدولية كما هي.
  static String normalize(String phone) {
    var digits = digitsOnly(phone);
    if (digits.isEmpty) return '';
    if (digits == '000000000') return '+9647000000000';

    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.isEmpty) return '';

    // إصلاح توافق مع الإصدارات القديمة التي كانت تضيف 964 قبل 09…
    if (RegExp(r'^9649\d{9}$').hasMatch(digits)) {
      digits = '98${digits.substring(3)}';
    }

    if (digits.startsWith('0')) {
      if (digits.length == 11) {
        final callingCode = digits.substring(0, 2) == '09' ? '98' : '964';
        return '+$callingCode${digits.substring(1)}';
      }
      return '';
    }

    if (digits.length == 10 && digits.startsWith('7')) {
      return '+964$digits';
    }
    if (digits.length < 8 || digits.length > 15) return '';
    return '+$digits';
  }

  /// عرض محلي للحقول: `07744009992` بدون `+964` / `964`.
  static String toLocalDisplay(String phone) {
    final digits = digitsOnly(phone);
    if (digits.isEmpty) return phone.trim();
    if (digits.length >= 10) {
      final core = digits.substring(digits.length - 10);
      if (core.startsWith('7')) return '0$core';
    }
    if (digits.startsWith('0')) return digits;
    return phone.trim();
  }

  static List<String> variants(String phone) {
    final canonical = normalize(phone);
    if (canonical.isEmpty) {
      final trimmed = phone.trim();
      return trimmed.isEmpty ? const [] : [trimmed];
    }
    final digits = canonical.substring(1);
    final result = <String>{canonical, digits};
    if (digits.startsWith('964') && digits.length == 13) {
      final national = digits.substring(3);
      result
        ..add('0$national')
        ..add(national);
    }
    if (digits.startsWith('98') && digits.length == 12) {
      final national = digits.substring(2);
      result
        ..add('0$national')
        ..add(national);
    }
    return result.toList();
  }

  static bool isValidIraqiMobile(String phone) {
    final normalized = normalize(phone);
    return RegExp(r'^\+9647\d{9}$').hasMatch(normalized);
  }

  /// رقم هاتف بالخطأ داخل حقل عنوان (autofill أو بيانات قديمة).
  static bool looksLikePhoneNumber(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return false;
    if (isValidIraqiMobile(trimmed)) return true;
    final digits = digitsOnly(trimmed);
    if (digits.length < 10 || digits.length > 15) return false;
    // نص مكوّن تقريباً من أرقام/رموز هاتف فقط
    return RegExp(r'^[\d+\s\-().٠-٩۰-۹]+$').hasMatch(trimmed);
  }

  static bool overlap(String left, String right) {
    final leftVariants = variants(left).toSet();
    for (final candidate in variants(right)) {
      if (leftVariants.contains(candidate)) return true;
    }
    return false;
  }
}
