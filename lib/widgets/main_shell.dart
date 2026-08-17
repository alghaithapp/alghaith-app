import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:provider/provider.dart';
import 'package:animate_do/animate_do.dart';
import 'package:audioplayers/audioplayers.dart';
import '../core/theme/app_colors.dart';
import '../core/ui/app_bottom_nav_style.dart';
import '../services/app_realtime_service.dart';
import '../models/app_models.dart';
import '../modules/auth/providers/auth_provider_context.dart';
import '../modules/marketplace/providers/customer_checkout_context.dart';
import '../modules/notifications/widgets/in_app_notification_banner.dart';
import '../providers/app_shell_context.dart';
import '../providers/app_shell_provider.dart';
import '../utils/guest_gate.dart';
import '../modules/marketplace/screens/home_screen.dart';
import '../modules/marketplace/screens/cart_screen.dart';
import '../modules/marketplace/screens/orders_screen.dart';
import '../modules/common/screens/account_screen.dart';
import '../modules/marketplace/screens/favorites_screen.dart';
import '../modules/taxi/providers/taxi_provider.dart';
import '../utils/role_switch_notifications.dart';
import '../modules/notifications/widgets/customer_order_notifications.dart';
import 'safe_bottom_bar.dart';
import 'order_tracking_sheet.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _currentIndex = 0;
  final GlobalKey<NavigatorState> _homeNavigatorKey = GlobalKey<NavigatorState>();
  Timer? _orderRefreshTimer;
  Map<String, CustomerOrderSnapshot> _lastOrderSnapshots = {};
  OverlayEntry? _notificationEntry;
  final List<CustomerBannerData> _pendingBanners = [];
  late final AppShellProvider _shellProvider;

  // تنبيه تسجيل الدخول للضيف — يظهر مرة واحدة بعد ~10 ثوانٍ من التصفح.
  Timer? _guestPromptTimer;
  bool _guestPromptShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _shellProvider = context.shellProvider;
    _shellProvider.addListener(_onShellProviderChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final checkout = context.checkoutProvider;
      _lastOrderSnapshots = {
        for (final order in checkout.orders)
          order.id: CustomerOrderSnapshot(
            statusKey: order.statusKey,
            deliveryStatusKey: order.deliveryStatusKey,
          ),
      };
      checkout.refreshOrders();
      _orderRefreshTimer = Timer.periodic(const Duration(seconds: 22), (_) {
        _pollCustomerOrders();
      });
      // تحديث فوري لطلبات الزبون عبر الـ Socket بدل انتظار دورة الاستطلاع.
      final authPhone = context.authProvider.authPhone?.trim();
      if (authPhone != null && authPhone.isNotEmpty) {
        AppRealtimeService.instance.connectCustomer(
          phone: authPhone,
          onOrderStatus: (_) {
            if (mounted) unawaited(_performCustomerOrderRefresh());
          },
        );
      }
      RoleSwitchNotificationPresenter.showIfNeeded(context);
      _openPendingOrderDetail();
      _guestPromptTimer = Timer(
        const Duration(seconds: 10),
        _maybeShowGuestLoginPrompt,
      );
    });
  }

  @override
  void dispose() {
    _shellProvider.removeListener(_onShellProviderChanged);
    WidgetsBinding.instance.removeObserver(this);
    _orderRefreshTimer?.cancel();
    _guestPromptTimer?.cancel();
    _notificationEntry?.remove();
    super.dispose();
  }

  void _onShellProviderChanged() {
    if (!mounted) return;
    final tab = _shellProvider.takePendingMainTab();
    if (tab == null) return;
    final clamped = tab.clamp(0, 4);
    if (_currentIndex != clamped) {
      setState(() => _currentIndex = clamped);
    }
  }

  /// بعد ~10 ثوانٍ من التصفح كضيف يظهر بانر غير مزعج يدعو لتسجيل الدخول.
  /// يظهر مرة واحدة فقط لكل جلسة (يمكن إغلاقه)، والنقر عليه يفتح صفحة الدخول.
  Future<void> _maybeShowGuestLoginPrompt() async {
    if (!mounted || _guestPromptShown) return;
    _guestPromptShown = true;
    if (context.authProvider.hasPhoneSession) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final tapped = await showInAppNotificationBanner(
      context: context,
      title: 'سجّل دخولك للاستفادة من خدمات الغيث',
      body: 'إنشاء حساب مجاني خلال ثوانٍ — لتتبع طلباتك وحجز التكسي وطلب التوصيل.',
      accentColor: AppColors.primary,
      icon: Icons.person_add_alt_1_rounded,
      autoHide: const Duration(seconds: 6),
    );
    if (!mounted) return;
    if (tapped) {
      GuestGate.exitGuestToLogin(context);
    }
  }

  Widget _buildHomeTab() {
    return Navigator(
      key: _homeNavigatorKey,
      onGenerateRoute: (settings) {
        return CupertinoPageRoute(
          settings: settings,
          builder: (context) {
            if (settings.name == '/') {
              return const HomeScreen();
            }
            return const HomeScreen();
          },
        );
      },
    );
  }

  Future<void> _pollCustomerOrders() async {
    if (!mounted) return;
    // عند اتصال السوكيت تحدّث أحداث order:status القائمة والبانرات لحظياً —
    // لا حاجة للاستطلاع الدوري (نكتفي بمؤقت الجرس).
    if (AppRealtimeService.instance.isConnected) {
      context.checkoutProvider.tickNotificationTimers();
      return;
    }
    await _performCustomerOrderRefresh();
  }

  Future<void> _performCustomerOrderRefresh() async {
    if (!mounted) return;
    final checkout = context.checkoutProvider;
    await checkout.refreshOrders();
    if (!mounted) return;
    checkout.tickNotificationTimers();

    for (final order in checkout.orders) {
      final previous = _lastOrderSnapshots[order.id];
      final banner = detectCustomerOrderBanner(
        order: order,
        previous: previous,
      );
      if (banner != null && context.shellProvider.inAppAlertsEnabled) {
        _pendingBanners.add(banner);
      }
    }

    _lastOrderSnapshots = {
      for (final order in checkout.orders)
        order.id: CustomerOrderSnapshot(
          statusKey: order.statusKey,
          deliveryStatusKey: order.deliveryStatusKey,
        ),
    };

    if (context.shellProvider.inAppAlertsEnabled) {
      _showNextCustomerBanner();
    } else {
      _pendingBanners.clear();
    }
  }

  void _showNextCustomerBanner() {
    if (!context.shellProvider.inAppAlertsEnabled) {
      _pendingBanners.clear();
      return;
    }
    if (_notificationEntry != null) return;
    if (_pendingBanners.isEmpty) return;
    final data = _pendingBanners.removeAt(0);
    _showCustomerBanner(data);
  }

  Future<void> _playBannerSound() async {
    final player = AudioPlayer();
    try {
      await player.play(AssetSource('sounds/alghaith_notify.wav'));
    } catch (_) {
      // إشعار النظام يبقى مسار الصوت الأساسي.
    } finally {
      await player.dispose();
    }
  }

  void _showCustomerBanner(CustomerBannerData data) {
    if (!context.shellProvider.inAppAlertsEnabled) return;
    unawaited(_playBannerSound());
    _notificationEntry?.remove();
    _notificationEntry = null;

    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => CustomerOrderNotificationBanner(
        data: data,
        onTap: () {
          context.shellProvider.markNotificationsReadForOrder(
                data.orderNumber,
                'customer',
              );
          entry.remove();
          _notificationEntry = null;
          setState(() => _currentIndex = 3);
          _showNextCustomerBanner();
        },
        onDismiss: () {
          entry.remove();
          _notificationEntry = null;
          _showNextCustomerBanner();
        },
      ),
    );
    _notificationEntry = entry;
    overlay.insert(entry);
  }

  void _openPendingOrderDetail() {
    if (!mounted) return;
    final orderId = context.shellProvider.takePendingOrderId('customer');
    if (orderId == null || orderId.isEmpty) return;

    Future.delayed(const Duration(milliseconds: 500), () async {
      if (!mounted) return;
      var order = context.checkoutProvider.orders
          .where((o) => o.id == orderId)
          .firstOrNull;
      if (order == null) {
        await context.checkoutProvider.refreshOrders();
        if (!mounted) return;
        order = context.checkoutProvider.orders
            .where((o) => o.id == orderId)
            .firstOrNull;
      }
      if (order == null || !mounted) return;
      showCupertinoModalPopup(
        context: context,
        builder: (context) => OrderTrackingSheet(order: order!),
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _pollCustomerOrders();
    }
  }

  int _activeTaxiCount() {
    final request = context.watch<TaxiProvider>().currentRequest;
    if (request == null) return 0;
    if (request.isCompleted || request.isCancelled) return 0;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final checkout = context.watchCheckoutProvider();
    final cartCount = checkout.cartCount;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final screens = [
      _buildHomeTab(),
      const FavoritesScreen(),
      const CartScreen(),
      const OrdersScreen(),
      const AccountScreen(),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
          return;
        }

        final homeNav = _homeNavigatorKey.currentState;
        if (homeNav != null && homeNav.canPop()) {
          homeNav.pop();
          return;
        }

        final shouldExit = await showDialog<bool>(
          context: context,
          barrierColor: Colors.black54,
          builder: (dialogContext) {
            return AlertDialog(
              backgroundColor: AppColors.card,
              surfaceTintColor: AppColors.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              title: const Text(
                'تأكيد الخروج',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  color: AppColors.primary,
                ),
              ),
              content: const Text(
                'هل تريد الخروج من تطبيق الغيث؟',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  height: 1.5,
                  color: AppColors.textPrimary,
                ),
              ),
              actionsAlignment: MainAxisAlignment.start,
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textSecondary,
                  ),
                  child: const Text(
                    'إلغاء',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'خروج',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            );
          },
        );
        if (shouldExit == true) {
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor:
            isDark ? const Color(0xFF111111) : const Color(0xFFF2F2F7),
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _currentIndex,
            children: screens,
          ),
        ),
        bottomNavigationBar: SafeBottomBar(
          color: isDark
              ? const Color(0xFF1A1A1A)
              : Colors.white.withValues(alpha: 0.95),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.05),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
          child: SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildNavItem(0, CupertinoIcons.house_fill, 'الرئيسية'),
                  _buildNavItem(1, CupertinoIcons.heart_fill, 'المفضلة'),
                  _buildSpecialCartItemCompact(
                      2, CupertinoIcons.shopping_cart, cartCount),
                  _buildNavItem(3, CupertinoIcons.doc_text_fill, 'طلباتي',
                      badgeCount: checkout.customerActiveOrdersCount +
                          _activeTaxiCount()),
                  _buildNavItem(4, CupertinoIcons.person_fill, 'حسابي'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label,
      {int badgeCount = 0}) {
    final checkout = context.checkoutProvider;
    bool isActive = _currentIndex == index;
    final iconWidget = badgeCount > 0
        ? Badge(
            label: Text('$badgeCount'),
            child: Icon(icon,
                color: isActive
                    ? AppBottomNavStyle.activeColor
                    : CupertinoColors.systemGrey,
                size: 34),
          )
        : Icon(icon,
            color: isActive
                ? AppBottomNavStyle.activeColor
                : CupertinoColors.systemGrey,
            size: 34);
    return GestureDetector(
      onTap: () {
        if (index == 0) {
          checkout.resetHomeCategory();
          _homeNavigatorKey.currentState?.popUntil((route) => route.isFirst);
        }
        setState(() => _currentIndex = index);
      },
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          isActive
              ? FadeInUp(
                  duration: const Duration(milliseconds: 300),
                  child: iconWidget)
              : iconWidget,
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
                fontSize: 10,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                color: isActive
                    ? AppBottomNavStyle.activeColor
                    : CupertinoColors.systemGrey,
                fontFamily: 'Cairo'),
          )
        ],
      ),
    );
  }

  Widget _buildSpecialCartItemCompact(int index, IconData icon, int count) {
    return GestureDetector(
      onTap: () => setState(() => _currentIndex = index),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.translate(
            offset: const Offset(0, -4),
            child: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                gradient: AppBottomNavStyle.primaryGradient,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.22),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.accent.withValues(alpha: 0.28),
                    blurRadius: 16,
                    spreadRadius: 1,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Center(
                    child: Icon(icon, color: Colors.white, size: 27),
                  ),
                  if (count > 0)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        width: 20,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: Colors.white, width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.25),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Text(
                          count > 99 ? '99+' : '$count',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
