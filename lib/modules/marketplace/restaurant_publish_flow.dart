import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/app_shell_context.dart';
import '../../services/supabase_service.dart';
import '../../utils/guest_gate.dart';
import '../auth/providers/auth_provider_context.dart';
import 'screens/customer_restaurant_form_screen.dart';

/// فتح نشر/تعديل منشأة (مطعم/كوفي/مخبز) من حساب الزبون داخل قسم المطاعم —
/// لا يفتح حساب التاجر الكامل، ويحفظ عبر نفس جداول المطاعم الحالية.
class RestaurantPublishFlow {
  const RestaurantPublishFlow._();

  static const _loginMessage =
      'سجّل دخولك لنشر مطعمك أو كوفي أو مخبزك.';

  /// من قسم المطاعم: تسجيل دخول أولاً إن لزم، ثم نموذج النشر/التعديل.
  static Future<bool?> open(BuildContext context) async {
    final auth = context.authProvider;

    if (!auth.hasPhoneSession) {
      context.shellProvider.requestRestaurantCustomerPublish();
      final proceed = await _promptLogin(context);
      if (!context.mounted) return null;
      if (!proceed) {
        context.shellProvider.clearRestaurantCustomerPublish();
      }
      // لا نكمل هنا — [PostLoginNavigationResume] يستأنف بعد الدخول.
      return null;
    }

    if (!context.mounted) return null;
    return _openForm(context);
  }

  /// بعد تسجيل الدخول: متابعة نشر/تعديل المنشأة مباشرة.
  static Future<void> resumeAfterLogin(BuildContext context) async {
    if (!context.mounted) return;
    if (!context.authProvider.hasPhoneSession) return;
    await _openForm(context);
  }

  static Future<bool?> _openForm(BuildContext context) async {
    Map<String, dynamic>? existing;
    try {
      existing = await SupabaseService.loadMyCustomerRestaurant();
    } catch (_) {
      existing = null;
    }
    if (!context.mounted) return null;
    return Navigator.of(context, rootNavigator: true).push<bool>(
      CupertinoPageRoute(
        builder: (_) => CustomerRestaurantFormScreen(existing: existing),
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
