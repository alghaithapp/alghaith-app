import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core/config/app_config.dart';
import '../core/data/app_catalogs.dart';
import 'core/storage/catalog_cache.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/ui/app_system_ui.dart';
import 'modules/notifications/services/push_notification_service.dart';
import 'services/feature_config.dart';
import 'services/app_config_service.dart';
import 'services/taxi_alert_bridge.dart';
import 'services/shared_location_taxi_bridge.dart';
import 'modules/notifications/services/push_notification_inbox.dart';
import 'modules/taxi/providers/taxi_provider.dart';
import 'modules/taxi/models/taxi_request.dart';
import 'modules/taxi/screens/driver/driver_trip_screen.dart';
import 'providers/app_provider.dart';
import 'modules/merchant/services/merchant_service.dart';
import 'modules/marketplace/services/customer_service.dart';
import 'modules/marketplace/services/customer_checkout_service.dart';
import 'modules/driver/services/driver_service.dart';
import 'modules/courier/services/delivery_service.dart';
import 'modules/admin/services/admin_service.dart';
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
import 'services/supabase_service.dart';
import 'core/network/api_client.dart';
import 'modules/chat/utils/chat_navigation.dart';
import 'services/incoming_call_coordinator.dart';
import 'services/taxi_request_coordinator.dart';
import 'widgets/main_shell.dart';
import 'modules/notifications/widgets/push_notification_lifecycle_scope.dart';
import 'widgets/exit_confirm_scope.dart';
import 'widgets/merchant_order_cross_role_alert.dart';
import 'widgets/app_update_gate.dart';
import 'core/network/api_client.dart';
import 'data/repositories/account_repository.dart';
import 'services/supabase_service.dart';
import 'widgets/post_login_navigation_resume.dart';
import 'modules/common/screens/notifications_screen.dart';

Future<void> main() async {
  ErrorWidget.builder = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    return AppErrorFallback(details: details);
  };

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('FLUTTER_ERROR: ${details.exceptionAsString()}');
  };

  runZonedGuarded<Future<void>>(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      // استعادة التوكن فوراً — قبل أي طلب API في الخلفية (يمنع 401 كاذب).
      try {
        final stored = await AccountRepository.instance.readStoredSession();
        if (stored?.token != null && stored!.token!.trim().isNotEmpty) {
          SupabaseService.setSessionToken(stored.token);
          debugPrint('BOOT: session token restored from local storage');
        }
      } catch (e) {
        debugPrint('BOOT_SESSION_TOKEN: $e');
      }

      PlatformDispatcher.instance.onError = (error, stack) {
        debugPrint('PLATFORM_ERROR: $error');
        return true;
      };

      final authService = AuthService();
      final merchantService = MerchantService();
      final customerService = CustomerService();
      final taxiProvider = TaxiProvider();
      final customerCheckoutService = CustomerCheckoutService();
      final driverService = DriverService();
      final deliveryService = DeliveryService();
      final adminService = AdminService();
      final appShellProvider = AppShellProvider(authService: authService);

      // عند انتهاء صلاحية توكن الجلسة (401): تسجيل خروج تلقائي
      // والانتقال لشاشة الدخول — المستخدم لا يحتاج أي إجراء يدوي.
      ApiClient.onSessionExpired = () {
        if (authService.isRestoring ||
            authService.isLoggingIn ||
            authService.isSessionBusy) {
          debugPrint('SESSION_EXPIRED: ignored during auth restore');
          return;
        }
        debugPrint('SESSION_EXPIRED: auto logout triggered');
        authService.resetAll();
      };
      // تجديد صامت للتوكن الملغى (epoch) — يُخزَّن الجديد محلياً.
      ApiClient.onSessionRefreshed = (token) {
        authService.applyRefreshedSessionToken(token);
      };
      runApp(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: authService),
            ChangeNotifierProvider.value(value: merchantService),
            ChangeNotifierProvider.value(value: customerService),
            ChangeNotifierProvider.value(value: taxiProvider),
            ChangeNotifierProvider.value(value: customerCheckoutService),
            ChangeNotifierProvider.value(value: driverService),
            ChangeNotifierProvider.value(value: deliveryService),
            ChangeNotifierProvider.value(value: adminService),
            ChangeNotifierProvider.value(value: appShellProvider),
            ChangeNotifierProvider(
              create: (_) => AppProvider(
                authService: authService,
                merchantService: merchantService,
                customerService: customerService,
                taxiProvider: taxiProvider,
                customerCheckoutService: customerCheckoutService,
                driverService: driverService,
                deliveryService: deliveryService,
                adminService: adminService,
                appShellProvider: appShellProvider,
              ),
            ),
          ],
          child: const AlGhaithApp(),
        ),
      );

      _bootstrapAsync();
    },
    (error, stack) {
      debugPrint('ZONE_ERROR: $error');
    },
  );
}

Future<void> _bootstrapAsync() async {
  try {
    AppConfig.validate(throwOnError: false);
    // تهيئة خفيفة أولاً — الكتالوج/الإعدادات الثقيلة بعد أول إطار حتى لا تتزاحم مع استعادة الجلسة.
    await SupabaseService.initialize();
    await configureAppSystemUi();
    try {
      await initializeDateFormatting('ar', null);
    } catch (_) {
      debugPrint('INIT_LOCALE: ar locale not available');
    }
    // أجّل الشبكة الثقيلة قليلاً بعد الرسم الأول.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await CatalogCache.init();
    unawaited(AppCatalogs.bootstrap());
    unawaited(AppConfigService.instance.init());
    unawaited(PushNotificationService.instance.initialize());
    unawaited(FeatureConfig().load());
  } catch (e) {
    debugPrint('Bootstrap error: $e');
  }
}

class _LoadingOverlay extends StatelessWidget {
  const _LoadingOverlay();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            SizedBox(height: 20),
            Text(
              'جاري تحميل بياناتك...',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF666666),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AppErrorFallback extends StatelessWidget {
  final FlutterErrorDetails? details;

  const AppErrorFallback({super.key, this.details});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: AppColors.scaffold,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(
                  Icons.refresh_rounded,
                  size: 56,
                  color: AppColors.accent,
                ),
                SizedBox(height: 16),
                Text(
                  'حدث خطأ غير متوقع',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'يرجى إعادة فتح التطبيق. إذا استمرت المشكلة تواصل مع الدعم.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    height: 1.6,
                    color: Color(0xFF666666),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
    PushNotificationService.setRootNavigatorKey(_navigatorKey);
    unawaited(TaxiAlertBridge.ensureInitialized());
    unawaited(SharedLocationTaxiBridge.ensureInitialized());
    PushNotificationInbox.onTaxiNotificationTapped = (data) {
      final nav = _navigatorKey.currentState;
      if (nav == null || !nav.mounted) return;
      final requestId = (data['id'] ?? data['requestId'] ?? data['orderId'] ?? '')
          .toString()
          .trim();
      nav.context.read<AppShellProvider>().handleNotificationOpen({
        'eventKey': 'taxi:pool_new',
        'role': 'driver',
        'orderId': requestId,
        'audience': 'driver',
      });
      // عرض فوري من بيانات الإشعار — دون انتظار "متصل" أو جلب من الخادم.
      final taxi = nav.context.read<TaxiProvider>();
      final requestData =
          PushNotificationInbox.taxiRequestDataFromMessageData(data, requestId) ??
              Map<String, dynamic>.from(data);
      final request = TaxiRequest.fromMap(requestData);
      if (request.id.isNotEmpty) {
        taxi.injectIncomingRequest(request);
        unawaited(TaxiRequestCoordinator.presentRequest(request, force: true));
        // إن نقصت العناوين/الأجرة: أكمل من الخادم دون تأخير العرض الأولي.
        final needsEnrichment = (request.pickupAddress.isEmpty &&
                request.dropoffAddress.isEmpty &&
                request.pickupLat == 0 &&
                request.dropoffLat == 0) ||
            request.fare <= 0;
        if (needsEnrichment) {
          unawaited(() async {
            try {
              final remote = await taxi.getTaxiRequestById(request.id);
              if (remote != null && remote.id.isNotEmpty) {
                taxi.injectIncomingRequest(remote);
              }
            } catch (_) {}
          }());
        }
      }
      unawaited(taxi.fetchIncomingRequests());
    };
    PushNotificationInbox.onTaxiRequestAction = (requestId, accepted, success) {
      final nav = _navigatorKey.currentState;
      if (nav == null || !nav.mounted) return;
      TaxiRequestCoordinator.dismissIfShowing(requestId);
      unawaited(TaxiRequestCoordinator.stopAlertSound());
      PushNotificationInbox.cancelTaxiRequestNotification(requestId);
      final taxi = nav.context.read<TaxiProvider>();
      unawaited(taxi.fetchIncomingRequests());
      if (accepted) {
        unawaited(taxi.loadDriverActiveRequest());
      }
      if (success) {
        ScaffoldMessenger.of(nav.context).showSnackBar(
          SnackBar(
            content: Text(
              accepted ? 'تم قبول الطلب بنجاح ✅' : 'تم رفض الطلب',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
            backgroundColor: accepted ? Colors.green.shade600 : Colors.grey.shade700,
            duration: const Duration(seconds: 2),
          ),
        );
        if (accepted) {
          // انتقل تلقائياً لشاشة الرحلة النشطة من الإشعار.
          unawaited(nav.push(
            MaterialPageRoute(builder: (_) => const DriverTripScreen()),
          ));
        }
      } else {
        ScaffoldMessenger.of(nav.context).showSnackBar(
          SnackBar(
            content: Text(
              accepted
                  ? 'تعذر قبول الطلب. افتح التطبيق للمحاولة.'
                  : 'تعذر رفض الطلب. افتح التطبيق للمحاولة.',
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
            backgroundColor: Colors.red.shade600,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    };
    PushNotificationInbox.onDeliveryNotificationTapped = (data) {
      final nav = _navigatorKey.currentState;
      if (nav == null || !nav.mounted) return;
      final audience = data['audience']?.toString() ?? 'courier';
      final role = audience == 'driver' ? 'driver' : 'delivery';
      nav.context.read<AppShellProvider>().handleNotificationOpen({
        'eventKey': data['eventKey']?.toString() ?? '$audience:pool_new',
        'role': role,
        'audience': audience,
        'orderId': data['orderId']?.toString() ?? '',
        'category': 'delivery',
      });
      unawaited(nav.context.read<DeliveryService>().refreshCourierOrders());
    };
    PushNotificationService.instance.onIncomingCall = _handleIncomingCallPush;
    PushNotificationService.instance.onChatMessage = _handleChatPush;
    PushNotificationInbox.onIncomingCallTapped = (data) {
      _handleIncomingCallPush({
        'eventKey': 'call:incoming',
        ...data,
      });
    };
    PushNotificationInbox.onChatMessageTapped = (data) {
      _handleChatPush({
        'eventKey': 'chat:new',
        ...data,
      });
    };
    PushNotificationService.instance.setOnNotificationOpened((data) {
      final nav = _navigatorKey.currentState;
      if (nav == null || !nav.mounted) return;
      final context = nav.context;
      final eventKey = data['eventKey']?.toString() ?? '';
      if (eventKey == 'call:incoming' || eventKey == 'call:cancelled') {
        _handleIncomingCallPush(data);
        return;
      }
      if (eventKey == 'chat:new') {
        _handleChatPush(data);
        return;
      }
      if (eventKey == 'admin:manual_push' && data['storeUpdate'] == 'true') {
        _openAppStore();
        return;
      }
      if (eventKey.startsWith('admin:broadcast') ||
          eventKey == 'admin:manual_push' ||
          data['category']?.toString() == 'admin') {
        context.read<AppShellProvider>().ingestAdminBroadcastPush(data);
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const NotificationsScreen()),
        );
        return;
      }
      // عرض فوري لطلب التكسي عند فتح التطبيق من الإشعار.
      final isTaxiPoolOpen = data['audience']?.toString() == 'driver' &&
          (eventKey.contains(':pool_new') ||
              eventKey.contains(':pool_returned') ||
              eventKey == 'taxi:pool_new');
      if (isTaxiPoolOpen) {
        final requestId = (data['requestId'] ?? data['orderId'] ?? data['id'] ?? '')
            .toString()
            .trim();
        final requestData =
            PushNotificationInbox.taxiRequestDataFromMessageData(data, requestId);
        if (requestData != null) {
          final taxi = context.read<TaxiProvider>();
          final request = TaxiRequest.fromMap(requestData);
          if (request.id.isNotEmpty) {
            taxi.injectIncomingRequest(request);
            // force: يظهر حتى على iOS وعند الإقلاع البارد قبل جاهزية الشِل.
            TaxiRequestCoordinator.presentFromMap(requestData, force: true);
            // إن كانت بيانات الإشعار ناقصة: أكمل من الخادم دون تأخير العرض الأولي.
            if ((request.pickupAddress.trim().isEmpty &&
                    request.dropoffAddress.trim().isEmpty &&
                    request.pickupLat == 0 &&
                    request.dropoffLat == 0) ||
                request.fare <= 0) {
              unawaited(() async {
                try {
                  final full = await taxi.getTaxiRequestById(request.id);
                  if (full != null && full.id.isNotEmpty) {
                    taxi.injectIncomingRequest(full);
                  }
                } catch (_) {}
                unawaited(taxi.fetchIncomingRequests());
              }());
            } else {
              unawaited(taxi.fetchIncomingRequests());
            }
          }
        }
      }
      try {
        context.read<AppShellProvider>().handleNotificationOpen(data);
      } catch (_) {}
    });
  }

  void _handleIncomingCallPush(Map<String, dynamic> data) {
    IncomingCallCoordinator.present(data);
  }

  void _handleChatPush(Map<String, dynamic> data) {
    final nav = _navigatorKey.currentState;
    if (nav == null || !nav.mounted) return;
    final context = nav.context;
    unawaited(ChatNavigation.handlePushData(context, data));
  }

  Future<void> _openAppStore() async {
    final url = Platform.isAndroid
        ? 'https://play.google.com/store/apps/details?id=com.alghaith.app'
        : 'https://apps.apple.com/app/id6776741811';
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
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
        return const ExitConfirmScope(child: _LoadingOverlay());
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
              const ExitConfirmScope(child: _LoadingOverlay()),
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
        builder: (context, child) {
          return AppSystemUiScope(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: Material(
                  type: MaterialType.transparency,
                  child: child!,
                ),
              ),
            ),
          );
        },
        home: AppUpdateGate(buildContent: getHome),
      ),
    );
  }
}
