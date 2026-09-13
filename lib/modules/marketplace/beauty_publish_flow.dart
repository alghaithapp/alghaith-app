import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/app_shell_context.dart';
import '../../services/supabase_service.dart';
import '../../utils/guest_gate.dart';
import '../auth/providers/auth_provider_context.dart';
import 'screens/customer_beauty_form_screen.dart';
import 'screens/customer_doctor_form_screen.dart';
import 'screens/customer_lab_form_screen.dart';
import 'screens/customer_pharmacy_form_screen.dart';
import 'screens/customer_salon_form_screen.dart';

/// فتح نشر/تعديل نشاط صحة وجمال من حساب الزبون.
class BeautyPublishFlow {
  const BeautyPublishFlow._();

  static String entityLabel(String sub, {String? listingKind}) {
    switch (sub.trim()) {
      case 'أطباء وعيادات':
        final kind = (listingKind ?? '').trim().toLowerCase();
        if (kind == 'doctor') return 'الطبيب';
        if (kind == 'clinic') return 'العيادة';
        return 'طبيب أو عيادة';
      case 'مختبرات طبية':
        return 'المختبر';
      case 'صالون نسائي':
      case 'صالون رجالي':
        return 'الصالون';
      default:
        return 'الصيدلية';
    }
  }

  static String ctaTitle(String sub) {
    switch (sub.trim()) {
      case 'أطباء وعيادات':
        return 'سجّل كطبيب أو عيادة — وابدأ باستقبال الزبائن عبر التطبيق';
      case 'مختبرات طبية':
        return 'سجّل مختبرك — وابدأ باستقبال الزبائن عبر التطبيق';
      case 'صالون نسائي':
      case 'صالون رجالي':
        return 'سجّل صالونك — وابدأ باستقبال الزبائن عبر التطبيق';
      default:
        return 'سجّل صيدليتك — وابدأ باستقبال الزبائن عبر التطبيق';
    }
  }

  static String loginMessage(String sub) =>
      'سجّل دخولك لنشر ${entityLabel(sub)}.';

  static Future<bool?> open(
    BuildContext context, {
    required String serviceSubCategory,
  }) async {
    final auth = context.authProvider;
    final sub = serviceSubCategory.trim();

    if (!auth.hasPhoneSession) {
      context.shellProvider.requestBeautyCustomerPublish(sub);
      final proceed = await _promptLogin(context, sub);
      if (!context.mounted) return null;
      if (!proceed) {
        context.shellProvider.clearBeautyCustomerPublish();
      }
      return null;
    }

    if (!context.mounted) return null;
    return _openForm(context, sub);
  }

  static Future<void> resumeAfterLogin(
    BuildContext context, {
    required String serviceSubCategory,
  }) async {
    if (!context.mounted) return;
    if (!context.authProvider.hasPhoneSession) return;
    await _openForm(context, serviceSubCategory.trim());
  }

  static Future<bool?> _openForm(BuildContext context, String sub) async {
    Map<String, dynamic>? existing;
    try {
      existing = await SupabaseService.loadMyCustomerBeauty(subCategory: sub);
    } catch (_) {
      existing = null;
    }
    if (!context.mounted) return null;
    final isSalon = sub == 'صالون نسائي' || sub == 'صالون رجالي';
    final isPharmacy = sub == 'صيدلية';
    final isDoctor = sub == 'أطباء وعيادات';
    final isLab = sub == 'مختبرات طبية';
    return Navigator.of(context, rootNavigator: true).push<bool>(
      CupertinoPageRoute(
        builder: (_) {
          if (isSalon) {
            return CustomerSalonFormScreen(
              serviceSubCategory: sub,
              existing: existing,
            );
          }
          if (isPharmacy) {
            return CustomerPharmacyFormScreen(existing: existing);
          }
          if (isDoctor) {
            return CustomerDoctorFormScreen(existing: existing);
          }
          if (isLab) {
            return CustomerLabFormScreen(existing: existing);
          }
          return CustomerBeautyFormScreen(
            serviceSubCategory: sub,
            existing: existing,
          );
        },
      ),
    );
  }

  static Future<bool> _promptLogin(BuildContext context, String sub) async {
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
                Text(
                  loginMessage(sub),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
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
