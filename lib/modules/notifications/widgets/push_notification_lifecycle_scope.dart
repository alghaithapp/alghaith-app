import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/push_notification_service.dart';
import '../services/push_notification_inbox.dart';
import '../../common/screens/notifications_screen.dart';
import '../widgets/in_app_notification_banner.dart';
import '../../taxi/models/taxi_request.dart';
import '../../taxi/providers/taxi_provider.dart';
import '../../taxi/utils/taxi_rating_navigation.dart';
import '../../taxi/services/driver_presence_service.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../../../providers/app_shell_context.dart';
import '../../driver/providers/driver_provider_context.dart';
import '../../courier/providers/courier_provider_context.dart';
import '../../../services/incoming_call_watcher.dart';
import '../../../services/incoming_call_coordinator.dart';

class PushNotificationLifecycleScope extends StatefulWidget {
  final Widget child;

  const PushNotificationLifecycleScope({super.key, required this.child});

  @override
  State<PushNotificationLifecycleScope> createState() =>
      _PushNotificationLifecycleScopeState();
}

class _PushNotificationLifecycleScopeState
    extends State<PushNotificationLifecycleScope> with WidgetsBindingObserver {
  String? _watchedPhone;
  final Set<String> _alertedIncomingIds = {};
  TaxiProvider? _taxiProvider;
  Timer? _tokenRebindTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    IncomingCallWatcher.instance.onIncomingCall = _handleIncomingCall;
    IncomingCallWatcher.instance.onCallCancelled = _handleCallCancelled;
    PushNotificationInbox.onTaxiIncomingPush = _handleTaxiIncomingPush;
    PushNotificationInbox.onTaxiStatusPush = _handleTaxiStatusPush;
    PushNotificationService.instance.onAdminMessage = _handleAdminMessage;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_onLifecycleRefresh());
      if (!mounted) return;
      _taxiProvider = context.read<TaxiProvider>();
      _taxiProvider!.onNewIncomingRequests = _handleNewIncomingRequests;
    });
    // شبكة أمان: إعادة تسجيل توكن FCM دورياً لكل الأدوار — يغطي فشل
    // التسجيل الأول أو فقدان التوكن من الخادم دون انتظار إعادة التشغيل.
    _tokenRebindTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      unawaited(_periodicTokenRebind());
    });
  }

  Future<void> _periodicTokenRebind() async {
    if (!mounted) return;
    final auth = context.authProvider;
    final phone = auth.authPhone?.trim() ?? '';
    if (!auth.hasPhoneSession || phone.isEmpty) return;
    try {
      await PushNotificationService.instance.ensureUserBinding(phone);
    } catch (error) {
      debugPrint('Push: periodic rebind failed: $error');
    }
  }

  Future<void> _handleTaxiIncomingPush() async {
    if (!mounted) return;
    final auth = context.authProvider;
    if (auth.userRole != 'driver') return;
    await context.read<TaxiProvider>().fetchIncomingRequests();
  }

  Future<void> _handleNewIncomingRequests(List<TaxiRequest> requests) async {
    if (!mounted || requests.isEmpty) return;
    final auth = context.authProvider;
    if (auth.userRole != 'driver') return;

    final fresh = <TaxiRequest>[];
    for (final request in requests) {
      final id = request.id.trim();
      if (id.isEmpty || _alertedIncomingIds.contains(id)) continue;
      _alertedIncomingIds.add(id);
      fresh.add(request);
    }
    if (fresh.isEmpty) return;
    if (_alertedIncomingIds.length > 80) {
      _alertedIncomingIds.remove(_alertedIncomingIds.first);
    }

    final primary = fresh.first;
    final isAdmin = primary.isAdminCustomer;
    final title = isAdmin
        ? '🚕 طلب تكسي من الإدارة'
        : '🚕 طلب تكسي جديد';
    final body = isAdmin
        ? 'طلب من إدارة الغيث — افتح الطلب لعرض التفاصيل.'
        : (primary.pickupAddress.trim().isNotEmpty
            ? 'من: ${primary.pickupAddress}'
            : 'لديك طلب خدمة توصيل جديد');

    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);

    unawaited(PushNotificationInbox.alertDriverNewTaxiRequest(
      requestId: primary.id,
      title: title,
      body: body,
      isAdminCustomer: isAdmin,
      requestData: {
        'id': primary.id,
        'requestNumber': primary.requestNumber,
        'customerName': primary.customerName,
        'pickupAddress': primary.pickupAddress,
        'dropoffAddress': primary.dropoffAddress,
        'pickupLat': primary.pickupLat,
        'pickupLng': primary.pickupLng,
        'dropoffLat': primary.dropoffLat,
        'dropoffLng': primary.dropoffLng,
        'distanceKm': primary.distanceKm,
        'taxiType': primary.taxiType.toApiName,
        'fare': primary.fare,
        'fareEconomic': primary.fareEconomic,
        'fareSuper': primary.fareSuper,
        'noteAr': primary.noteAr ?? '',
        'isAdminCustomer': primary.isAdminCustomer,
        'serviceKind': primary.serviceKind ?? '',
        'statusKey': primary.statusKey,
        'statusAr': primary.statusAr,
      },
    ));

    final shell = context.shellProvider;
    if (!shell.inAppAlertsEnabled) return;
    await showInAppNotificationBanner(
      context: context,
      title: title,
      body: body,
      accentColor: const Color(0xFF0EA5E9),
      icon: Icons.local_taxi_rounded,
      autoHide: const Duration(seconds: 6),
    );
  }

  Future<void> _handleTaxiStatusPush(Map<String, dynamic> data) async {
    if (!mounted) return;
    final auth = context.authProvider;
    final taxi = context.read<TaxiProvider>();
    if (auth.userRole == 'driver') {
      final eventKey = data['eventKey']?.toString() ?? '';
      if (eventKey == 'taxi:pool_new') {
        final requestId = (data['requestId'] ?? data['orderId'] ?? '')
            .toString()
            .trim();
        if (requestId.isNotEmpty && !_alertedIncomingIds.contains(requestId)) {
          _alertedIncomingIds.add(requestId);
          final isAdmin = data['isAdminCustomer']?.toString() == '1' ||
              data['isAdminCustomer']?.toString() == 'true';
          final title = (data['title'] ?? '').toString().trim().isNotEmpty
              ? data['title'].toString().trim()
              : (isAdmin
                  ? '🚕 طلب تكسي من الإدارة'
                  : '🚕 طلب تكسي جديد');
          final body = (data['body'] ?? '').toString().trim().isNotEmpty
              ? data['body'].toString().trim()
              : 'لديك طلب خدمة توصيل، افتح التطبيق لعرض التفاصيل.';
          HapticFeedback.heavyImpact();
          if (context.shellProvider.inAppAlertsEnabled) {
            unawaited(showInAppNotificationBanner(
              context: context,
              title: title,
              body: body,
              accentColor: const Color(0xFF0EA5E9),
              icon: Icons.local_taxi_rounded,
              autoHide: const Duration(seconds: 6),
            ));
          }
        }
      } else if (eventKey == 'taxi:cancelled') {
        // أزل إشعار الطلب وأظهر تنبيهاً أحمر واضحاً بالإلغاء.
        final requestId = (data['requestId'] ?? data['orderId'] ?? '')
            .toString()
            .trim();
        if (requestId.isNotEmpty) {
          PushNotificationInbox.cancelTaxiRequestNotification(requestId);
        }
        if (context.shellProvider.inAppAlertsEnabled) {
          unawaited(showInAppNotificationBanner(
            context: context,
            title: 'تم إلغاء الرحلة',
            body: 'ألغى الزبون الطلب — أنت الآن متاح لطلبات جديدة.',
            accentColor: const Color(0xFFDC2626),
            icon: Icons.cancel_rounded,
            autoHide: const Duration(seconds: 5),
          ));
        }
      }
      await taxi.loadDriverActiveRequest();
      await taxi.fetchIncomingRequests();
      return;
    }

    await taxi.loadActiveRequest();
    if (!mounted) return;

    final eventKey = data['eventKey']?.toString() ?? '';
    final shell = context.shellProvider;

    // بانر داخلي لمراحل تقدم الرحلة — الزبون يرى التقدم حتى دون فتح الشاشة.
    if (eventKey.startsWith('taxi:')) {
      final stage = _tripStageBanner(eventKey, data);
      if (stage != null && shell.inAppAlertsEnabled) {
        unawaited(showInAppNotificationBanner(
          context: context,
          title: stage.title,
          body: stage.body,
          accentColor: const Color(0xFF0EA5E9),
          icon: stage.icon,
          autoHide: const Duration(seconds: 5),
        ));
      }
    }

    // عند اكتمال الرحلة: جرّب فتح صفحة التقييم مباشرة.
    if (eventKey == 'taxi:trip_completed') {
      await taxi.checkPendingRating();
      if (!mounted) return;
      final pending = taxi.tripAwaitingRating;
      if (pending != null) {
        unawaited(TaxiRatingNavigation.openIfNeeded(context, pending));
      }
      return;
    }

    if (eventKey != 'taxi:trip_transferred') return;

    if (shell.inAppAlertsEnabled) {
      await showInAppNotificationBanner(
        context: context,
        title: 'تم تحويل الرحلة لكابتن آخر',
        body: 'نبحث الآن عن أقرب سائق متاح لرحلتك',
        accentColor: const Color(0xFF0EA5E9),
        icon: Icons.swap_horiz_rounded,
      );
    }
  }

  /// نص ورمز البانر لكل مرحلة من مراحل الرحلة.
  ({String title, String body, IconData icon})? _tripStageBanner(
    String eventKey,
    Map<String, dynamic> data,
  ) {
    switch (eventKey) {
      case 'taxi:driver_on_way':
        return (
          title: 'الكابتن في الطريق',
          body: 'الكابتن في الطريق إليك الآن — ترقّبه قريباً.',
          icon: Icons.directions_car_filled_rounded,
        );
      case 'taxi:driver_arrived':
        return (
          title: 'وصل الكابتن',
          body: 'الكابتن في مكان الالتقاء وهو بانتظارك.',
          icon: Icons.place_rounded,
        );
      case 'taxi:trip_started':
        return (
          title: 'بدأت الرحلة',
          body: 'تم الاستلام — أنت في الطريق إلى الوجهة.',
          icon: Icons.navigation_rounded,
        );
      case 'taxi:trip_completed':
        return (
          title: 'اكتملت الرحلة',
          body: 'شكراً لاستخدامك تكسي الغيث — قيّم تجربتك مع الكابتن.',
          icon: Icons.check_circle_rounded,
        );
      case 'taxi:return_waiting':
        final code = (data['tripCode'] ?? '').toString().trim();
        return (
          title: 'انتظار العودة',
          body: code.isNotEmpty
              ? 'العودة مجانية — الكود $code'
              : 'الكابتن بانتظارك للعودة.',
          icon: Icons.hourglass_top_rounded,
        );
      case 'taxi:return_on_way':
        return (
          title: 'في طريق العودة',
          body: 'الكابتن في طريق العودة إليك.',
          icon: Icons.u_turn_left_rounded,
        );
      case 'taxi:return_arrived':
        return (
          title: 'وصل الكابتن',
          body: 'العودة مجانية — اكتملت الرحلة تقريباً.',
          icon: Icons.flag_rounded,
        );
      default:
        return null;
    }
  }

  Future<void> _handleAdminMessage(RemoteMessage message) async {
    if (!mounted) return;
    final shell = context.shellProvider;
    shell.ingestAdminBroadcastPush(Map<String, dynamic>.from(message.data));
    if (!shell.inAppAlertsEnabled) return;

    final title = message.data['title']?.toString().trim().isNotEmpty == true
        ? message.data['title'].toString().trim()
        : (message.notification?.title?.trim().isNotEmpty == true
            ? message.notification!.title!.trim()
            : 'رسالة من الإدارة');
    final body = message.data['body']?.toString().trim().isNotEmpty == true
        ? message.data['body'].toString().trim()
        : (message.notification?.body?.trim() ?? '');

    final tapped = await showInAppNotificationBanner(
      context: context,
      title: title,
      body: body.isNotEmpty ? body : 'لديك رسالة جديدة من إدارة التطبيق',
      accentColor: const Color(0xFF007A7A),
      icon: Icons.campaign_rounded,
    );
    if (!mounted || !tapped) return;
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
    );
  }

  Future<void> _onLifecycleRefresh() async {
    await PushNotificationService.instance.onAppResumed();
    if (!mounted) return;
    await context.shellProvider.syncUserNotificationsFromServer();
    await context.courierProvider.refreshCourierApprovalIfNeeded();
    await _syncIncomingCallWatcher();
  }

  Future<void> _syncIncomingCallWatcher() async {
    final auth = context.authProvider;
    final phone = auth.authPhone?.trim() ?? '';
    if (!auth.hasPhoneSession || phone.isEmpty) {
      _watchedPhone = null;
      IncomingCallWatcher.instance.unbind();
      return;
    }

    await PushNotificationService.instance.ensureUserBinding(phone);
    if (auth.userRole == 'driver') {
      final taxi = context.read<TaxiProvider>();
      final driver = context.driverProvider;
      final presence = DriverPresenceService.instance;
      // لا نعيد بدء الخدمة إذا كانت تعمل بالفعل لتجنب قطع التدفق
      if (!presence.isRunning) {
        await presence.restoreIfNeeded(
          phone: phone,
          taxiProvider: taxi,
          readProfile: () => driver.driverProfile,
          writeProfile: driver.setDriverProfile,
        );
      } else {
        // فقط نضمن أن الـ heartbeat سيعيد الاتصال إذا انقطع
        await presence.ensureOnline();
      }
    }
    if (_watchedPhone == phone && IncomingCallWatcher.instance.isActive) return;
    _watchedPhone = phone;
    IncomingCallWatcher.instance.bind(phone);
  }

  void _handleIncomingCall(Map<String, dynamic> data) {
    IncomingCallCoordinator.present(data);
  }

  void _handleCallCancelled(String callId) {
    // يُعلم شاشة المكالمة الواردة بإلغاء المتصل لإيقاف الرنين
    IncomingCallCoordinator.present({
      'eventKey': 'call:cancelled',
      'callLogId': callId,
    });
  }

  @override
  void dispose() {
    _tokenRebindTimer?.cancel();
    _tokenRebindTimer = null;
    WidgetsBinding.instance.removeObserver(this);
    IncomingCallWatcher.instance.onIncomingCall = null;
    IncomingCallWatcher.instance.onCallCancelled = null;
    IncomingCallWatcher.instance.unbind();
    PushNotificationInbox.onTaxiIncomingPush = null;
    PushNotificationInbox.onTaxiStatusPush = null;
    PushNotificationService.instance.onAdminMessage = null;
    _taxiProvider?.onNewIncomingRequests = null;
    _taxiProvider = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_onLifecycleRefresh());
      return;
    }
    // لا نوقف المراقبة عند inactive — يحدث كثيراً أثناء المحادثة والمكالمة.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      IncomingCallWatcher.instance.unbind();
      _watchedPhone = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watchShellProvider();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_syncIncomingCallWatcher());
    });
    return widget.child;
  }
}
