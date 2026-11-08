import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app_bootstrap.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'services/taxi_alert_bridge.dart';
import 'services/shared_location_taxi_bridge.dart';
import 'providers/app_provider.dart';
import 'modules/merchant/services/merchant_service.dart';
import 'modules/marketplace/services/customer_service.dart';
import 'modules/driver/services/driver_service.dart';
import 'modules/courier/services/delivery_service.dart';
import 'modules/auth/services/auth_service.dart';
import 'providers/app_shell_provider.dart';
import 'modules/auth/screens/phone_login_screen.dart';
import 'modules/auth/screens/customer_setup_screen.dart';
import 'modules/merchant/screens/merchant_setup_screen.dart';
import 'modules/merchant/screens/merchant_pending_approval_screen.dart';
import 'modules/merchant/screens/merchant_profile_sync_screen.dart';
import 'modules/merchant/screens/merchant_store_settings_screen.dart';
import 'modules/merchant/screens/merchant_shell.dart';
import 'modules/courier/screens/delivery_pending_approval_screen.dart';
import 'modules/courier/screens/delivery_shell.dart';
import 'modules/salary_cashout/screens/outlet/salary_outlet_shell.dart';
import 'modules/driver/screens/driver_pending_approval_screen.dart';
import 'modules/common/screens/operator_setup_screen.dart';
import 'modules/driver/screens/driver_shell.dart';
import 'widgets/main_shell.dart';
import 'modules/notifications/widgets/push_notification_lifecycle_scope.dart';
import 'widgets/exit_confirm_scope.dart';
import 'widgets/merchant_order_cross_role_alert.dart';
import 'widgets/app_update_gate.dart';
import 'widgets/post_login_navigation_resume.dart';

Future<void> main() => runAlGhaithRoot(const AlGhaithApp());

class AlGhaithApp extends StatefulWidget {
  const AlGhaithApp({super.key});

  @override
  State<AlGhaithApp> createState() => _AlGhaithAppState();
}

class _AlGhaithAppState extends State<AlGhaithApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    installAppPushHandlers(_navigatorKey);
    unawaited(TaxiAlertBridge.ensureInitialized());
    unawaited(SharedLocationTaxiBridge.ensureInitialized());
  }

  @override
  Widget build(BuildContext context) {
    // إعادة البناء فقط عند تغيّر مفاتيح التوجيه — لا عند كل نبضة Provider.
    context.select<AuthService, Object?>((a) => (
          a.hasPhoneSession,
          a.isGuestMode,
          a.isRestoring,
          a.isLoggingIn,
          a.isSessionBusy,
          a.userRole,
        ));
    context.select<AppProvider, Object?>((p) => (
          p.isReady,
          p.isHydrating,
          p.skippedCustomerSetup,
        ));
    final themeMode =
        context.select<AppShellProvider, ThemeMode>((s) => s.themeMode);
    context.select<AppShellProvider, Object?>((s) => (
          s.navigation.pendingRealEstateCustomerPublish,
          s.navigation.pendingProfessionalCustomerPublish,
          s.navigation.pendingRestaurantCustomerPublish,
          s.navigation.pendingPharmacyCustomerPublish,
          s.navigation.pendingBeautyCustomerPublish,
          s.navigation.pendingBeautySubCategory,
        ));
    context.select<CustomerService, Object?>((c) => (
          c.isCustomer,
          c.hasCompletedCustomerProfile,
        ));
    context.select<DriverService, Object?>((d) => (
          d.isDriverProfileComplete,
          d.isDriverApproved,
          d.hasDriverProfile,
        ));
    context.select<DeliveryService, Object?>((c) => (
          c.hasCourierProfile,
          c.isCourierApproved,
        ));
    context.select<MerchantService, Object?>((m) => (
          m.hasCompletedMerchantProfile,
          m.isMerchantApproved,
          m.isMerchantProfileServerCheckPending,
          m.needsMerchantProfileResubmit,
          m.shouldShowMerchantPendingApproval,
          m.needsMerchantProfileCompletion,
        ));

    final auth = context.read<AuthService>();
    final appProvider = context.read<AppProvider>();
    final shell = context.read<AppShellProvider>();
    final merchant = context.read<MerchantService>();
    final customer = context.read<CustomerService>();
    final driver = context.read<DriverService>();
    final courier = context.read<DeliveryService>();

    Widget getHome() {
      Widget wrapLocation(Widget child) {
        // الموقع لم يعد بوابة إقلاع — يُطلب عند ميزة تحتاج إحداثيات.
        return child;
      }

      // أثناء فحص/استعادة الجلسة المحفوظة → شاشة تحميل، لا شاشة دخول
      // (حتى لا يطلب التطبيق تسجيل الدخول لمستخدم لديه جلسة كابتن/مندوب…).
      // isSessionBusy لا يحجب الواجهة عند وجود كاش محلي — يمنع فقط تسجيل الخروج بـ 401.
      if (appProvider.isHydrating || auth.isLoggingIn || auth.isRestoring) {
        return const ExitConfirmScope(child: AppLoadingOverlay());
      }

      // دخول صريح (من نافذة "تسجيل الدخول مطلوب" أو زر الحساب) — لا جلسة + ليس ضيفاً.
      if (!auth.hasPhoneSession && !auth.isGuestMode) {
        return const ExitConfirmScope(child: PhoneLoginScreen());
      }

      // حل وسط: بدون جلسة → تصفح كضيف مباشرة (لا شاشة دخول إجبارية).
      // الدخول يُطلب فقط عند تنفيذ عملية تتطلب حساباً (طلب تكسي / منتج / إلخ).
      if (!auth.hasPhoneSession || auth.isGuestMode) {
        return wrapLocation(
          PostLoginNavigationResume(child: const MainShell()),
        );
      }

      if (auth.userRole == 'merchant') {
        if (!merchant.hasCompletedMerchantProfile) {
          return wrapLocation(
            const ExitConfirmScope(child: MerchantSetupScreen()),
          );
        }
        if (!merchant.isMerchantApproved) {
          if (merchant.isMerchantProfileServerCheckPending) {
            return wrapLocation(
              const ExitConfirmScope(child: AppLoadingOverlay()),
            );
          }
          if (merchant.needsMerchantProfileResubmit) {
            return wrapLocation(
              const ExitConfirmScope(child: MerchantProfileSyncScreen()),
            );
          }
          if (merchant.shouldShowMerchantPendingApproval) {
            return wrapLocation(
              const ExitConfirmScope(
                child: MerchantPendingApprovalScreen(),
              ),
            );
          }
          return wrapLocation(
            const ExitConfirmScope(child: MerchantProfileSyncScreen()),
          );
        }
        if (merchant.needsMerchantProfileCompletion) {
          return wrapLocation(
            const ExitConfirmScope(
              child: MerchantStoreSettingsScreen(requireCompletion: true),
            ),
          );
        }
        return wrapLocation(
          const ExitConfirmScope(child: MerchantShell()),
        );
      } else if (auth.userRole == 'driver') {
        if (!driver.isDriverProfileComplete) {
          return wrapLocation(
            const ExitConfirmScope(child: OperatorSetupScreen(role: 'driver')),
          );
        }
        if (driver.isDriverApproved) {
          return wrapLocation(
            const ExitConfirmScope(child: DriverShell()),
          );
        }
        return wrapLocation(
          const ExitConfirmScope(child: DriverPendingApprovalScreen()),
        );
      } else if (auth.userRole == 'delivery') {
        if (!courier.hasCourierProfile) {
          return wrapLocation(
            const ExitConfirmScope(
              child: OperatorSetupScreen(role: 'delivery'),
            ),
          );
        }
        if (!courier.isCourierApproved) {
          return wrapLocation(
            const ExitConfirmScope(child: DeliveryPendingApprovalScreen()),
          );
        }
        return wrapLocation(
          const ExitConfirmScope(child: DeliveryShell()),
        );
      } else if (auth.userRole == 'salary_outlet') {
        return wrapLocation(
          const ExitConfirmScope(child: SalaryOutletShell()),
        );
      }

      if (customer.isCustomer &&
          !auth.isGuestMode &&
          !appProvider.skippedCustomerSetup &&
          !customer.hasCompletedCustomerProfile) {
        // إذا كان المستخدم لديه متجر/سائق/مندوب، لا تجبره على إكمال ملف الزبون
        if (!merchant.hasCompletedMerchantProfile &&
            !driver.hasDriverProfile &&
            !courier.hasCourierProfile) {
          // كان يريد نشر عقار/مطعم — لا نعطّله بإعداد الملف الآن
          if (!shell.navigation.pendingRealEstateCustomerPublish &&
              !shell.navigation.pendingProfessionalCustomerPublish &&
              !shell.navigation.pendingRestaurantCustomerPublish &&
              !shell.navigation.pendingPharmacyCustomerPublish &&
              !shell.navigation.pendingBeautyCustomerPublish) {
            return wrapLocation(
              const ExitConfirmScope(child: CustomerSetupScreen()),
            );
          }
        }
      }

      return wrapLocation(
        PostLoginNavigationResume(
          child: MerchantOrderCrossRoleAlert(child: MainShell()),
        ),
      );
    }

    return PushNotificationLifecycleScope(
      child: MaterialApp(
        title: 'الغيث',
        navigatorKey: _navigatorKey,
        debugShowCheckedModeBanner: false,
        themeMode: themeMode,
        color: AppColors.scaffold,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        builder: appMaterialBuilder,
        home: AppUpdateGate(buildContent: getHome),
      ),
    );
  }
}
