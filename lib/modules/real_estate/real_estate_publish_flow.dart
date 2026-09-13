import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/app_shell_context.dart';
import '../../utils/guest_gate.dart';
import '../auth/providers/auth_provider_context.dart';
import 'screens/real_estate_deal_hub_screen.dart';
import 'screens/real_estate_standalone_publish_screen.dart';

/// فتح صفحة نشر العقارات المستقلة — لا تفتح حساب التاجر الكامل.
class RealEstatePublishFlow {
  const RealEstatePublishFlow._();

  static const _loginMessage = 'سجّل دخولك لنشر إعلان عقار.';

  /// من قسم العقارات أو «عقاراتي»: تسجيل دخول أولاً إن لزم، ثم صفحة النشر فقط.
  static Future<bool?> open(BuildContext context) async {
    final auth = context.authProvider;

    if (!auth.hasPhoneSession) {
      context.shellProvider.requestRealEstateCustomerPublish();
      final proceed = await _promptLogin(context);
      if (!proceed) {
        context.shellProvider.clearRealEstateCustomerPublish();
      }
      // لا نكمل هنا — [PostLoginNavigationResume] يستأنف بعد الدخول.
      return null;
    }

    if (!context.mounted) return null;
    return _openStandalonePublish(context);
  }

  /// بعد تسجيل الدخول: العودة لقسم العقارات ثم متابعة النشر.
  static Future<void> resumeAfterLogin(BuildContext context) async {
    if (!context.mounted) return;
    if (!context.authProvider.hasPhoneSession) return;

    final root = Navigator.of(context, rootNavigator: true);

    // 1) استعادة قسم العقارات (حيث كان المستخدم)
    root.push<void>(
      CupertinoPageRoute(
        builder: (_) => const RealEstateDealHubScreen(hideBack: false),
      ),
    );
    if (!context.mounted) return;

    // 2) متابعة نشر العقار مباشرة فوق قسم العقارات
    await root.push<bool>(
      CupertinoPageRoute(
        builder: (_) => const RealEstateStandalonePublishScreen(),
      ),
    );
  }

  static Future<bool?> _openStandalonePublish(BuildContext context) async {
    return Navigator.of(context, rootNavigator: true).push<bool>(
      CupertinoPageRoute(
        builder: (_) => const RealEstateStandalonePublishScreen(),
      ),
    );
  }

  static Future<bool> _promptLogin(BuildContext context) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'تسجيل الدخول مطلوب',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  _loginMessage,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14.5,
                    height: 1.6,
                    color: Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'تسجيل الدخول',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop(false),
                  child: const Text(
                    'متابعة التصفح',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (result != true || !context.mounted) return false;
    GuestGate.exitGuestToLogin(context);
    return true;
  }
}
