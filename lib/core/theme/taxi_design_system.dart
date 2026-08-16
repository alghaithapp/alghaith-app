import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Design System لخدمة التكسي — مرجع موحّد للألوان والخطوط والمسافات
/// والزوايا والظلال، لإنتاج واجهة Mobility متسقة وبريمية.
class TaxiD {
  TaxiD._();

  // ── الألوان (هوية الغيث) ──
  static const Color primary = AppColors.primary; // #145B66
  static const Color primaryDark = AppColors.primaryDark;
  static const Color primaryLight = AppColors.primaryLight;
  static const Color sky = Color(0xFF0EA5E9);
  static const Color accent = AppColors.accent; // #F5A01D (استخدام محدود)
  static const Color background = Color(0xFFF2F2F7);
  static const Color surface = Colors.white;
  static const Color textPrimary = Color(0xFF1A1A1A);
  static const Color textSecondary = Color(0xFF5F6B76);
  static const Color textMuted = Color(0xFF8A949E);
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFD97706);
  static const Color error = Color(0xFFC62828);
  static const Color divider = Color(0xFFE9EEF2);

  // ── تركوازي نقي (شاشات التقييم والإشادة) ──
  static const Color turquoise = Color(0xFF0D9488); // teal-600
  static const Color turquoiseLight = Color(0xFF14B8A6); // teal-500
  static const Color turquoiseBright = Color(0xFF2DD4BF); // teal-400
  static const Color turquoiseSoft = Color(0xFFCCFBF1); // teal-100
  static const Color turquoisePale = Color(0xFFF0FDFA); // teal-50

  static LinearGradient get primaryGradient => const LinearGradient(
        colors: [Color(0xFF145B66), Color(0xFF0EA5E9)],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      );

  /// تدرج تركوازي نقي — من تركوازي عميق إلى فاتح (بلا سكاي أزرق).
  static LinearGradient get turquoiseGradient => const LinearGradient(
        colors: [Color(0xFF0D9488), Color(0xFF2DD4BF)],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      );

  // ── المسافات ──
  static const double s2 = 2, s4 = 4, s8 = 8, s12 = 12;
  static const double s16 = 16, s20 = 20, s24 = 24, s32 = 32, s40 = 40;

  // ── الزوايا ──
  static const double radiusSmall = 10;
  static const double radiusMedium = 16;
  static const double radiusLarge = 22;
  static const double radiusXLarge = 28;
  static const double radiusPill = 999;

  // ── الظلال (ناعمة جداً) ──
  static List<BoxShadow> get shadowSoft => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.06),
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
      ];

  static List<BoxShadow> get shadowFloating => [
        BoxShadow(
          color: const Color(0xFF145B66).withValues(alpha: 0.10),
          blurRadius: 30,
          offset: const Offset(0, 14),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.04),
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ];

  // ── حاويات قابلة لإعادة الاستخدام ──
  /// بطاقة سطح بيضاء بزوايا كبيرة وظل ناعم.
  static BoxDecoration surfaceCard({double radius = radiusXLarge}) =>
      BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadowFloating,
      );

  /// زجاج مصنفر (Frosted) — للعناصر العائمة فوق الخريطة.
  static BoxDecoration frosted({
    double radius = radiusLarge,
    double opacity = 0.82,
  }) =>
      BoxDecoration(
        color: Colors.white.withValues(alpha: opacity),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
        boxShadow: shadowFloating,
      );
}

/// أنماط النصوص الموحدة.
class TaxiText {
  TaxiText._();

  static const TextStyle h1 = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 22,
    fontWeight: FontWeight.w900,
    height: 1.2,
    color: TaxiD.textPrimary,
  );

  static const TextStyle h2 = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 18,
    fontWeight: FontWeight.w800,
    height: 1.25,
    color: TaxiD.textPrimary,
  );

  static const TextStyle h3 = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 15,
    fontWeight: FontWeight.w800,
    color: TaxiD.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.4,
    color: TaxiD.textPrimary,
  );

  static const TextStyle bodySmall = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: TaxiD.textSecondary,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 10,
    fontWeight: FontWeight.w700,
    color: TaxiD.textMuted,
  );

  static const TextStyle button = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 17,
    fontWeight: FontWeight.w900,
    color: Colors.white,
  );
}

/// سطر فاصل رفيع.
class TaxiDivider extends StatelessWidget {
  const TaxiDivider({super.key, this.indent = 0, this.height = 1});
  final double indent;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: height,
      thickness: 1,
      indent: indent,
      endIndent: 0,
      color: TaxiD.divider,
    );
  }
}

/// لوحة سطح علوية عائمة (فوق الخريطة).
class TaxiFloatingPanel extends StatelessWidget {
  const TaxiFloatingPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.radius = TaxiD.radiusLarge,
    this.opacity = 0.9,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: TaxiD.frosted(radius: radius, opacity: opacity),
      child: child,
    );
  }
}
