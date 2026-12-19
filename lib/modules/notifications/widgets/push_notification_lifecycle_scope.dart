import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/push_notification_service.dart';
import '../services/push_notification_inbox.dart';
import '../services/incoming_alert_ledger.dart';
import '../../common/screens/notifications_screen.dart';
import '../widgets/in_app_notification_banner.dart';
import '../../taxi/models/taxi_request.dart';
import '../../taxi/providers/taxi_provider.dart';
import '../../taxi/utils/taxi_rating_navigation.dart';
import '../../taxi/services/driver_presence_service.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../../auth/services/auth_service.dart';
import '../../driver/services/driver_service.dart';
import '../../../models/app_notification.dart';
import '../../../providers/app_shell_context.dart';
import '../../driver/providers/driver_provider_context.dart';
import '../../courier/providers/courier_provider_context.dart';
import '../../../services/incoming_call_watcher.dart';
import '../../../services/incoming_call_coordinator.dart';
import '../../../services/taxi_request_coordinator.dart';
import '../../taxi/utils/taxi_driver_location.dart';
import '../../taxi/utils/taxi_driver_pickup_road_distance.dart';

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
  final IncomingAlertLedger _incomingAlerts = IncomingAlertLedger();
  TaxiProvider? _taxiProvider;
  Timer? _tokenRebindTimer;
  // آخر حالة رُبط عليها الجهاز (رقم + هل هو كابتن) — الربط يُعاد عند تغيّرها فقط.
  String? _syncedBindingKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    IncomingCallWatcher.instance.onIncomingCall = _handleIncomingCall;
    IncomingCallWatcher.instance.onCallCancelled = _handleCallCancelled;
    PushNotificationInbox.onTaxiIncomingPush = _handleTaxiIncomingPush;
    PushNotificationInbox.onTaxiStatusPush = _handleTaxiStatusPush;
    PushNotificationService.instance.onAdminMessage = _handleAdminMessage;
    PushNotificationService.instance.onForegroundInApp = _handleForegroundInApp;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_onLifecycleRefresh());
      if (!mounted) return;
      _taxiProvider = context.read<TaxiProvider>();
      _taxiProvider!.onNewIncomingRequests = _handleNewIncomingRequests;
      // إشعار محلي فتح التطبيق وهو مغلق (طلب، محادثة، قبول/رفض الكابتن).
      unawaited(PushNotificationInbox.consumeLaunchNotification());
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

  /// يستقبل إشعارات التكسي إذا كان مسجّلاً كسائق معتمد — حتى لو الدور الحالي زبون/تاجر.
  bool _canReceiveDriverTaxiAlerts() {
    if (!mounted) return false;
    final driver = context.driverProvider;
    return driver.hasDriverProfile && driver.isDriverApproved;
  }

  Future<void> _handleTaxiIncomingPush() async {
    if (!mounted) return;
    if (!_canReceiveDriverTaxiAlerts()) return;
    await context.read<TaxiProvider>().fetchIncomingRequests();
  }

  Future<void> _handleNewIncomingRequests(List<TaxiRequest> requests) async {
    if (!mounted || requests.isEmpty) return;
    if (!_canReceiveDriverTaxiAlerts()) return;

    final fresh = <TaxiRequest>[];
    for (final request in requests) {
      final id = request.id.trim();
      if (id.isEmpty || PushNotificationInbox.isDriverDeclined(id)) continue;
      if (!_incomingAlerts.shouldAlertFromList(
        id,
        fare: request.fare,
        round: request.renewRound,
      )) {
        continue;
      }
      fresh.add(request);
    }
    if (fresh.isEmpty) return;

    final primary = fresh.first;
    final isAdmin = primary.isAdminCustomer;
    final title = isAdmin
        ? '🚕 الادمن'
        : '🚕 طلب تكسي جديد';
    var body = isAdmin
        ? 'طلب الادمن — افتح الطلب لعرض التفاصيل.'
        : (primary.pickupAddress.trim().isNotEmpty
            ? 'من: ${primary.pickupAddress}'
            : 'لديك طلب خدمة توصيل جديد');

    final (driverLat, driverLng) = resolveDriverMapLatLng(context);
    final awayLabel = await TaxiDriverPickupRoadDistance.awayLabel(
      driverLat: driverLat,
      driverLng: driverLng,
      pickupLat: primary.pickupLat,
      pickupLng: primary.pickupLng,
    );
    if (awayLabel != null && awayLabel.isNotEmpty) {
      body = '$awayLabel · $body';
    }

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
        'driverAwayLabel': awayLabel ?? '',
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

    if (TaxiRequestCoordinator.shouldAutoPresent) {
      unawaited(TaxiRequestCoordinator.presentRequest(primary, force: true));
    }

    final shell = context.shellProvider;
    if (!shell.inAppAlertsEnabled) return;
    await showInAppNotificationBanner(
      context: context,
      title: title,
      body: body,
      accentColor: const Color(0xFF68C828),
      icon: Icons.local_taxi_rounded,
      autoHide: const Duration(seconds: 6),
      dedupeKey: 'taxi:pool_new:${primary.id}',
    );
  }

  Future<void> _handleTaxiStatusPush(Map<String, dynamic> data) async {
    if (!mounted) return;
    final taxi = context.read<TaxiProvider>();
    final eventKey = data['eventKey']?.toString() ?? '';
    final audience = data['audience']?.toString() ?? '';
    final isDriverDirected = audience == 'driver' ||
        eventKey.contains(':pool_new') ||
        eventKey.contains(':pool_returned') ||
        eventKey == 'taxi:cancelled';

    if (_canReceiveDriverTaxiAlerts() && isDriverDirected) {
      if (eventKey == 'taxi:admin_assigned') {
        await taxi.loadDriverActiveRequest();
        if (!mounted) return;
        if (context.shellProvider.inAppAlertsEnabled) {
          unawaited(showInAppNotificationBanner(
            context: context,
            title: 'تم تعيينك للرحلة',
            body: 'عيّنتك الإدارة لرحلة — افتح التطبيق للمتابعة',
            accentColor: const Color(0xFF68C828),
            icon: Icons.assignment_ind_rounded,
            autoHide: const Duration(seconds: 6),
            dedupeKey: 'taxi:admin_assigned:${data['requestId'] ?? data['orderId'] ?? ''}',
          ));
        }
        return;
      }
      if (eventKey == 'taxi:admin_unassigned') {
        await taxi.loadDriverActiveRequest();
        await taxi.fetchIncomingRequests();
        if (!mounted) return;
        if (context.shellProvider.inAppAlertsEnabled) {
          unawaited(showInAppNotificationBanner(
            context: context,
            title: 'تم سحب الرحلة',
            body: 'أعادت الإدارة تعيين هذه الرحلة لكابتن آخر',
            accentColor: const Color(0xFFDC2626),
            icon: Icons.swap_horiz_rounded,
            autoHide: const Duration(seconds: 5),
            dedupeKey: 'taxi:admin_unassigned:${data['requestId'] ?? data['orderId'] ?? ''}',
          ));
        }
        return;
      }
      if (eventKey == 'taxi:pool_new' ||
          eventKey == 'taxi:hurry_bump' ||
          eventKey.contains(':pool_returned')) {
        final requestId = (data['requestId'] ?? data['orderId'] ?? '')
            .toString()
            .trim();
        final fare =
            num.tryParse(data['fare']?.toString() ?? '')?.toInt() ?? 0;
        if (requestId.isNotEmpty &&
            !PushNotificationInbox.isDriverDeclined(requestId) &&
            _incomingAlerts.shouldAlertFromPush(
              requestId,
              fare: fare,
              round: int.tryParse(data['renewRound']?.toString() ?? ''),
            )) {
          final isAdmin = data['isAdminCustomer']?.toString() == '1' ||
              data['isAdminCustomer']?.toString() == 'true';
          final title = (data['title'] ?? '').toString().trim().isNotEmpty
              ? data['title'].toString().trim()
              : (isAdmin
                  ? '🚕 الادمن'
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
              accentColor: const Color(0xFF68C828),
              icon: Icons.local_taxi_rounded,
              autoHide: const Duration(seconds: 6),
              dedupeKey: eventKey.isNotEmpty
                  ? '$eventKey:$requestId:$fare'
                  : 'taxi:pool_new:$requestId',
            ));
          }
          final requestData = PushNotificationInbox.taxiRequestDataFromMessageData(
            data,
            requestId,
          );
          if (requestData != null) {
            final request = TaxiRequest.fromMap(requestData);
            if (request.id.isNotEmpty) {
              if (taxi.injectIncomingRequest(request)) {
                TaxiRequestCoordinator.presentFromMap(requestData, force: true);
              }
            }
          }
        }
      } else if (eventKey == 'taxi:cancelled') {
        // أزل الطلب من القائمة. تنبيه الإلغاء الأحمر فقط للكابتن
        // الذي كان معيّناً على الرحلة — وليس لكل من يستقبل بث الـ pool.
        final requestId = (data['requestId'] ?? data['orderId'] ?? '')
            .toString()
            .trim();
        final assignedId = taxi.currentRequest?.id.trim() ?? '';
        final wasAssignedDriver =
            requestId.isNotEmpty && assignedId == requestId;
        if (requestId.isNotEmpty) {
          PushNotificationInbox.cancelTaxiRequestNotification(requestId);
          taxi.handleIncomingCancelled(requestId);
          TaxiRequestCoordinator.dismissIfShowing(requestId);
        }
        if (wasAssignedDriver && context.shellProvider.inAppAlertsEnabled) {
          unawaited(showInAppNotificationBanner(
            context: context,
            title: 'تم إلغاء الرحلة',
            body: 'ألغى الزبون الطلب — أنت الآن متاح لطلبات جديدة.',
            accentColor: const Color(0xFFDC2626),
            icon: Icons.cancel_rounded,
            autoHide: const Duration(seconds: 5),
            dedupeKey: 'taxi:cancelled:$requestId',
          ));
        }
      }
      await taxi.loadDriverActiveRequest();
      await taxi.fetchIncomingRequests();
      return;
    }

    await taxi.loadActiveRequest();
    if (!mounted) return;

    final shell = context.shellProvider;

    // بانر داخلي لمراحل تقدم الرحلة — الزبون يرى التقدم حتى دون فتح الشاشة.
    if (eventKey.startsWith('taxi:')) {
      final stage = _tripStageBanner(eventKey, data);
      if (stage != null && shell.inAppAlertsEnabled) {
        unawaited(showInAppNotificationBanner(
          context: context,
          title: stage.title,
          body: stage.body,
          accentColor: const Color(0xFF68C828),
          icon: stage.icon,
          autoHide: const Duration(seconds: 5),
          dedupeKey: eventKey,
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
        accentColor: const Color(0xFF68C828),
        icon: Icons.swap_horiz_rounded,
        dedupeKey: 'taxi:trip_transferred',
      );
    }
  }

  /// نص ورمز البانر لكل مرحلة من مراحل الرحلة.
  ({String title, String body, IconData icon})? _tripStageBanner(
    String eventKey,
    Map<String, dynamic> data,
  ) {
    switch (eventKey) {
      case 'taxi:driver_accepted':
        final driverName = (data['driverName'] ?? '').toString().trim();
        return (
          title: 'تم قبول طلبك',
          body: driverName.isNotEmpty
              ? 'وافق الكابتن $driverName على طلبك وهو في الطريق إليك.'
              : 'وافق الكابتن على طلبك وهو في الطريق إليك.',
          icon: Icons.check_circle_rounded,
        );
      case 'taxi:admin_reassigned':
        final newCaptain = (data['driverName'] ?? '').toString().trim();
        return (
          title: 'تم تعيين كابتن جديد',
          body: newCaptain.isNotEmpty
              ? 'الكابتن $newCaptain سيتابع رحلتك — تم التحديث من الإدارة.'
              : 'تم تعيين كابتن جديد لرحلتك من الإدارة.',
          icon: Icons.swap_horiz_rounded,
        );
      case 'taxi:driver_arrived':
        return (
          title: 'وصل الكابتن',
          body: 'الكابتن في مكان الالتقاء وهو بانتظارك.',
          icon: Icons.place_rounded,
        );
      case 'taxi:trip_completed':
        return (
          title: 'اكتملت الرحلة',
          body: 'شكراً لأستخدامك تكسي الغيث — قيّم تجربتك مع الكابتن.',
          icon: Icons.check_circle_rounded,
        );
      case 'taxi:trip_cancelled':
      case 'taxi:cancel_approved':
        return (
          title: 'أُلغيت الرحلة',
          body: 'تم إلغاء طلب التكسي.',
          icon: Icons.cancel_rounded,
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
      accentColor: const Color(0xFF4FA01A),
      icon: Icons.campaign_rounded,
      dedupeKey: message.data['eventKey']?.toString().trim().isNotEmpty == true
          ? message.data['eventKey'].toString().trim()
          : 'admin:${message.messageId}',
    );
    if (!mounted || !tapped) return;
    // هذا الويدجت فوق MaterialApp — لا Navigator في سياقه، نستعمل مفتاح الجذر.
    final navigator = PushNotificationService.rootNavigatorKey?.currentState;
    if (navigator == null || !navigator.mounted) return;
    await navigator.push(
      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
    );
  }

  void _handleForegroundInApp(RemoteMessage message) {
    if (!mounted) return;
    final eventKey = message.data['eventKey']?.toString() ?? '';
    if (eventKey == 'call:incoming' || eventKey == 'call:cancelled') return;

    final categoryName = message.data['category']?.toString() ?? '';
    if (categoryName == 'taxi' || eventKey.startsWith('taxi:')) return;
    if (categoryName == 'admin' ||
        eventKey.startsWith('admin:') ||
        eventKey == 'admin:manual_push') {
      return;
    }

    final title = message.data['title']?.toString().trim().isNotEmpty == true
        ? message.data['title'].toString().trim()
        : (message.notification?.title?.trim().isNotEmpty == true
            ? message.notification!.title!.trim()
            : '');
    final body = message.data['body']?.toString().trim().isNotEmpty == true
        ? message.data['body'].toString().trim()
        : (message.notification?.body?.trim() ?? '');
    if (title.isEmpty && body.isEmpty) return;

    // احفظ الإشعار بجمهور الرسالة نفسه (تاجر/مندوب/سائق...) وليس الدور الحالي فقط.
    final messageAudience = message.data['audience']?.toString().trim();
    final audience = (messageAudience != null && messageAudience.isNotEmpty)
        ? messageAudience
        : (notificationAudienceForRole(context.authProvider.userRole) ??
            'customer');
    final category = _inboxCategoryForPush(categoryName, eventKey);
    final dedupe = eventKey.isNotEmpty
        ? eventKey
        : 'push:${message.messageId ?? title.hashCode}';

    context.shellProvider.addNotification(
      title.isNotEmpty ? title : 'إشعار جديد',
      body.isNotEmpty ? body : 'لديك إشعار جديد داخل التطبيق',
      audience: audience,
      category: category,
      eventKey: dedupe,
    );
  }

  NotificationCategory _inboxCategoryForPush(String category, String eventKey) {
    if (category == 'delivery' ||
        eventKey.contains('delivery') ||
        eventKey.startsWith('driver:')) {
      return NotificationCategory.delivery;
    }
    if (category == 'order' || eventKey.contains('order')) {
      return NotificationCategory.order;
    }
    if (eventKey == 'chat:new') return NotificationCategory.system;
    if (category == 'promo') return NotificationCategory.promo;
    if (category == 'account' || eventKey.contains('approval')) {
      return NotificationCategory.account;
    }
    return NotificationCategory.system;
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
    // أبقِ اتصال الكابتن نشطاً إذا كان مسجّلاً كسائق — حتى وهو بواجهة الزبون/التاجر.
    if (_canReceiveDriverTaxiAlerts()) {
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
    // قد يكون التطبيق انتقل للخلفية أثناء الانتظار أعلاه.
    if (!mounted) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.detached) {
      return;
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
    PushNotificationService.instance.onForegroundInApp = null;
    _taxiProvider?.onNewIncomingRequests = null;
    _taxiProvider = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      try {
        context.read<TaxiProvider>().setAppInBackground(false);
      } catch (_) {}
      unawaited(_onLifecycleRefresh());
      return;
    }
    // لا نوقف المراقبة عند inactive — يحدث كثيراً أثناء المحادثة والمكالمة.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      try {
        // في الخلفية/التطبيق مطفي: إشعار FCM الخارجي يكفي لطلبات التكسي.
        context.read<TaxiProvider>().setAppInBackground(true);
      } catch (_) {}
      IncomingCallWatcher.instance.unbind();
      _watchedPhone = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    // الربط عند الدخول/الخروج أو تبدّل صلاحية الكابتن فقط — لا مع كل إعادة رسم.
    // العودة للتطبيق والمؤقت الدوري يتكفلان بالباقي.
    final phone = context.select<AuthService, String>(
      (a) => a.hasPhoneSession ? (a.authPhone?.trim() ?? '') : '',
    );
    final isCaptain = context.select<DriverService, bool>(
      (d) => d.hasDriverProfile && d.isDriverApproved,
    );
    final bindingKey = '$phone|${phone.isNotEmpty && isCaptain}';
    if (bindingKey != _syncedBindingKey) {
      _syncedBindingKey = bindingKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_syncIncomingCallWatcher());
      });
    }
    return widget.child;
  }
}
