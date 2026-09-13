import 'package:flutter/material.dart';

/// ألوان هوية الغيث — أخضر زاهي + أحمر (من صور الأقسام الرئيسية).
abstract final class AppColors {
  /// أخضر زاهي — عناوين، شريط علوي، عناصر رئيسية.
  static const Color primary = Color(0xFF68C828);
  static const Color primaryDark = Color(0xFF4FA01A);
  static const Color primaryLight = Color(0xFF7AD63A);

  /// أحمر زاهي — أزرار، تبويب نشط، شارات، CTA.
  static const Color accent = Color(0xFFF01008);
  static const Color accentDark = Color(0xFFD00C00);
  static const Color accentLight = Color(0xFFFF3A30);

  static const Color scaffold = Color(0xFFF2F2F7);
  static const Color card = Colors.white;
  static const Color textPrimary = Color(0xFF1A1A1A);
  static const Color textSecondary = Color(0xFF666666);

  static const Color success = Color(0xFF2E7D32);
  static const Color error = Color(0xFFC62828);

  static List<Color> get accentGradient => [
        accentDark,
        accent,
        accentLight,
      ];

  static LinearGradient get accentGradientLinear => const LinearGradient(
        colors: [accentDark, accent],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  static LinearGradient get primaryGradientLinear => const LinearGradient(
        colors: [primaryDark, primary],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
}

/// للملفات التي كانت تستخدم kAppBrandRed.
const Color kAppBrandRed = AppColors.accent;
