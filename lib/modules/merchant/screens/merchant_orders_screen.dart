import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/app_models.dart';
import '../../../providers/app_provider.dart';
import '../../../utils/merchant_service_labels.dart';
import '../../marketplace/providers/customer_checkout_context.dart';
import '../../marketplace/services/customer_checkout_service.dart';
import '../providers/merchant_provider_context.dart';
import '../services/merchant_service.dart';
import 'merchant_dashboard_screen.dart';
import 'order_details_screen.dart';
import 'widgets/shared_dashboard_widgets.dart';

enum _OrdersSort { newest, oldest }

const _line = Color(0xFFE4EAEC);
const _muted = Color(0xFF6B7C80);
const _soft = Color(0xFFF7F9FA);
const _warn = Color(0xFFC47A12);
const _ok = Color(0xFF1B8A5A);
const _danger = Color(0xFFC23B3B);

class MerchantOrdersScreen extends StatefulWidget {
  final VoidCallback? onNavigateHome;

  /// When false (e.g. CustomerStoreShell / MerchantShell), skip back chrome.
  /// Null = auto from [Navigator.canPop].
  final bool? showBack;

  const MerchantOrdersScreen({
    super.key,
    this.onNavigateHome,
    this.showBack,
  });

  @override
  State<MerchantOrdersScreen> createState() => _MerchantOrdersScreenState();
}

class _MerchantOrdersScreenState extends State<MerchantOrdersScreen> {
  int _selectedTab = 0;
  _OrdersSort _sort = _OrdersSort.newest;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();

  String get _searchQuery => _searchController.text;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.merchantProvider.refreshMerchantIncomingOrders();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  List<ActiveOrder> _ordersForTab(
    CustomerCheckoutService checkout,
    MerchantService merchant,
  ) {
    final all = merchant.merchantIncomingOrders;
    List<ActiveOrder> list;
    switch (_selectedTab) {
      case 0:
        list = all.where((o) => o.statusKey == 'pending').toList();
        break;
      case 1:
        list = all
            .where((o) =>
                o.statusKey == 'accepted' ||
                o.statusKey == 'delivering' ||
                o.statusKey == 'cancel_requested' ||
                o.statusKey == 'adjustment_pending' ||
                o.statusKey == 'return_pending')
            .toList();
        break;
      case 2:
        list = all.where((o) => o.statusKey == 'completed').toList();
        break;
      default:
        list = all.where((o) => o.statusKey == 'cancelled').toList();
    }
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      list = list.where((o) {
        final num = checkout.displayOrderNumber(o).toLowerCase();
        final name = o.customerNameAr.toLowerCase();
        final items = o.itemsNameAr.toLowerCase();
        return num.contains(q) || name.contains(q) || items.contains(q);
      }).toList();
    }
    list.sort((a, b) {
      final ta = checkout.parseOrderCreatedAt(a);
      final tb = checkout.parseOrderCreatedAt(b);
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1;
      if (tb == null) return -1;
      return _sort == _OrdersSort.newest ? tb.compareTo(ta) : ta.compareTo(tb);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final checkout = context.watchCheckoutProvider();
    final merchant = context.watchMerchantProvider();
    if (!merchantServiceUsesOrderFlow(merchant.merchantActiveServiceId)) {
      return const MerchantPurchaseFlowUnavailable(
        title: 'الطلبات غير متاحة',
        message:
            'الطلبات مخصّصة للمطاعم والتسوق وبازار ومطاعم الغيث فقط.\nخدمة العقارات تعتمد على النشر والتواصل داخل التطبيق.',
      );
    }

    final orders = _ordersForTab(checkout, merchant);
    final pendingCount = merchant.merchantPendingOrdersCount;
    final inProgressCount = merchant.merchantIncomingOrders
        .where((o) =>
            o.statusKey == 'accepted' ||
            o.statusKey == 'delivering' ||
            o.statusKey == 'cancel_requested' ||
            o.statusKey == 'adjustment_pending' ||
            o.statusKey == 'return_pending')
        .length;
    final completedCount = merchant.merchantIncomingOrders
        .where((o) => o.statusKey == 'completed')
        .length;
    final cancelledCount = merchant.merchantIncomingOrders
        .where((o) => o.statusKey == 'cancelled')
        .length;
    final showBack = widget.showBack ?? Navigator.canPop(context);
    final queryActive = _searchQuery.trim().isNotEmpty;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        body: SafeArea(
          child: RefreshIndicator(
            color: AppColors.accent,
            onRefresh: () =>
                context.merchantProvider.refreshMerchantIncomingOrders(),
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _OrdersHeader(
                          showBack: showBack,
                          onBack:
                              showBack ? () => Navigator.pop(context) : null,
                          sortOldest: _sort == _OrdersSort.oldest,
                          onSearchFocus: () {
                            _searchFocusNode.requestFocus();
                          },
                          onSort: () => _openFilterSheet(context),
                        ),
                        const SizedBox(height: 12),
                        _SoftSearchField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          onChanged: (_) => setState(() {}),
                          onClear: () {
                            _searchController.clear();
                            _searchFocusNode.unfocus();
                            setState(() {});
                          },
                        ),
                        const SizedBox(height: 12),
                        _StatusFilterRail(
                          selectedIndex: _selectedTab,
                          counts: [
                            pendingCount,
                            inProgressCount,
                            completedCount,
                            cancelledCount,
                          ],
                          onSelected: (i) => setState(() => _selectedTab = i),
                        ),
                      ],
                    ),
                  ),
                ),
                if (orders.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 18, 14, 28),
                      child: _EmptyOrders(
                        tabIndex: _selectedTab,
                        searchActive: queryActive,
                        onClearSearch: queryActive
                            ? () {
                                _searchController.clear();
                                _searchFocusNode.unfocus();
                                setState(() {});
                              }
                            : null,
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
                    sliver: SliverList.separated(
                      itemCount: orders.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final order = orders[index];
                        return _OrderCard(
                          order: order,
                          orderNumber: checkout.displayOrderNumber(order),
                          elapsed: checkout.orderElapsedLabelAr(order),
                          onOpen: () => _openDetails(context, merchant, order),
                          onAccept: () => app.updateOrderStatus(
                            order.id,
                            'accepted',
                            'تمت الموافقة',
                            'Approved',
                          ),
                          onReject: () => _rejectOrder(context, app, order),
                          onComplete: () {
                            if (order.statusKey != 'accepted') return;
                            if (order.requiresDelivery) {
                              app.updateOrderStatus(
                                order.id,
                                'delivering',
                                'جاهز للتوصيل',
                                'Ready for Delivery',
                              );
                            } else {
                              app.updateOrderStatus(
                                order.id,
                                'completed',
                                'مكتمل',
                                'Completed',
                              );
                            }
                          },
                          onApproveCancel: () {
                            app.resolveCustomerCancellationRequestByMerchant(
                              order.id,
                              approve: true,
                            );
                          },
                          onRejectCancel: () {
                            app.resolveCustomerCancellationRequestByMerchant(
                              order.id,
                              approve: false,
                            );
                          },
                          onConfirmReturn: () async {
                            final ok = await merchant.confirmDeliveryReturn(
                              order.id,
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? 'تم تأكيد استلام المنتج المُرجع.'
                                      : 'تعذر تأكيد الإرجاع. حاول مجدداً.',
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openDetails(
    BuildContext context,
    MerchantService merchant,
    ActiveOrder order,
  ) async {
    await merchant.markIncomingOrderAsRead(order.id);
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => OrderDetailsScreen(order: order)),
    );
  }

  Future<void> _rejectOrder(
    BuildContext context,
    AppProvider app,
    ActiveOrder order,
  ) async {
    final reason = await _showRejectReasonDialog(context);
    if (reason == null || reason.trim().isEmpty) return;
    try {
      app.updateOrderStatus(
        order.id,
        'cancelled',
        'ملغي من التاجر',
        'Cancelled by merchant',
        noteAr: 'سبب الرفض: ${reason.trim()}',
        noteEn: 'Rejected reason: ${reason.trim()}',
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذر رفض الطلب حالياً. حاول مرة أخرى.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
    }
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    final picked = await showModalBottomSheet<_OrdersSort>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ترتيب الطلبات',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              title: const Text(
                'الأحدث أولاً',
                style: TextStyle(fontFamily: 'Cairo'),
              ),
              trailing: _sort == _OrdersSort.newest
                  ? const Icon(Icons.check, color: AppColors.accent)
                  : null,
              onTap: () => Navigator.pop(ctx, _OrdersSort.newest),
            ),
            ListTile(
              title: const Text(
                'الأقدم أولاً',
                style: TextStyle(fontFamily: 'Cairo'),
              ),
              trailing: _sort == _OrdersSort.oldest
                  ? const Icon(Icons.check, color: AppColors.accent)
                  : null,
              onTap: () => Navigator.pop(ctx, _OrdersSort.oldest),
            ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _sort = picked);
  }

  Future<String?> _showRejectReasonDialog(BuildContext context) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'سبب رفض الطلب',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'اكتب سبب الرفض للزبون',
            hintStyle: const TextStyle(fontFamily: 'Cairo'),
            filled: true,
            fillColor: _soft,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            style: AppButtonStyles.accentFilled(),
            child: const Text(
              'تأكيد الرفض',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
    controller.dispose();
    return reason;
  }
}

// ─────────────────────────────────────────────────────────────
// Header / search / status rail
// ─────────────────────────────────────────────────────────────

class _OrdersHeader extends StatelessWidget {
  final bool showBack;
  final VoidCallback? onBack;
  final bool sortOldest;
  final VoidCallback onSearchFocus;
  final VoidCallback onSort;

  const _OrdersHeader({
    required this.showBack,
    required this.onBack,
    required this.sortOldest,
    required this.onSearchFocus,
    required this.onSort,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (showBack) ...[
          _HeaderIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            onTap: onBack!,
          ),
          const SizedBox(width: 8),
        ],
        const Expanded(
          child: Text(
            'الطلبات',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: AppColors.primary,
            ),
          ),
        ),
        _HeaderIconButton(
          icon: Icons.search_rounded,
          onTap: onSearchFocus,
        ),
        const SizedBox(width: 8),
        _HeaderIconButton(
          icon: Icons.sort_rounded,
          onTap: onSort,
          active: sortOldest,
        ),
      ],
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  const _HeaderIconButton({
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: active
                ? AppColors.primary.withValues(alpha: 0.1)
                : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active
                  ? AppColors.primary.withValues(alpha: 0.28)
                  : _line,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(icon, color: AppColors.primary, size: 18),
        ),
      ),
    );
  }
}

class _SoftSearchField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _SoftSearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      textDirection: TextDirection.rtl,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        hintText: 'ابحث برقم الطلب أو اسم الزبون…',
        hintStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Color(0xFF9AABAF),
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: Color(0xFF8A9CA0),
          size: 20,
        ),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                onPressed: onClear,
                icon: const Icon(
                  Icons.close_rounded,
                  color: Color(0xFF8E8E93),
                  size: 20,
                ),
                tooltip: 'مسح البحث',
              ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.12),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.1),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: AppColors.primary.withValues(alpha: 0.28),
            width: 1.5,
          ),
        ),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.82),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
      ),
    );
  }
}

class _StatusFilterRail extends StatelessWidget {
  final int selectedIndex;
  final List<int> counts;
  final ValueChanged<int> onSelected;

  const _StatusFilterRail({
    required this.selectedIndex,
    required this.counts,
    required this.onSelected,
  });

  static const _tiles = <({String label, Color activeColor})>[
    (label: 'واردة', activeColor: _warn),
    (label: 'جارية', activeColor: AppColors.primaryDark),
    (label: 'مكتملة', activeColor: _ok),
    (label: 'ملغاة', activeColor: _danger),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withValues(alpha: 0.1),
            AppColors.accent.withValues(alpha: 0.12),
          ],
        ),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Material(
                color: selectedIndex == i ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                elevation: selectedIndex == i ? 2 : 0,
                shadowColor: AppColors.primary.withValues(alpha: 0.16),
                child: InkWell(
                  onTap: () => onSelected(i),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Column(
                      children: [
                        Text(
                          '${i < counts.length ? counts[i] : 0}',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            height: 1.15,
                            color: selectedIndex == i
                                ? _tiles[i].activeColor
                                : AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _tiles[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
// Order card
// ─────────────────────────────────────────────────────────────

class _OrderCard extends StatelessWidget {
  final ActiveOrder order;
  final String orderNumber;
  final String elapsed;
  final VoidCallback onOpen;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onComplete;
  final VoidCallback onApproveCancel;
  final VoidCallback onRejectCancel;
  final VoidCallback onConfirmReturn;

  const _OrderCard({
    required this.order,
    required this.orderNumber,
    required this.elapsed,
    required this.onOpen,
    required this.onAccept,
    required this.onReject,
    required this.onComplete,
    required this.onApproveCancel,
    required this.onRejectCancel,
    required this.onConfirmReturn,
  });

  Color get _avatarTone {
    switch (order.statusKey) {
      case 'pending':
        return AppColors.accent;
      case 'completed':
        return _ok;
      case 'cancelled':
      case 'rejected':
      case 'cancel_requested':
        return _danger;
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemsCount =
        order.itemsCount > 0 ? order.itemsCount : order.lineItems.length;
    final customer = order.customerNameAr.trim().isNotEmpty
        ? order.customerNameAr.trim()
        : 'عميل';
    final itemsPreview = order.itemsNameAr.trim();
    final address = _writtenAddress(order);
    final avatarColor = _avatarTone;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 13, 13, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _line),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      orderNumber.startsWith('#')
                          ? orderNumber
                          : '#$orderNumber',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: _muted,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  _StatusChip(
                    statusKey: order.statusKey,
                    label: order.merchantFacingStatusAr,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.lerp(avatarColor, Colors.white, 0.15)!,
                          Color.lerp(avatarColor, Colors.black, 0.12)!,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: avatarColor.withValues(alpha: 0.22),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Text(
                      customer.isNotEmpty ? customer[0] : '؟',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      customer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    MerchantDashboardScreen.moneyLabel(order.price),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              if (itemsCount > 0 || elapsed.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    if (itemsCount > 0)
                      _MetaChip(
                        icon: Icons.shopping_bag_outlined,
                        label: itemsCount == 1
                            ? '1 صنف'
                            : '$itemsCount أصناف',
                      ),
                    if (elapsed.isNotEmpty)
                      _MetaChip(
                        icon: Icons.schedule_rounded,
                        label: elapsed,
                      ),
                  ],
                ),
              ],
              if (itemsPreview.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: _soft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.05),
                    ),
                  ),
                  child: Text.rich(
                    TextSpan(
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                        height: 1.45,
                      ),
                      children: [
                        const TextSpan(
                          text: 'الأصناف: ',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        TextSpan(text: itemsPreview),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              if (address.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 15,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        address,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _muted,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (order.statusKey == 'pending') ...[
                const SizedBox(height: 10),
                _PendingCountdown(order: order),
              ],
              if (order.statusKey == 'pending' ||
                  order.statusKey == 'accepted' ||
                  order.statusKey == 'cancel_requested' ||
                  order.statusKey == 'return_pending') ...[
                const SizedBox(height: 12),
                _CardActions(
                  order: order,
                  onAccept: onAccept,
                  onReject: onReject,
                  onComplete: onComplete,
                  onApproveCancel: onApproveCancel,
                  onRejectCancel: onRejectCancel,
                  onConfirmReturn: onConfirmReturn,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: _muted.withValues(alpha: 0.85)),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _muted,
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String statusKey;
  final String label;

  const _StatusChip({required this.statusKey, required this.label});

  String get _shortLabel {
    switch (statusKey) {
      case 'pending':
        return 'وارد';
      case 'accepted':
      case 'preparing':
        return 'قيد التحضير';
      case 'delivering':
        return 'جاري التوصيل';
      case 'return_pending':
        return 'إرجاع للمتجر';
      case 'completed':
        return 'مكتمل';
      case 'cancelled':
      case 'rejected':
        return 'ملغى';
      case 'cancel_requested':
        return 'طلب إلغاء';
      default:
        return label.trim().isNotEmpty ? label : statusKey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = switch (statusKey) {
      'pending' => _warn,
      'accepted' || 'delivering' || 'adjustment_pending' || 'preparing' =>
        AppColors.primaryDark,
      'completed' => _ok,
      'cancelled' || 'rejected' => _danger,
      'cancel_requested' || 'return_pending' => _danger,
      _ => AppColors.textSecondary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        _shortLabel,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _PendingCountdown extends StatefulWidget {
  final ActiveOrder order;

  const _PendingCountdown({required this.order});

  @override
  State<_PendingCountdown> createState() => _PendingCountdownState();
}

class _PendingCountdownState extends State<_PendingCountdown> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining =
        context.checkoutProvider.pendingApprovalRemainingSeconds(widget.order);
    if (remaining == null) return const SizedBox.shrink();
    final urgent = remaining <= 120;
    final minutes = (remaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (remaining % 60).toString().padLeft(2, '0');
    final color = urgent ? _danger : _warn;
    final progress = (remaining / 600).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: color.withValues(alpha: 0.22),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'متبقي $minutes:$seconds',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 11,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardActions extends StatelessWidget {
  final ActiveOrder order;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final VoidCallback onComplete;
  final VoidCallback onApproveCancel;
  final VoidCallback onRejectCancel;
  final VoidCallback onConfirmReturn;

  const _CardActions({
    required this.order,
    required this.onAccept,
    required this.onReject,
    required this.onComplete,
    required this.onApproveCancel,
    required this.onRejectCancel,
    required this.onConfirmReturn,
  });

  @override
  Widget build(BuildContext context) {
    if (order.statusKey == 'pending') {
      return Row(
        children: [
          Expanded(
            flex: 85,
            child: OutlinedButton(
              onPressed: onReject,
              style: OutlinedButton.styleFrom(
                foregroundColor: _danger,
                side: BorderSide(color: _danger.withValues(alpha: 0.28)),
                backgroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'رفض',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 115,
            child: FilledButton(
              onPressed: onAccept,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                shadowColor: AppColors.primary.withValues(alpha: 0.28),
              ),
              child: const Text(
                'قبول الطلب',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (order.statusKey == 'accepted') {
      final delivery = order.requiresDelivery;
      return SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: onComplete,
          style: FilledButton.styleFrom(
            backgroundColor: delivery ? AppColors.accent : _ok,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 11),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            delivery ? 'جاهز للتوصيل' : 'إكمال الطلب',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    }
    if (order.statusKey == 'return_pending') {
      return SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: onConfirmReturn,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE65100),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 11),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            'تأكيد استلام الإرجاع',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
          ),
        ),
      );
    }
    if (order.statusKey == 'cancel_requested') {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: onRejectCancel,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: BorderSide(
                  color: AppColors.primary.withValues(alpha: 0.25),
                ),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'رفض الإلغاء',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: onApproveCancel,
              style: FilledButton.styleFrom(
                backgroundColor: _danger,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'موافقة الإلغاء',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }
}

class _EmptyOrders extends StatelessWidget {
  final int tabIndex;
  final bool searchActive;
  final VoidCallback? onClearSearch;

  const _EmptyOrders({
    required this.tabIndex,
    required this.searchActive,
    this.onClearSearch,
  });

  static const _copy = <({String title, String desc})>[
    (
      title: 'لا طلبات واردة حالياً',
      desc: 'عندما يصل طلب جديد سيظهر هنا مع إمكانية القبول أو الرفض فوراً.',
    ),
    (
      title: 'لا طلبات جارية',
      desc: 'الطلبات المقبولة وقيد التحضير أو التوصيل ستظهر في هذا التبويب.',
    ),
    (
      title: 'لا طلبات مكتملة',
      desc: 'بعد إكمال التوصيل ستُعرض الطلبات هنا للمراجعة السريعة.',
    ),
    (
      title: 'لا طلبات ملغاة',
      desc: 'الطلبات المرفوضة أو الملغاة ستُحفظ هنا للرجوع إليها.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final copy = searchActive
        ? (
            title: 'لا نتائج لهذا البحث',
            desc: 'جرّب رقم طلب أو اسم زبون آخر، أو امسح البحث.',
          )
        : _copy[tabIndex.clamp(0, _copy.length - 1)];

    return Center(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _line),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.primary.withValues(alpha: 0.12),
                    AppColors.accent.withValues(alpha: 0.14),
                  ],
                ),
              ),
              child: Icon(
                searchActive
                    ? Icons.search_off_rounded
                    : Icons.receipt_long_outlined,
                size: 34,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              copy.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              copy.desc,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _muted,
                height: 1.45,
              ),
            ),
            if (searchActive && onClearSearch != null) ...[
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: onClearSearch,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(
                    color: AppColors.primary.withValues(alpha: 0.25),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'مسح البحث',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// العنوان الكتابي للطلب — يتجاهل القيمة الافتراضية للطلب العابر
/// ("بغداد، العراق") التي لا تعني عنواناً حقيقياً.
String _writtenAddress(ActiveOrder order) {
  final raw = order.addressAr.trim();
  if (raw.isEmpty) return '';
  final fallbackNormalized = 'بغداد، العراق'.replaceAll('، ', '،');
  final rawNormalized = raw.replaceAll('، ', '،');
  if (rawNormalized == fallbackNormalized) return '';
  return raw;
}
