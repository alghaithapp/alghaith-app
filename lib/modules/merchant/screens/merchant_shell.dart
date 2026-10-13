import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../providers/app_provider.dart';
import '../../marketplace/providers/customer_checkout_context.dart';
import '../../../providers/app_shell_context.dart';
import '../../../providers/app_shell_provider.dart';
import '../../../services/app_realtime_service.dart';
import '../providers/merchant_provider_context.dart';
import '../services/merchant_service.dart';
import '../../../utils/merchant_service_labels.dart';
import '../../../utils/role_switch_notifications.dart';
import '../../notifications/widgets/in_app_notification_banner.dart';
import '../../../widgets/safe_bottom_bar.dart';
import 'merchant_dashboard_screen.dart';
import 'merchant_earnings_screen.dart';
import 'merchant_more_screen.dart';
import 'merchant_orders_screen.dart';
import 'merchant_products_screen.dart';
import 'order_details_screen.dart';

class MerchantShell extends StatefulWidget {
  const MerchantShell({super.key});

  @override
  State<MerchantShell> createState() => _MerchantShellState();
}

class _MerchantShellState extends State<MerchantShell> with WidgetsBindingObserver {
  int _currentIndex = 0;
  Timer? _refreshTimer;
  bool _isInBackground = false;
  // تتبع حالة كل طلب لاكتشاف التغييرات
  Map<String, String> _lastOrderStatuses = {};
  Map<String, String?> _lastDeliveryStatuses = {};
  bool _bannerShowing = false;
  // قائمة الإشعارات المنتظرة (تُعرض واحداً تلو الآخر)
  final List<_BannerData> _pendingBanners = [];
  String? _lastActiveServiceId;

  bool _contactOnlyFor(MerchantService merchant) =>
      !merchantServiceUsesOrderFlow(merchant.merchantActiveServiceId);

  /// التبويبات المرئية بترتيبها المنطقي — الطلبات (1) والأرباح (3)
  /// مخفيان كلياً: الطلبات وأموالها تُدار من لوحة الإدارة،
  /// والتاجر ينشر منتجاته فقط.
  List<int> _logicalTabs() => [
        0,
        if (!merchantOrdersManagedByAdmin) 1,
        2,
        if (!merchantOrdersManagedByAdmin) 3,
        4,
      ];

  int _logicalToVisible(int logical) {
    final idx = _logicalTabs().indexOf(logical);
    return idx < 0 ? 0 : idx;
  }

  bool _isPharmacyAccount(MerchantService merchant) {
    if (merchant.merchantActiveServiceId == 'pharmacy') return true;
    final sub = (merchant.merchantStore?['serviceSubCategory'] ??
            merchant.merchantStore?['service_sub_category'] ??
            '')
        .toString();
    return merchant.merchantActiveServiceId == 'beauty' &&
        merchantIsPharmacySubCategory(sub);
  }

  bool _isTabEnabled(MerchantService merchant, int index) {
    if (_isPharmacyAccount(merchant)) {
      return index == 0 || index == 4;
    }
    if (!_contactOnlyFor(merchant)) return true;
    return index != 1 && index != 3;
  }

  int _mapPendingTab(MerchantService merchant, int tab) {
    if (!_isTabEnabled(merchant, tab)) return 0;
    return tab;
  }

  Widget _screenForIndex(MerchantService merchant, int index) {
    if (!_isTabEnabled(merchant, index)) {
      return const MerchantDashboardScreen();
    }
    switch (index) {
      case 0:
        return const MerchantDashboardScreen();
      case 1:
        return MerchantOrdersScreen(
          showBack: false,
          onNavigateHome: () => setState(() => _currentIndex = 0),
        );
      case 2:
        return const MerchantProductsScreen();
      case 3:
        return const MerchantEarningsScreen();
      case 4:
        return const MerchantMoreScreen();
      default:
        return const MerchantDashboardScreen();
    }
  }

  static const _disabledNavColor = Color(0xFFBDBDBD);

  NavigationDestination _ordersDestination(
    MerchantService merchant, {
    required bool enabled,
  }) {
    final pending = merchant.merchantPendingOrdersCount;
    final icon = Icon(
      Icons.receipt_long_outlined,
      color: enabled ? null : _disabledNavColor,
    );
    final selectedIcon = Icon(
      Icons.receipt_long_rounded,
      color: enabled ? AppColors.accent : _disabledNavColor,
    );
    return NavigationDestination(
      icon: enabled && pending > 0
          ? Badge(label: Text('$pending'), child: icon)
          : icon,
      selectedIcon: enabled && pending > 0
          ? Badge(label: Text('$pending'), child: selectedIcon)
          : selectedIcon,
      label: 'الطلبات',
      enabled: enabled,
    );
  }

  NavigationDestination _earningsDestination({required bool enabled}) {
    return NavigationDestination(
      icon: Icon(
        Icons.payments_outlined,
        color: enabled ? null : _disabledNavColor,
      ),
      selectedIcon: Icon(
        Icons.payments_rounded,
        color: enabled ? AppColors.accent : _disabledNavColor,
      ),
      label: 'الأرباح',
      enabled: enabled,
    );
  }

  late final AppShellProvider _shellProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _shellProvider = context.shellProvider;
    _shellProvider.addListener(_onShellProviderChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final merchant = context.merchantProvider;
      // حفظ الحالات الأولية لجميع الطلبات
      _lastOrderStatuses = {
        for (final o in merchant.merchantIncomingOrders) o.id: o.statusKey,
      };
      _lastActiveServiceId = merchant.merchantActiveServiceId;
      if (!_contactOnlyFor(merchant) && !merchantOrdersManagedByAdmin) {
        unawaited(merchant.refreshMerchantIncomingOrders());
      }
      merchant.refreshMerchantProductsFromCloud().catchError((error) {
        debugPrint('MERCHANT_PRODUCTS_REFRESH: $error');
      });
      // طلبات فورية عبر الـ Socket: لا انتظار لدورة الاستطلاع (10 ثوانٍ).
      // معطّل في نمط الإدارة اليدوية — لا طلبات تصل للتاجر أصلاً.
      final merchantPhone = merchant.merchantPhone.trim();
      if (merchantPhone.isNotEmpty && !merchantOrdersManagedByAdmin) {
        AppRealtimeService.instance.connectMerchant(
          phone: merchantPhone,
          onOrderNew: (_) {
            if (mounted) unawaited(_performOrderRefresh());
          },
          onOrderStatus: (_) {
            if (mounted) unawaited(_performOrderRefresh());
          },
        );
      }
      _startOrderPolling(immediate: true);
      RoleSwitchNotificationPresenter.showIfNeeded(context);
    });
  }

  static const _orderPollInterval = Duration(seconds: 10);

  void _startOrderPolling({bool immediate = false}) {
    // الطلبات تُدار من لوحة الإدارة — لا استطلاع ولا بانرات طلبات للتاجر.
    if (merchantOrdersManagedByAdmin) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(_orderPollInterval, (_) {
      if (_isInBackground) return;
      unawaited(_pollForNewOrders());
    });
    if (immediate) {
      unawaited(_pollForNewOrders());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // لا نوقف الاستطلاع عند inactive (إشعار النظام/شريط علوي)،
    // فقط عند الخروج الحقيقي للخلفية.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _isInBackground = true;
      _refreshTimer?.cancel();
      _refreshTimer = null;
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _isInBackground = false;
      _startOrderPolling(immediate: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _shellProvider.removeListener(_onShellProviderChanged);
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _onShellProviderChanged() {
    if (!mounted) return;
    final merchant = context.merchantProvider;
    final activeId = merchant.merchantActiveServiceId;
    if (_lastActiveServiceId != activeId) {
      _lastActiveServiceId = activeId;
      if (_contactOnlyFor(merchant)) {
        final tabs = _logicalTabs();
        final curLogical = tabs[_currentIndex.clamp(0, tabs.length - 1)];
        if (curLogical == 1 || curLogical == 3) {
          setState(() => _currentIndex = 0);
        }
      }
    }
    final tab = _shellProvider.takePendingMerchantTab();
    if (tab != null) {
      final mapped = _mapPendingTab(merchant, tab);
      final nextIndex = _logicalToVisible(mapped);
      if (nextIndex != _currentIndex) {
        setState(() => _currentIndex = nextIndex);
      }
    }
    // فتح تفاصيل الطلب إذا كان هناك orderId معلّق من الإشعار
    final orderId = _shellProvider.takePendingOrderId('merchant');
    if (orderId != null &&
        orderId.isNotEmpty &&
        !merchantOrdersManagedByAdmin &&
        !_contactOnlyFor(merchant)) {
      unawaited(_openOrderFromNotification(orderId));
    }
  }

  Future<void> _openOrderFromNotification(String orderId) async {
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    final merchant = context.merchantProvider;
    ActiveOrder? order = merchant.merchantIncomingOrders
        .where((o) => o.id == orderId)
        .firstOrNull;

    if (order == null) {
      await merchant.refreshMerchantIncomingOrders();
      if (!mounted) return;
      order = context.merchantProvider.merchantIncomingOrders
          .where((o) => o.id == orderId)
          .firstOrNull;
    }

    if (order == null || !mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrderDetailsScreen(order: order!),
      ),
    );
  }

  Future<void> _pollForNewOrders() async {
    if (!mounted) return;
    // عند اتصال السوكيت لا حاجة للاستطلاع — أحداث order:new/order:status
    // تحدّث القائمة والبانرات لحظياً (نكتفي بتحديث مؤقت الجرس).
    if (AppRealtimeService.instance.isConnected) {
      context.read<AppProvider>().tickMerchantNotificationTimers();
      return;
    }
    await _performOrderRefresh();
  }

  Future<void> _performOrderRefresh() async {
    if (!mounted) return;
    final merchant = context.merchantProvider;
    if (_contactOnlyFor(merchant)) return;
    final previousById = {
      for (final o in merchant.merchantIncomingOrders) o.id: o,
    };
    await merchant.refreshMerchantIncomingOrders();
    if (!mounted) return;
    context.read<AppProvider>().tickMerchantNotificationTimers();

    final orders = merchant.merchantIncomingOrders;

    // Self-heal عبر الاستطلاع: يحاكي بانرات المراحل التي قد تفوت
    // (قبول التعديل، الإلغاء، تغيّر حالة التوصيل...) عبر notification_hub.
    try {
      context.shellProvider.notificationHub
          .onMerchantOrdersRefreshed(previousById, orders);
    } catch (_) {
      // لا يوقف الاستطلاع عند أي خلل في مركز الإشعارات.
    }

    for (final order in orders) {
      final prevStatus = _lastOrderStatuses[order.id];

      // طلب جديد لم يكن موجوداً من قبل
      if (prevStatus == null && order.statusKey == 'pending') {
        _enqueueBanner(_BannerData(
          type: _BannerType.newOrder,
          title: 'طلب جديد وصلك!',
          body: order.itemsNameAr.isNotEmpty
              ? order.itemsNameAr
              : 'اضغط لمراجعة الطلب',
          orderNumber: order.orderNumber,
          orderId: order.id,
        ));
      }

      // طلب إلغاء من الزبون
      if (prevStatus != null &&
          prevStatus != 'cancel_requested' &&
          order.statusKey == 'cancel_requested') {
        _enqueueBanner(_BannerData(
          type: _BannerType.cancelRequest,
          title: 'طلب إلغاء ${order.orderNumber}',
          body: 'الزبون يطلب إلغاء طلبه — اتخذ قراراً',
          orderNumber: order.orderNumber,
          orderId: order.id,
        ));
      }

      // إلغاء الزبون (غير انتهاء المهلة): pending → cancelled
      if (prevStatus != null &&
          prevStatus == 'pending' &&
          order.statusKey == 'cancelled' &&
          !(order.noteAr.contains('مهلة') || order.noteEn.contains('timeout'))) {
        _enqueueBanner(_BannerData(
          type: _BannerType.customerCancelled,
          title: 'ألغى الزبون الطلب ${order.orderNumber}',
          body: order.noteAr.trim().isNotEmpty
              ? order.noteAr
              : 'ألغى الزبون الطلب قبل القبول',
          orderNumber: order.orderNumber,
          orderId: order.id,
        ));
      }

      // طلب أُلغي تلقائياً بسبب انتهاء المهلة
      if (prevStatus != null &&
          prevStatus == 'pending' &&
          order.statusKey == 'cancelled' &&
          (order.noteAr.contains('مهلة') || order.noteEn.contains('timeout'))) {
        _enqueueBanner(_BannerData(
          type: _BannerType.timeout,
          title: 'انتهت مهلة الطلب ${order.orderNumber}',
          body: 'لم يُقبل الطلب خلال 20 دقيقة وأُلغي تلقائياً',
          orderNumber: order.orderNumber,
          orderId: order.id,
        ));
      }

      // تعديل مقبول: adjustment_pending → accepted
      if (prevStatus != null &&
          prevStatus == 'adjustment_pending' &&
          order.statusKey == 'accepted') {
        _enqueueBanner(_BannerData(
          type: _BannerType.adjustmentAccepted,
          title: 'وافق الزبون على التعديل ${order.orderNumber}',
          body: 'يمكنك البدء بتجهيز الطلب',
          orderNumber: order.orderNumber,
          orderId: order.id,
        ));
      }

      // تعديل مرفوض: adjustment_pending → cancelled مع "رفض الزبون الطلب المعدّل"
      if (prevStatus != null &&
          prevStatus == 'adjustment_pending' &&
          order.statusKey == 'cancelled' &&
          (order.noteAr.contains('رفض الزبون الطلب المعدّل') ||
              order.noteEn.contains('Customer rejected adjusted order'))) {
        _enqueueBanner(_BannerData(
          type: _BannerType.adjustmentRejected,
          title: 'رفض الزبون التعديل ${order.orderNumber}',
          body: 'ألغى الزبون الطلب بعد التعديل',
          orderNumber: order.orderNumber,
          orderId: order.id,
        ));
      }

      // أي تغيّر في حالة التوصيل (courier_accepted / picked_up / delivered...)
      final prevDelivery = _lastDeliveryStatuses[order.id];
      if (prevDelivery != null &&
          prevDelivery != order.deliveryStatusKey) {
        _enqueueBanner(_BannerData(
          type: _BannerType.deliveryUpdate,
          title: 'تحديث توصيل ${order.orderNumber}',
          body: (order.deliveryStatusAr?.trim().isNotEmpty == true)
              ? order.deliveryStatusAr!
              : (order.deliveryStatusKey?.isNotEmpty == true
                  ? order.deliveryStatusKey!
                  : 'حدث تحديث على التوصيل'),
          orderNumber: order.orderNumber,
          orderId: order.id,
        ));
      }

      // اكتمال الطلب
      if (prevStatus != null &&
          prevStatus != 'completed' &&
          order.statusKey == 'completed') {
        _enqueueBanner(_BannerData(
          type: _BannerType.completed,
          title: 'طلب مكتمل ${order.orderNumber}',
          body: 'تم إنجاز الطلب بنجاح',
          orderNumber: order.orderNumber,
          orderId: order.id,
        ));
      }
    }

    _lastOrderStatuses = {for (final o in orders) o.id: o.statusKey};
    _lastDeliveryStatuses = {for (final o in orders) o.id: o.deliveryStatusKey};

    if (context.shellProvider.inAppAlertsEnabled) {
      _showNextBanner();
    } else {
      _pendingBanners.clear();
    }
  }

  void _enqueueBanner(_BannerData data) {
    _pendingBanners.add(data);
  }

  Future<void> _showNextBanner() async {
    if (_bannerShowing || !mounted) return;
    if (!context.shellProvider.inAppAlertsEnabled) {
      _pendingBanners.clear();
      return;
    }
    if (_pendingBanners.isEmpty) return;

    _bannerShowing = true;
    while (mounted && _pendingBanners.isNotEmpty) {
      if (!context.shellProvider.inAppAlertsEnabled) {
        _pendingBanners.clear();
        break;
      }
      final data = _pendingBanners.removeAt(0);
      final tapped = await showInAppNotificationBanner(
        context: context,
        title: data.title,
        body: data.body,
        accentColor: _bannerAccent(data.type),
        icon: _bannerIcon(data.type),
        autoHide: const Duration(seconds: 4),
      );
      if (!mounted) break;
      if (tapped) {
        context.shellProvider.markNotificationsReadForOrder(
            data.orderNumber, 'merchant');
        setState(() => _currentIndex = _logicalToVisible(1));
        if (data.orderId.isNotEmpty) {
          unawaited(_openOrderFromNotification(data.orderId));
        }
      }
    }
    _bannerShowing = false;
  }

  Color _bannerAccent(_BannerType type) {
    switch (type) {
      case _BannerType.newOrder:
        return const Color(0xFFFF6B00);
      case _BannerType.cancelRequest:
        return const Color(0xFFD32F2F);
      case _BannerType.timeout:
        return const Color(0xFF455A64);
      case _BannerType.customerCancelled:
        return const Color(0xFFC62828);
      case _BannerType.adjustmentAccepted:
        return const Color(0xFF2E7D32);
      case _BannerType.adjustmentRejected:
        return const Color(0xFFF57C00);
      case _BannerType.deliveryUpdate:
        return const Color(0xFF4FA01A);
      case _BannerType.completed:
        return const Color(0xFF2E7D32);
    }
  }

  IconData _bannerIcon(_BannerType type) {
    switch (type) {
      case _BannerType.newOrder:
        return Icons.shopping_bag_rounded;
      case _BannerType.cancelRequest:
        return Icons.cancel_rounded;
      case _BannerType.timeout:
        return Icons.timer_off_rounded;
      case _BannerType.customerCancelled:
        return Icons.person_off_rounded;
      case _BannerType.adjustmentAccepted:
        return Icons.thumb_up_alt_rounded;
      case _BannerType.adjustmentRejected:
        return Icons.thumb_down_alt_rounded;
      case _BannerType.deliveryUpdate:
        return Icons.delivery_dining_rounded;
      case _BannerType.completed:
        return Icons.check_circle_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final merchant = context.watchMerchantProvider();
    final labels = merchant.merchantActiveLabels;
    // الطلبات/الأرباح فقط لأنشطة السلة؛ الكتالوج يبقى متاحاً لعقارات وغيرها
    // (خدمات تواصل فقط) — كان مربوطاً خطأً بـ purchaseTabsEnabled فيُعطَّل.
    final purchaseTabsEnabled = !_contactOnlyFor(merchant);
    final catalogTabEnabled = !_isPharmacyAccount(merchant);
    final logicalTabs = _logicalTabs();
    var safeIndex = _currentIndex.clamp(0, logicalTabs.length - 1);
    if (!_isTabEnabled(merchant, logicalTabs[safeIndex])) {
      safeIndex = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final tabs = _logicalTabs();
        final curLogical = tabs[_currentIndex.clamp(0, tabs.length - 1)];
        if (!_isTabEnabled(merchant, curLogical)) {
          setState(() => _currentIndex = 0);
        }
      });
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      key: ValueKey('merchant-shell-${merchant.merchantActiveServiceId}'),
      backgroundColor:
          isDark ? const Color(0xFF101010) : const Color(0xFFF2F2F7),
      body: SafeArea(
        bottom: false,
        child: _screenForIndex(merchant, logicalTabs[safeIndex]),
      ),
      bottomNavigationBar: SafeBottomBar(
        color: isDark ? const Color(0xFF171717) : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
        topPadding: 0,
        child: NavigationBar(
          selectedIndex: safeIndex,
          onDestinationSelected: (value) {
            final logical = logicalTabs[value];
            if (!_isTabEnabled(merchant, logical)) return;
            if (logical == 0) {
              context.checkoutProvider.resetHomeCategory();
            }
            // عند فتح تبويب الطلبات: جلب فوري حتى لا يبقى الطلب مخفياً.
            if (logical == 1 && !_contactOnlyFor(merchant)) {
              unawaited(merchant.refreshMerchantIncomingOrders());
            }
            setState(() => _currentIndex = value);
          },
          backgroundColor: Colors.transparent,
          indicatorColor: const Color(0xFFFFE4D4),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            for (final tab in logicalTabs)
              switch (tab) {
                0 => const NavigationDestination(
                    icon: Icon(Icons.dashboard_outlined),
                    selectedIcon:
                        Icon(Icons.dashboard_rounded, color: AppColors.accent),
                    label: 'الرئيسية',
                  ),
                1 => _ordersDestination(merchant, enabled: purchaseTabsEnabled),
                2 => NavigationDestination(
                    icon: Icon(
                      Icons.inventory_2_outlined,
                      color: catalogTabEnabled ? null : _disabledNavColor,
                    ),
                    selectedIcon: Icon(
                      Icons.inventory_2_rounded,
                      color: catalogTabEnabled
                          ? AppColors.accent
                          : _disabledNavColor,
                    ),
                    label: labels.productsTitleAr,
                    enabled: catalogTabEnabled,
                  ),
                3 => _earningsDestination(enabled: purchaseTabsEnabled),
                _ => const NavigationDestination(
                    icon: Icon(Icons.more_horiz_outlined),
                    selectedIcon:
                        Icon(Icons.more_horiz_rounded, color: AppColors.accent),
                    label: 'المزيد',
                  ),
              },
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// نموذج بيانات البانر
// ─────────────────────────────────────────────
enum _BannerType {
  newOrder,
  cancelRequest,
  timeout,
  customerCancelled,
  adjustmentAccepted,
  adjustmentRejected,
  deliveryUpdate,
  completed,
}

class _BannerData {
  final _BannerType type;
  final String title;
  final String body;
  final String orderNumber;
  final String orderId;

  const _BannerData({
    required this.type,
    required this.title,
    required this.body,
    required this.orderNumber,
    required this.orderId,
  });
}
