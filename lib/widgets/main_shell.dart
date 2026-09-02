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
import '../modules/auth/providers/auth_provider_context.dart';
import '../modules/marketplace/providers/customer_checkout_context.dart';
import '../providers/app_shell_context.dart';
import '../providers/app_shell_provider.dart';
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
    });
  }

  @override
  void dispose() {
    _shellProvider.removeListener(_onShellProviderChanged);
    WidgetsBinding.instance.removeObserver(this);
    _orderRefreshTimer?.cancel();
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
            height: 78,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _AnimatedBottomNavItem(
                    index: 0,
                    icon: CupertinoIcons.house_fill,
                    label: 'الرئيسية',
                    isActive: _currentIndex == 0,
                    onTap: () {
                      checkout.resetHomeCategory();
                      _homeNavigatorKey.currentState
                          ?.popUntil((route) => route.isFirst);
                      setState(() => _currentIndex = 0);
                    },
                  ),
                  _AnimatedBottomNavItem(
                    index: 1,
                    icon: CupertinoIcons.heart_fill,
                    label: 'المفضلة',
                    isActive: _currentIndex == 1,
                    onTap: () => setState(() => _currentIndex = 1),
                  ),
                  _AnimatedCartNavItem(
                    isActive: _currentIndex == 2,
                    count: cartCount,
                    onTap: () => setState(() => _currentIndex = 2),
                  ),
                  _AnimatedBottomNavItem(
                    index: 3,
                    icon: CupertinoIcons.doc_text_fill,
                    label: 'طلباتي',
                    isActive: _currentIndex == 3,
                    badgeCount: checkout.customerActiveOrdersCount +
                        _activeTaxiCount(),
                    onTap: () => setState(() => _currentIndex = 3),
                  ),
                  _AnimatedBottomNavItem(
                    index: 4,
                    icon: CupertinoIcons.person_fill,
                    label: 'حسابي',
                    isActive: _currentIndex == 4,
                    onTap: () => setState(() => _currentIndex = 4),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// عنصر شريط سفلي: Bounce عند الضغط + تكبير عند التفعيل + مؤشر متحرك + نبضة للشارة.
class _AnimatedBottomNavItem extends StatefulWidget {
  const _AnimatedBottomNavItem({
    required this.index,
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.badgeCount = 0,
  });

  final int index;
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  State<_AnimatedBottomNavItem> createState() => _AnimatedBottomNavItemState();
}

class _AnimatedBottomNavItemState extends State<_AnimatedBottomNavItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.isActive;
    final color =
        active ? AppBottomNavStyle.activeColor : CupertinoColors.systemGrey;
    final icon = Icon(widget.icon, color: color, size: active ? 30 : 26);

    Widget iconLayer = icon;
    if (widget.badgeCount > 0) {
      iconLayer = Badge(
        label: Text('${widget.badgeCount}'),
        child: icon,
      );
      // نبضة الشارة عند وجود عدد
      iconLayer = Pulse(
        infinite: true,
        duration: const Duration(milliseconds: 1400),
        child: iconLayer,
      );
    }

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: _pressed ? 0.88 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutBack,
        child: SizedBox(
          width: 64,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: active ? 1.12 : 1.0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                child: Transform.translate(
                  offset: Offset(0, active ? -2 : 0),
                  child: iconLayer,
                ),
              ),
              const SizedBox(height: 3),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: TextStyle(
                  fontSize: active ? 10.5 : 10,
                  fontWeight: active ? FontWeight.bold : FontWeight.normal,
                  color: color,
                  fontFamily: 'Cairo',
                ),
                child: Text(widget.label),
              ),
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                width: active ? 18 : 0,
                height: 3,
                decoration: BoxDecoration(
                  color: AppBottomNavStyle.activeColor,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: AppBottomNavStyle.activeColor
                                .withValues(alpha: 0.45),
                            blurRadius: 6,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnimatedCartNavItem extends StatefulWidget {
  const _AnimatedCartNavItem({
    required this.isActive,
    required this.count,
    required this.onTap,
  });

  final bool isActive;
  final int count;
  final VoidCallback onTap;

  @override
  State<_AnimatedCartNavItem> createState() => _AnimatedCartNavItemState();
}

class _AnimatedCartNavItemState extends State<_AnimatedCartNavItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    Widget badge = const SizedBox.shrink();
    if (widget.count > 0) {
      badge = Positioned(
        right: -4,
        top: -4,
        child: Pulse(
          infinite: true,
          duration: const Duration(milliseconds: 1200),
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
              widget.count > 99 ? '99+' : '${widget.count}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w900,
                height: 1,
              ),
            ),
          ),
        ),
      );
    }

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: _pressed ? 0.9 : (widget.isActive ? 1.06 : 1.0),
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutBack,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                gradient: AppBottomNavStyle.primaryGradient,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.22),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.accent.withValues(
                      alpha: widget.isActive ? 0.42 : 0.28,
                    ),
                    blurRadius: widget.isActive ? 18 : 14,
                    spreadRadius: 1,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Center(
                    child: Icon(
                      CupertinoIcons.shopping_cart,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  badge,
                ],
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: widget.isActive ? 18 : 0,
              height: 3,
              decoration: BoxDecoration(
                color: AppBottomNavStyle.activeColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
