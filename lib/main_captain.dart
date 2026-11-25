import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_bootstrap.dart';
import 'core/config/app_flavor.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/account_repository.dart';
import 'modules/auth/screens/captain_login_screen.dart';
import 'modules/auth/services/auth_service.dart';
import 'modules/common/screens/operator_setup_screen.dart';
import 'modules/courier/screens/delivery_pending_approval_screen.dart';
import 'modules/courier/screens/delivery_shell.dart';
import 'modules/courier/services/delivery_service.dart';
import 'modules/driver/screens/driver_pending_approval_screen.dart';
import 'modules/driver/screens/driver_shell.dart';
import 'modules/driver/services/driver_service.dart';
import 'modules/notifications/widgets/push_notification_lifecycle_scope.dart';
import 'providers/app_provider.dart';
import 'providers/app_shell_provider.dart';
import 'services/taxi_alert_bridge.dart';
import 'widgets/app_update_gate.dart';
import 'widgets/exit_confirm_scope.dart';

/// تطبيق كابتن الغيث — للسائقين والمندوبين فقط، من نفس كود تطبيق الغيث.
/// البناء: flutter build appbundle --flavor captain -t lib/main_captain.dart
Future<void> main() {
  AppFlavor.isCaptain = true;
  return runAlGhaithRoot(const CaptainApp());
}

class CaptainApp extends StatefulWidget {
  const CaptainApp({super.key});

  @override
  State<CaptainApp> createState() => _CaptainAppState();
}

class _CaptainAppState extends State<CaptainApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  bool _settingRole = false;

  /// رقم الجلسة الذي فُحصت ملفاته على الخادم (سائق/مندوب) قبل عرض اختيار الدور.
  String? _profilesCheckedFor;
  bool _checkingProfiles = false;

  @override
  void initState() {
    super.initState();
    installAppPushHandlers(_navigatorKey);
    unawaited(TaxiAlertBridge.ensureInitialized());
  }

  /// يختار دور الكابتن تلقائياً حسب ملفه، ويعيد false إن لم يكن له ملف سائق ولا مندوب.
  /// السائق مقدَّم على المندوب لأن التطبيق للتكسي أولاً.
  bool _autoPickOperatorRole(
    AuthService auth,
    DriverService driver,
    DeliveryService courier,
  ) {
    if (auth.userRole == 'driver' || auth.userRole == 'delivery') return true;
    final String? role = driver.hasDriverProfile
        ? 'driver'
        : courier.hasCourierProfile
            ? 'delivery'
            : null;
    if (role != null) {
      unawaited(_setRole(role));
      return true;
    }
    // الملفات لا تُحمَّل إلا بعد اختيار دور — فحساب بدور زبون/أدمن يبدو بلا ملف.
    // نسأل الخادم مرة قبل أن نطلب من الكابتن التسجيل من جديد.
    final phone = auth.authPhone?.trim() ?? '';
    if (phone.isNotEmpty && _profilesCheckedFor != phone) {
      unawaited(_pickRoleFromServerProfiles(phone));
      return true;
    }
    return false;
  }

  Future<void> _pickRoleFromServerProfiles(String phone) async {
    if (_checkingProfiles) return;
    _checkingProfiles = true;
    String? role;
    try {
      final bundle = await AccountRepository.instance.fetchRemoteAccount(
        phone,
        includeMerchant: false,
        includeDriver: true,
        includeCourier: true,
        includeMerchantProducts: false,
      );
      bool named(Map<String, dynamic>? profile) =>
          (profile?['name']?.toString().trim() ?? '').isNotEmpty;
      role = named(bundle.driverProfile)
          ? 'driver'
          : named(bundle.courierProfile)
              ? 'delivery'
              : null;
    } catch (e) {
      debugPrint('CAPTAIN_PROFILE_CHECK: $e');
    } finally {
      _checkingProfiles = false;
    }
    if (role != null) await _setRole(role);
    if (!mounted) return;
    setState(() => _profilesCheckedFor = phone);
  }

  Future<void> _setRole(String role) async {
    if (_settingRole) return;
    _settingRole = true;
    try {
      await context.read<AppProvider>().setUserRole(role);
    } catch (e) {
      debugPrint('CAPTAIN_SET_ROLE: $e');
    } finally {
      _settingRole = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // إعادة البناء فقط عند تغيّر مفاتيح التوجيه.
    context.select<AuthService, Object?>((a) => (
          a.hasPhoneSession,
          a.isRestoring,
          a.isLoggingIn,
          a.userRole,
        ));
    context.select<AppProvider, Object?>((p) => (p.isReady, p.isHydrating));
    final themeMode =
        context.select<AppShellProvider, ThemeMode>((s) => s.themeMode);
    context.select<DriverService, Object?>((d) => (
          d.isDriverProfileComplete,
          d.isDriverApproved,
          d.hasDriverProfile,
        ));
    context.select<DeliveryService, Object?>((c) => (
          c.hasCourierProfile,
          c.isCourierApproved,
        ));

    final auth = context.read<AuthService>();
    final appProvider = context.read<AppProvider>();
    final driver = context.read<DriverService>();
    final courier = context.read<DeliveryService>();

    Widget getHome() {
      if (appProvider.isHydrating || auth.isLoggingIn || auth.isRestoring) {
        return const ExitConfirmScope(
          child: AppLoadingOverlay(message: 'جاري تحميل بيانات الكابتن...'),
        );
      }

      if (!auth.hasPhoneSession) {
        return const ExitConfirmScope(child: CaptainLoginScreen());
      }

      // أثناء جلب الملفات/تبديل الدور: لا نعرض نموذج التسجيل قبل وصول الملف.
      if (_checkingProfiles || _settingRole) {
        return const ExitConfirmScope(
          child: AppLoadingOverlay(message: 'جاري تحميل بيانات الكابتن...'),
        );
      }

      if (!_autoPickOperatorRole(auth, driver, courier)) {
        return ExitConfirmScope(child: _CaptainRolePicker(onPick: _setRole));
      }

      if (auth.userRole == 'delivery') {
        if (!courier.hasCourierProfile) {
          return const ExitConfirmScope(
            child: OperatorSetupScreen(role: 'delivery'),
          );
        }
        if (!courier.isCourierApproved) {
          return const ExitConfirmScope(child: DeliveryPendingApprovalScreen());
        }
        return const ExitConfirmScope(child: DeliveryShell());
      }

      if (auth.userRole == 'driver') {
        if (!driver.isDriverProfileComplete) {
          return const ExitConfirmScope(
            child: OperatorSetupScreen(role: 'driver'),
          );
        }
        if (driver.isDriverApproved) {
          return const ExitConfirmScope(child: DriverShell());
        }
        return const ExitConfirmScope(child: DriverPendingApprovalScreen());
      }

      // الدور قيد التبديل.
      return const ExitConfirmScope(
        child: AppLoadingOverlay(message: 'جاري تحميل بيانات الكابتن...'),
      );
    }

    return PushNotificationLifecycleScope(
      child: MaterialApp(
        title: AppFlavor.appTitle,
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

/// أول دخول لحساب بلا ملف سائق أو مندوب: يختار نوع العمل.
class _CaptainRolePicker extends StatefulWidget {
  final Future<void> Function(String role) onPick;

  const _CaptainRolePicker({required this.onPick});

  @override
  State<_CaptainRolePicker> createState() => _CaptainRolePickerState();
}

class _CaptainRolePickerState extends State<_CaptainRolePicker> {
  String? _picking;

  Future<void> _pick(String role) async {
    if (_picking != null) return;
    setState(() => _picking = role);
    await widget.onPick(role);
    if (mounted) setState(() => _picking = null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              const Text(
                'أهلاً بك في كابتن الغيث',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'اختر نوع العمل للتسجيل',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  color: Color(0xFF666666),
                ),
              ),
              const SizedBox(height: 32),
              _RoleCard(
                icon: Icons.local_taxi_rounded,
                title: 'سائق تكسي',
                subtitle: 'استلم طلبات التكسي والرحلات',
                busy: _picking == 'driver',
                onTap: () => _pick('driver'),
              ),
              const SizedBox(height: 16),
              _RoleCard(
                icon: Icons.delivery_dining_rounded,
                title: 'مندوب توصيل',
                subtitle: 'استلم طلبات توصيل المتاجر والمطاعم',
                busy: _picking == 'delivery',
                onTap: () => _pick('delivery'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool busy;
  final VoidCallback onTap;

  const _RoleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).cardColor,
      borderRadius: BorderRadius.circular(18),
      elevation: 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: busy ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(icon, size: 40, color: AppColors.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        color: Color(0xFF666666),
                      ),
                    ),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
