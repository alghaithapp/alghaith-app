import 'dart:async';

import 'package:flutter/material.dart';

import '../modules/auth/providers/auth_provider_context.dart';
import '../modules/auth/services/auth_service.dart';
import '../providers/app_shell_context.dart';
import '../providers/app_shell_provider.dart';
import '../modules/merchant/providers/merchant_provider_context.dart';
import '../modules/marketplace/screens/customer_store_shell.dart';
import '../modules/notifications/widgets/in_app_notification_banner.dart';
import '../utils/merchant_service_labels.dart';

/// يراقب طلبات المتجر/المطعم حتى عندما يكون المستخدم في واجهة الزبون،
/// ويعرض بانراً يفتح «إدارة متجري/مطعمي» (تبويب الطلبات) دون تبديل دور التاجر.
class MerchantOrderCrossRoleAlert extends StatefulWidget {
  const MerchantOrderCrossRoleAlert({
    super.key,
    required this.child,
    this.interval = const Duration(seconds: 15),
  });

  final Widget child;
  final Duration interval;

  @override
  State<MerchantOrderCrossRoleAlert> createState() =>
      _MerchantOrderCrossRoleAlertState();
}

class _MerchantOrderCrossRoleAlertState
    extends State<MerchantOrderCrossRoleAlert> {
  Timer? _timer;
  Set<String> _knownPendingIds = {};
  bool _baselineReady = false;
  bool _showingBanner = false;
  bool _opening = false;
  AppShellProvider? _shell;

  bool _isEligible(AuthService auth) {
    return auth.hasPhoneSession && auth.userRole != 'merchant';
  }

  @override
  void initState() {
    super.initState();
    // الطلبات تُدار من لوحة الإدارة — لا بانر «طلب جديد على متجرك» إطلاقاً.
    if (merchantOrdersManagedByAdmin) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _poll());
    _timer = Timer.periodic(widget.interval, (_) => _poll());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shell = context.shellProvider;
    if (!identical(_shell, shell)) {
      _shell?.removeListener(_onShellChanged);
      _shell = shell;
      _shell?.addListener(_onShellChanged);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _shell?.removeListener(_onShellChanged);
    super.dispose();
  }

  void _onShellChanged() {
    if (!mounted || _opening) return;
    final mode = context.shellProvider.navigation.pendingCustomerStoreManageMode;
    if (mode == null || mode.isEmpty) return;
    unawaited(_poll());
  }

  Future<void> _poll() async {
    if (!mounted || _opening) return;
    final auth = context.authProvider;
    final merchant = context.merchantProvider;
    final shell = context.shellProvider;
    if (!_isEligible(auth)) {
      _baselineReady = false;
      _knownPendingIds = {};
      return;
    }

    final pendingManage = shell.takePendingCustomerStoreManage();
    if (pendingManage != null && pendingManage.isNotEmpty) {
      await _openCustomerStoreManage(
        openRestaurant: pendingManage == 'restaurant',
      );
      return;
    }

    final phone = auth.authPhone?.trim() ?? '';
    if (phone.isEmpty) return;
    merchant.updateAuthPhone(phone);

    await merchant.refreshMerchantIncomingOrders();
    if (!mounted) return;

    final pending = merchant.merchantIncomingOrders
        .where((order) => order.statusKey == 'pending')
        .toList();
    final pendingIds = pending.map((order) => order.id).toSet();

    if (!_baselineReady) {
      _knownPendingIds = pendingIds;
      _baselineReady = true;
      return;
    }

    final newIds = pendingIds.difference(_knownPendingIds);
    _knownPendingIds = pendingIds;

    if (newIds.isEmpty) return;
    if (!shell.inAppAlertsEnabled) return;

    var openRestaurant = false;
    for (final order in pending) {
      if (newIds.contains(order.id) && order.isRestaurantOrder) {
        openRestaurant = true;
        break;
      }
    }

    await _showBanner(newIds.length, openRestaurant: openRestaurant);
  }

  Future<void> _showBanner(
    int newCount, {
    required bool openRestaurant,
  }) async {
    if (_showingBanner || !mounted) return;
    _showingBanner = true;

    final body = newCount > 1
        ? 'وصلك $newCount طلبات جديدة على متجرك — اضغط للإدارة'
        : 'وصلك طلب جديد على متجرك — اضغط للإدارة';

    final tapped = await showInAppNotificationBanner(
      context: context,
      title: 'طلب جديد على متجرك',
      body: body,
      accentColor: const Color(0xFFFF6B00),
      icon: Icons.storefront_rounded,
      autoHide: const Duration(seconds: 6),
    );

    _showingBanner = false;
    if (!mounted || !tapped) return;
    await _openCustomerStoreManage(openRestaurant: openRestaurant);
  }

  Future<void> _openCustomerStoreManage({required bool openRestaurant}) async {
    if (_opening || !mounted) return;
    final auth = context.authProvider;
    if (!_isEligible(auth)) return;
    _opening = true;
    try {
      await CustomerStoreShell.open(
        context,
        mode: openRestaurant ? 'restaurant' : 'product',
        initialTabIndex: 1,
      );
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
