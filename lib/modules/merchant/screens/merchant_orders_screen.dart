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

class MerchantOrdersScreen extends StatefulWidget {
  final VoidCallback? onNavigateHome;

  const MerchantOrdersScreen({super.key, this.onNavigateHome});

  @override
  State<MerchantOrdersScreen> createState() => _MerchantOrdersScreenState();
}

class _MerchantOrdersScreenState extends State<MerchantOrdersScreen> {
  int _selectedTab = 0;
  String _searchQuery = '';
  _OrdersSort _sort = _OrdersSort.newest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.merchantProvider.refreshMerchantIncomingOrders();
    });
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
    final canPop = Navigator.canPop(context);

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
                  child: _OrdersHeader(
                    showBack: canPop,
                    onBack: canPop ? () => Navigator.pop(context) : null,
                    onSearch: () => _openSearchSheet(context),
                    onSort: () => _openFilterSheet(context),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: _StatusFilters(
                      selectedIndex: _selectedTab,
                      counts: [
                        pendingCount,
                        inProgressCount,
                        completedCount,
                        cancelledCount,
                      ],
                      onSelected: (i) => setState(() => _selectedTab = i),
                    ),
                  ),
                ),
                if (_searchQuery.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'نتائج: "$_searchQuery"',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() => _searchQuery = ''),
                            child: const Text(
                              'مسح',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                color: AppColors.accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (orders.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyOrders(),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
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

  Future<void> _openSearchSheet(BuildContext context) async {
    final controller = TextEditingController(text: _searchQuery);
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'بحث في الطلبات',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'رقم الطلب أو اسم الزبون',
                hintStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                filled: true,
                fillColor: const Color(0xFFF7FAFB),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(Icons.search_rounded),
              ),
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              style: AppButtonStyles.accentFilled(
                borderRadius: BorderRadius.circular(14),
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text(
                'بحث',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result != null) setState(() => _searchQuery = result);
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
              ),
            ),
            const SizedBox(height: 10),
            ListTile(
              title: const Text('الأحدث أولاً', style: TextStyle(fontFamily: 'Cairo')),
              trailing: _sort == _OrdersSort.newest
                  ? const Icon(Icons.check, color: AppColors.accent)
                  : null,
              onTap: () => Navigator.pop(ctx, _OrdersSort.newest),
            ),
            ListTile(
              title: const Text('الأقدم أولاً', style: TextStyle(fontFamily: 'Cairo')),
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
            fillColor: const Color(0xFFF7FAFB),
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

class _OrdersHeader extends StatelessWidget {
  final bool showBack;
  final VoidCallback? onBack;
  final VoidCallback onSearch;
  final VoidCallback onSort;

  const _OrdersHeader({
    required this.showBack,
    required this.onBack,
    required this.onSearch,
    required this.onSort,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          if (showBack) ...[
            _HeaderIconButton(
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: onBack!,
            ),
            const SizedBox(width: 8),
          ],
          _HeaderIconButton(
            icon: Icons.search_rounded,
            onTap: onSearch,
          ),
          const Expanded(
            child: Text(
              'الطلبات',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          _HeaderIconButton(
            icon: Icons.tune_rounded,
            onTap: onSort,
          ),
        ],
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _HeaderIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE8EEF0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(icon, color: AppColors.primary, size: 20),
        ),
      ),
    );
  }
}

class _StatusFilters extends StatelessWidget {
  final int selectedIndex;
  final List<int> counts;
  final ValueChanged<int> onSelected;

  const _StatusFilters({
    required this.selectedIndex,
    required this.counts,
    required this.onSelected,
  });

  static const _labels = ['جديدة', 'جارية', 'مكتملة', 'ملغاة'];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _labels.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final selected = selectedIndex == index;
          final count = index < counts.length ? counts[index] : 0;
          return GestureDetector(
            onTap: () => onSelected(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected ? AppColors.accent : const Color(0xFFE8EEF0),
                  width: selected ? 1.6 : 1,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: AppColors.accent.withValues(alpha: 0.12),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                count > 0 ? '${_labels[index]} ($count)' : _labels[index],
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: selected ? AppColors.accent : AppColors.textSecondary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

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

  @override
  Widget build(BuildContext context) {
    final itemsCount =
        order.itemsCount > 0 ? order.itemsCount : order.lineItems.length;
    final customer = order.customerNameAr.trim().isNotEmpty
        ? order.customerNameAr.trim()
        : 'عميل';
    final itemsPreview = order.itemsNameAr.trim();
    final meta = [
      if (itemsCount > 0)
        itemsCount == 1 ? '1 صنف' : '$itemsCount أصناف',
      if (elapsed.isNotEmpty) elapsed,
    ].join(' · ');

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE8EEF0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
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
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  _StatusChip(
                    statusKey: order.statusKey,
                    label: order.merchantFacingStatusAr,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor:
                        AppColors.primary.withValues(alpha: 0.12),
                    child: Text(
                      customer.isNotEmpty ? customer[0] : '؟',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w900,
                        color: AppColors.primary,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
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
                      fontSize: 16,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  meta,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              if (itemsPreview.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  itemsPreview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
              if (_writtenAddress(order).isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: Colors.grey.shade500,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _writtenAddress(order),
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade700,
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

class _StatusChip extends StatelessWidget {
  final String statusKey;
  final String label;

  const _StatusChip({required this.statusKey, required this.label});

  String get _shortLabel {
    switch (statusKey) {
      case 'pending':
        return 'طلب جديد';
      case 'accepted':
      case 'preparing':
        return 'قيد التحضير';
      case 'delivering':
        return 'للتوصيل';
      case 'return_pending':
        return 'إرجاع للمتجر';
      case 'completed':
        return 'مكتمل';
      case 'cancelled':
      case 'rejected':
        return 'ملغي';
      case 'cancel_requested':
        return 'طلب إلغاء';
      default:
        return label.trim().isNotEmpty ? label : statusKey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filled = statusKey == 'pending';
    final color = switch (statusKey) {
      'pending' => AppColors.accent,
      'accepted' || 'delivering' || 'adjustment_pending' || 'preparing' =>
        AppColors.primary,
      'completed' => AppColors.success,
      'cancelled' || 'rejected' => AppColors.error,
      'cancel_requested' || 'return_pending' => Colors.orange,
      _ => AppColors.textSecondary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        _shortLabel,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: filled ? Colors.white : color,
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
    final color = urgent ? AppColors.error : AppColors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            'متبقي للقبول $minutes:$seconds',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 12,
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
            child: OutlinedButton(
              onPressed: onReject,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.grey.shade800,
                side: BorderSide(color: Colors.grey.shade400),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'رفض',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton(
              onPressed: onAccept,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'قبول الطلب',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      );
    }
    if (order.statusKey == 'accepted') {
      return SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: onComplete,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 10),
          ),
          child: Text(
            order.requiresDelivery ? 'جاهز للتوصيل' : 'إكمال الطلب',
            style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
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
              child: const Text(
                'رفض الإلغاء',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: onApproveCancel,
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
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
  const _EmptyOrders();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 52,
            color: Colors.black.withValues(alpha: 0.2),
          ),
          const SizedBox(height: 12),
          const Text(
            'لا توجد طلبات هنا',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              color: AppColors.textSecondary,
            ),
          ),
        ],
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
