import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/realtime/realtime_subscription_mixin.dart';
import '../../../core/theme/app_colors.dart';
import '../../notifications/services/push_notification_service.dart';
import '../../taxi/providers/taxi_provider.dart';
import '../../taxi/models/taxi_request.dart';
import '../../taxi/screens/driver/driver_home_screen.dart';
import '../../taxi/screens/driver/driver_request_screen.dart';
import '../../taxi/screens/driver/driver_bazaar_screen.dart';
import '../../taxi/screens/driver/driver_earnings_screen.dart';
import '../../taxi/services/taxi_driver_background_sync.dart';
import '../../taxi/services/driver_presence_service.dart';
import '../../taxi/services/taxi_socket_service.dart';
import '../../../services/taxi_request_coordinator.dart';
import '../../taxi/widgets/driver_readiness_banner.dart';
import '../../auth/providers/auth_provider_context.dart';
import '../../courier/providers/courier_provider_context.dart';
import '../../../providers/app_shell_context.dart';
import '../services/driver_service.dart';
import '../../taxi/providers/taxi_provider_context.dart';
import '../../../utils/driver_profile_fields.dart';
import '../../../services/supabase_service.dart';
import '../../../services/app_realtime_service.dart';
import '../../../utils/role_notification_poller.dart';
import '../../../utils/role_switch_notifications.dart';
import '../../../widgets/safe_bottom_bar.dart';
import 'driver_account_screen.dart';
import 'driver_jobs_screen.dart';

class DriverShell extends StatefulWidget {
  const DriverShell({super.key});

  @override
  State<DriverShell> createState() => _DriverShellState();
}

class _DriverShellState extends State<DriverShell>
    with RealtimeSubscriptionMixin, WidgetsBindingObserver {
  int _currentIndex = 0;
  bool _isDesignatedBazaar = false;
  bool _startingTripTracking = false;
  late List<Widget> _screens = _buildScreens(false);

  List<Widget> _buildScreens(bool bazaar) {
    if (bazaar) {
      return const [
        DriverHomeScreen(),
        DriverRequestScreen(),
        DriverBazaarScreen(),
        DriverJobsScreen(),
        DriverEarningsScreen(),
        DriverAccountScreen(),
      ];
    }
    return const [
      DriverHomeScreen(),
      DriverRequestScreen(),
      DriverJobsScreen(),
      DriverEarningsScreen(),
      DriverAccountScreen(),
    ];
  }

  Future<void> _openPendingIncomingRequest(String requestId) async {
    if (!mounted) return;
    final taxi = context.read<TaxiProvider>();
    final id = requestId.trim();
    if (id.isEmpty) return;

    TaxiRequest? existing;
    for (final r in taxi.incomingRequests) {
      if (r.id == id) {
        existing = r;
        break;
      }
    }
    if (existing != null) {
      TaxiRequestCoordinator.presentRequest(existing, force: true);
    }

    try {
      final full = await taxi.getTaxiRequestById(id);
      if (!mounted) return;
      if (full != null &&
          full.id.isNotEmpty &&
          !full.isCancelled &&
          full.statusKey == 'pending') {
        if (taxi.injectIncomingRequest(full)) {
          TaxiRequestCoordinator.presentRequest(full, force: true);
        }
      }
    } catch (_) {}
    unawaited(taxi.fetchIncomingRequests());
  }

  Future<void> _applyBackgroundPendingRequests() async {
    if (!mounted) return;
    final pending = await TaxiDriverBackgroundSync.drainPendingRequests();
    if (!mounted || pending.isEmpty) return;
    final taxi = context.read<TaxiProvider>();
    for (final request in pending) {
      if (taxi.injectIncomingRequest(request)) {
        TaxiRequestCoordinator.presentRequest(request, force: true);
      }
    }
  }

  /// يجهّز الطلبات/الرحلات/الأرباح/التوصيل في الخلفية فور دخول الشِل.
  Future<void> _prefetchDriverWorkspace(String phone) async {
    if (!mounted) return;
    final taxi = context.read<TaxiProvider>();
    final courier = context.courierProvider;
    await Future.wait([
      taxi.fetchIncomingRequests().then((_) {}, onError: (_) {}),
      taxi.loadDriverActiveRequest().then((_) {}, onError: (_) {}),
      taxi.loadDriverHistory().then((_) {}, onError: (_) {}),
      taxi.refreshDriverTaxiRequests().then((_) {}, onError: (_) {}),
      taxi.refreshDriverPenaltyStatus().then((_) {}, onError: (_) {}),
      courier.refreshCourierOrders().then((_) {}, onError: (_) {}),
    ]);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // أسرع مسار: إن وُجد طلب معلّق من الإشعار، حاول عرضه في أول إطار.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      TaxiRequestCoordinator.flushPendingPresent(force: true);
      unawaited(_applyBackgroundPendingRequests());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      RoleSwitchNotificationPresenter.showIfNeeded(context);
      final shell = context.shellProvider;
      final phone = context.authProvider.authPhone;
      final taxi = context.read<TaxiProvider>();
      taxi.addListener(_onTaxiTripChanged);

      // التوجيه الفوري عند فتح التطبيق من إشعار
      final pendingTab = shell.takePendingDriverTab();
      if (pendingTab != null && pendingTab >= 0) {
        _currentIndex = pendingTab;
      }
      final pendingOrderId = shell.takePendingOrderId('driver');
      final openedFromTaxiNotification = (pendingOrderId != null &&
              pendingOrderId.isNotEmpty) ||
          TaxiRequestCoordinator.hasPendingPresent ||
          TaxiRequestCoordinator.isPresenting;

      if (pendingOrderId != null && pendingOrderId.isNotEmpty) {
        // اعرض فوراً من القائمة المحلية إن وُجد، ثم أكمل من الشبكة.
        unawaited(_openPendingIncomingRequest(pendingOrderId));
      }

      // أي طلب معلّق من الإشعار بانتظار جاهزية الـ Navigator.
      TaxiRequestCoordinator.flushPendingPresent(force: true);
      // شبكة أمان ثانية بعد إطار إضافي إن تأخر Navigator.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        TaxiRequestCoordinator.flushPendingPresent(force: true);
      });

      if (phone != null && phone.isNotEmpty) {
        // فحص تعيين البازار فوراً — الزر يظهر فقط لمن في قائمة لوحة الإدارة.
        unawaited(_checkBazaarDesignation());

        unawaited(_ensurePushBinding(phone));
        _initDriverLocation(phone);
        // استطلاع دوري للرحلة النشطة (احتياطي قوي إذا انقطع Realtime)
        taxi.startPolling(isDriver: true, phone: phone);
        _onTaxiTripChanged();

        void startHeavyPrefetch() {
          if (!mounted) return;
          unawaited(_prefetchDriverWorkspace(phone));
          // إعادة فحص بعد اكتمال الجلسة/الشبكة — قد تفشل المحاولة الأولى.
          unawaited(_checkBazaarDesignation());
          unawaited(context.courierProvider.refreshCourierOrders());
        }

        // عند الفتح من إشعار تكسي: أخّر التحميل الثقيل حتى لا يؤخر ظهور الطلب.
        if (openedFromTaxiNotification) {
          Future<void>.delayed(const Duration(seconds: 2), startHeavyPrefetch);
        } else {
          startHeavyPrefetch();
        }

        AppRealtimeService.instance.connectCourier(
          phone: phone,
          onPoolEvent: (_) {
            if (mounted) {
              unawaited(context.courierProvider.refreshCourierOrders());
            }
          },
          onOrderStatus: (_) {
            if (mounted) {
              unawaited(context.courierProvider.refreshCourierOrders());
            }
          },
        );

        final sub = SupabaseService.realtime.subscribeToTable(
          table: 'taxi_requests',
          filterColumn: 'driver_phone',
          filterValue: phone,
          onData: (_) {
            if (!context.mounted) return;
            context.read<TaxiProvider>().loadDriverActiveRequest();
          },
        );
        trackChannel(sub);
      }
    });
  }

  void _onTaxiTripChanged() {
    if (!mounted || _startingTripTracking ||
        DriverPresenceService.instance.isRunning) {
      return;
    }
    final taxi = context.read<TaxiProvider>();
    final trip = taxi.currentRequest;
    final phone = context.authProvider.authPhone;
    if (phone == null || phone.isEmpty || trip == null ||
        trip.isCompleted || trip.isCancelled) {
      return;
    }
    _startingTripTracking = true;
    unawaited(DriverPresenceService.instance
        .ensureTripTracking(phone: phone, taxiProvider: taxi)
        .whenComplete(() => _startingTripTracking = false));
  }

  Future<void> _checkBazaarDesignation() async {
    try {
      final ok = await context.read<TaxiProvider>().isDesignatedBazaarDriver();
      if (!mounted) return;
      if (_isDesignatedBazaar == ok) return;
      setState(() {
        _isDesignatedBazaar = ok;
        _screens = _buildScreens(ok);
        if (_currentIndex >= _screens.length) {
          _currentIndex = 0;
        }
      });
    } catch (_) {
      if (!mounted) return;
      if (!_isDesignatedBazaar) return;
      setState(() {
        _isDesignatedBazaar = false;
        _screens = _buildScreens(false);
        if (_currentIndex >= _screens.length) {
          _currentIndex = 0;
        }
      });
    }
  }

  Future<void> _ensurePushBinding(String phone) async {
    try {
      await PushNotificationService.instance.ensureUserBinding(phone);
      debugPrint('DriverShell: FCM token bound for $phone');
    } catch (e) {
      debugPrint('DriverShell: push binding error: $e');
    }
  }

  Future<void> _initDriverLocation(String phone) async {
    if (!mounted) return;
    final taxi = context.read<TaxiProvider>();
    final driverService = context.read<DriverService>();

    // اتصال Socket.io فوراً (قبل اكتمال فحوصات الجاهزية الشبكية) — الكابتن
    // يستقبل الطلبات اللحظية من أول لحظة حتى لو تأخر رفع «متصل».
    final earlyProfile = Map<String, dynamic>.from(
      driverService.driverProfile ?? {},
    );
    final earlyTaxiType = DriverProfileFields.taxiTypeOrDefault(earlyProfile);
    final earlyLat = (earlyProfile['latitude'] ?? earlyProfile['lat']) as num?;
    final earlyLng = (earlyProfile['longitude'] ?? earlyProfile['lng']) as num?;
    _connectTaxiSocket(taxiType: earlyTaxiType);

    // Catch-up فوري: لا ننتظر FCM/الموقع لعرض طلب معلّق موجود.
    taxi.startIncomingPolling(
      phone: phone,
      lat: earlyLat?.toDouble(),
      lng: earlyLng?.toDouble(),
      taxiType: earlyTaxiType,
    );

    await bootstrapDriverReadiness(
      driver: driverService,
      taxiProvider: taxi,
      phone: phone,
    );
    if (!mounted) return;

    final profile = Map<String, dynamic>.from(
      driverService.driverProfile ?? {},
    );
    final lat = (profile['latitude'] ?? profile['lat']) as num?;
    final lng = (profile['longitude'] ?? profile['lng']) as num?;
    final taxiType = DriverProfileFields.taxiTypeOrDefault(profile);

    if (lat != null && lng != null) {
      taxi.updateIncomingPollLocation(
        lat: lat.toDouble(),
        lng: lng.toDouble(),
      );
    }
    if (taxiType != earlyTaxiType) {
      taxi.updateIncomingPollTaxiType(taxiType);
      _connectTaxiSocket(taxiType: taxiType);
      unawaited(taxi.fetchIncomingRequests());
    }
  }

  /// ربط سوكيت الكابتن: ينضم لغرفة نوعه ويستقبل الطلبات الجديدة فوراً.
  void _connectTaxiSocket({required String taxiType}) {
    if (!mounted) return;
    TaxiSocketService.instance.connectDriver(
      taxiType: taxiType,
      driverPhone: context.authProvider.authPhone,
      onPoolNew: (data) {
        if (!mounted) return;
        final taxiProvider = context.read<TaxiProvider>();
        final active = taxiProvider.currentRequest;
        final busyOnTrip = active != null &&
            active.id.isNotEmpty &&
            !active.isCompleted &&
            !active.isCancelled;
        if (busyOnTrip) return;
        final request = TaxiRequest.fromMap(data);
        if (request.isBazaarDelivery && !_isDesignatedBazaar) return;
        final myPhone = context.authProvider.authPhone;
        if (request.isHiddenByEconomicPriorityFor(myPhone)) return;
        if (request.id.isNotEmpty) {
          final accepted = taxiProvider.injectIncomingRequest(request);
          if (accepted) {
            TaxiRequestCoordinator.presentRequest(request, force: true);
          }
        }
        // مزامنة خلفية فقط — العرض الفوري تم عبر inject أعلاه.
        unawaited(taxiProvider.fetchIncomingRequests());
      },
      onCancelled: (data) {
        if (!mounted) return;
        final taxiProvider = context.read<TaxiProvider>();
        final requestId = (data['requestId'] ?? data['id'] ?? '')
            .toString()
            .trim();
        if (requestId.isNotEmpty) {
          taxiProvider.handleIncomingCancelled(requestId);
          TaxiRequestCoordinator.dismissIfShowing(requestId);
        }
        unawaited(taxiProvider.fetchIncomingRequests());
        unawaited(taxiProvider.loadDriverActiveRequest());
      },
      // طلب موقع حي من الخادم قبل الرادار — نرسل موقعاً طازجاً فوراً.
      onLocationPing: () {
        unawaited(TaxiDriverBackgroundSync.reportLiveLocation());
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkBazaarDesignation());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final taxi = context.read<TaxiProvider>();
    taxi.removeListener(_onTaxiTripChanged);
    taxi.stopPolling();
    disposeRealtime();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _resolvePendingNavigation();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const accentColor = AppColors.accent;
    final taxi = context.watch<TaxiProvider>();
    final frozen = taxi.isDriverPenaltyFrozen;
    final remainingMinutes = (() {
      final raw = taxi.driverPenaltyStatus?['remainingMs'];
      final ms = raw is num ? raw.toInt() : int.tryParse('$raw') ?? 0;
      return (ms / 60000).ceil().clamp(1, 999);
    })();

    return RoleNotificationPoller(
      role: 'driver',
      onRefresh: (context) async {
        await Future.wait([
          context.taxiProvider.refreshDriverTaxiRequests(),
          context.courierProvider.refreshCourierOrders(),
          context.taxiProvider.refreshDriverPenaltyStatus(),
        ]);
      },
      pollBanners: (context) => context.taxiProvider.pollTaxiBanners(),
      child: Scaffold(
        backgroundColor:
            isDark ? const Color(0xFF111111) : const Color(0xFFF2F2F7),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (frozen)
                Material(
                  color: const Color(0xFFB91C1C),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const Icon(Icons.block_rounded, color: Colors.white, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'حسابك محظور مؤقتاً بسبب عقوبات الإلغاء.\n'
                            'يمكنك استقبال الطلبات بعد حوالي $remainingMinutes دقيقة.',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const DriverReadinessBanner(),
              Expanded(
                // IndexedStack يُبقي كل التبويبات حيّة — لا إعادة تحميل عند التنقّل.
                child: IndexedStack(
                  index: _currentIndex.clamp(0, _screens.length - 1),
                  children: _screens,
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeBottomBar(
          color: isDark
              ? const Color(0xFF1A1A1A)
              : Colors.white.withValues(alpha: 0.95),
          boxShadow: [
            BoxShadow(
              color: accentColor.withValues(alpha: isDark ? 0.18 : 0.08),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
          child: SizedBox(
            height: 76,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _navItem(0, CupertinoIcons.house_fill, accentColor, 'الرئيسية'),
                _navItem(1, CupertinoIcons.bell_fill, accentColor, 'الطلبات',
                    badge: _pendingCount(context)),
                if (_isDesignatedBazaar)
                  _navItem(2, Icons.storefront_rounded, accentColor, 'البازار',
                      badge: _bazaarBadge(context)),
                _navItem(
                  _isDesignatedBazaar ? 3 : 2,
                  Icons.route_rounded,
                  accentColor,
                  'رحلاتي',
                ),
                _navItem(
                  _isDesignatedBazaar ? 4 : 3,
                  CupertinoIcons.money_dollar_circle_fill,
                  accentColor,
                  'الأرباح',
                ),
                _navItem(
                  _isDesignatedBazaar ? 5 : 4,
                  CupertinoIcons.person_fill,
                  accentColor,
                  'الحساب',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// التوجيه الفوري عند فتح التطبيق من إشعار (حتى لو كان التطبيق في الخلفية)
  void _resolvePendingNavigation() {
    final shell = context.shellProvider;
    final pendingTab = shell.takePendingDriverTab();
    if (pendingTab != null && pendingTab >= 0 && pendingTab != _currentIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _currentIndex = pendingTab);
        final pendingOrderId = shell.takePendingOrderId('driver');
        if (pendingOrderId != null && pendingOrderId.isNotEmpty) {
          unawaited(_openPendingIncomingRequest(pendingOrderId));
          unawaited(context.courierProvider.refreshCourierOrders());
        }
        TaxiRequestCoordinator.flushPendingPresent(force: true);
      });
    }
  }

  int _pendingCount(BuildContext context) {
    final taxiCount =
        context.watch<TaxiProvider>().visibleTaxiIncomingRequests.length;
    final deliveryCount =
        context.watchCourierProvider().deliveryIncomingOrders.length;
    return taxiCount + deliveryCount;
  }

  int _bazaarBadge(BuildContext context) {
    final active = context.watch<TaxiProvider>().currentRequest;
    if (active != null &&
        active.isBazaarDelivery &&
        !active.isCompleted &&
        !active.isCancelled) {
      return 1;
    }
    return 0;
  }

  Widget _navItem(int index, IconData icon, Color accentColor, String label,
      {int badge = 0}) {
    final isActive = _currentIndex == index;
    final iconWidget = Icon(icon,
        color: isActive ? accentColor : CupertinoColors.systemGrey, size: 39);

    return GestureDetector(
      onTap: () => setState(() => _currentIndex = index),
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          badge > 0
              ? Badge(
                  label: Text('$badge'),
                  child: iconWidget,
                )
              : iconWidget,
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              color: isActive ? accentColor : CupertinoColors.systemGrey,
              fontFamily: 'Cairo',
            ),
          ),
        ],
      ),
    );
  }
}
