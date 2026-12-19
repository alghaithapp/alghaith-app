import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/config/app_config.dart';
import 'core/config/app_flavor.dart';
import 'core/data/app_catalogs.dart';
import 'core/network/api_client.dart';
import 'core/storage/catalog_cache.dart';
import 'core/theme/app_colors.dart';
import 'core/ui/app_system_ui.dart';
import 'data/repositories/account_repository.dart';
import 'modules/admin/services/admin_service.dart';
import 'modules/auth/services/auth_service.dart';
import 'modules/chat/utils/chat_navigation.dart';
import 'modules/common/screens/notifications_screen.dart';
import 'modules/courier/services/delivery_service.dart';
import 'modules/driver/services/driver_service.dart';
import 'modules/marketplace/services/customer_checkout_service.dart';
import 'modules/marketplace/services/customer_service.dart';
import 'modules/merchant/services/merchant_service.dart';
import 'modules/notifications/services/push_notification_inbox.dart';
import 'modules/notifications/services/push_notification_service.dart';
import 'modules/taxi/models/taxi_request.dart';
import 'modules/taxi/providers/taxi_provider.dart';
import 'modules/taxi/screens/driver/driver_trip_screen.dart';
import 'providers/app_provider.dart';
import 'providers/app_shell_provider.dart';
import 'services/app_config_service.dart';
import 'services/feature_config.dart';
import 'services/incoming_call_coordinator.dart';
import 'services/supabase_service.dart';
import 'services/taxi_request_coordinator.dart';

/// إقلاع مشترك بين تطبيق الغيث وتطبيق كابتن الغيث: معالجة الأخطاء، استعادة الجلسة،
/// مزوّدو الحالة والتهيئة الخلفية. كل تطبيق يمرّر واجهته الجذرية فقط.
Future<void> runAlGhaithRoot(Widget app) async {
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
          debugPrint('SESSION_EXPIRED: deferred during auth restore');
          return false;
        }
        debugPrint('SESSION_EXPIRED: auto logout triggered');
        // نفس تنظيف الخروج اليدوي (AppProvider.resetAll): لا تبقى إشعارات
        // الحساب السابق ولا سلته لمن يدخل بعده.
        authService.resetAll();
        customerCheckoutService.reset();
        appShellProvider.reset();
        return true;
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
          child: app,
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

/// معالجات الإشعارات المشتركة (طلبات التكسي، التوصيل، المكالمات، الدردشة، إشعارات الإدارة).
void installAppPushHandlers(GlobalKey<NavigatorState> navigatorKey) {
  void handleIncomingCallPush(Map<String, dynamic> data) {
    IncomingCallCoordinator.present(data);
  }

  void handleChatPush(Map<String, dynamic> data) {
    final nav = navigatorKey.currentState;
    if (nav == null || !nav.mounted) return;
    unawaited(ChatNavigation.handlePushData(nav.context, data));
  }

  PushNotificationService.setRootNavigatorKey(navigatorKey);
  PushNotificationInbox.onTaxiNotificationTapped = (data) {
    final nav = navigatorKey.currentState;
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
    final nav = navigatorKey.currentState;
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
    final nav = navigatorKey.currentState;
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
  PushNotificationService.instance.onIncomingCall = handleIncomingCallPush;
  PushNotificationService.instance.onChatMessage = handleChatPush;
  PushNotificationInbox.onIncomingCallTapped = (data) {
    handleIncomingCallPush({
      'eventKey': 'call:incoming',
      ...data,
    });
  };
  PushNotificationInbox.onChatMessageTapped = (data) {
    handleChatPush({
      'eventKey': 'chat:new',
      ...data,
    });
  };
  PushNotificationService.instance.setOnNotificationOpened((opened) {
    // رفع الأجرة للكابتن يُفتح كطلب pool.
    final data = opened['eventKey'] == 'taxi:hurry_bump' &&
            opened['audience'] == 'driver'
        ? <String, dynamic>{...opened, 'eventKey': 'taxi:pool_new'}
        : opened;
    final nav = navigatorKey.currentState;
    if (nav == null || !nav.mounted) return;
    final context = nav.context;
    final eventKey = data['eventKey']?.toString() ?? '';
    if (eventKey == 'call:incoming' || eventKey == 'call:cancelled') {
      handleIncomingCallPush(data);
      return;
    }
    if (eventKey == 'chat:new') {
      handleChatPush(data);
      return;
    }
    if (eventKey == 'admin:manual_push' && data['storeUpdate'] == 'true') {
      unawaited(_openAppStore());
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

Future<void> _openAppStore() async {
  final String url;
  if (Platform.isAndroid) {
    url = 'https://play.google.com/store/apps/details?id=${AppFlavor.androidPackage}';
  } else if (!AppFlavor.isCaptain) {
    url = 'https://apps.apple.com/app/id6776741811';
  } else {
    // كابتن الغيث غير منشور على App Store بعد.
    return;
  }
  final uri = Uri.parse(url);
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// غلاف MaterialApp المشترك (الاتجاه، الثيم، لون الخلفية).
Widget appMaterialBuilder(BuildContext context, Widget? child) {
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
}

class AppLoadingOverlay extends StatelessWidget {
  final String message;

  const AppLoadingOverlay({super.key, this.message = 'جاري تحميل بياناتك...'});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(height: 20),
            Text(
              message,
              style: const TextStyle(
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
