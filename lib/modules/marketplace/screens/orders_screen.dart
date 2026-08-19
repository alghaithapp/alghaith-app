import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../marketplace/providers/customer_checkout_context.dart';
import '../../../models/app_models.dart';
import '../../../utils/extensions.dart';
import '../../../widgets/order_tracking_sheet.dart';
import '../models/customer_activity_item.dart';
import '../../taxi/models/taxi_request.dart';
import '../../taxi/providers/taxi_provider.dart';
import '../../taxi/screens/customer/taxi_customer_shell.dart';
import '../../taxi/screens/customer/taxi_live_tracking_screen.dart';
import '../../taxi/screens/customer/taxi_waiting_screen.dart';

enum _OrdersFilter { all, inProgress, completed, cancelled }

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  _OrdersFilter _filter = _OrdersFilter.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      unawaited(_refreshAll());
    });
  }

  Future<void> _refreshAll() async {
    final checkout = context.checkoutProvider;
    final taxi = context.read<TaxiProvider>();
    await Future.wait([
      checkout.refreshOrders(),
      taxi.loadActiveRequest(),
      taxi.loadHistory(),
    ]);
  }

  List<CustomerActivityItem> _collectItems({
    required List<ActiveOrder> orders,
    required TaxiRequest? activeTaxi,
    required List<TaxiRequest> taxiHistory,
  }) {
    final active = buildCustomerActivityFeed(
      orders: orders,
      activeTaxi: activeTaxi,
      taxiHistory: taxiHistory,
      activeOnly: true,
    );
    final past = buildCustomerActivityFeed(
      orders: orders,
      activeTaxi: activeTaxi,
      taxiHistory: taxiHistory,
      activeOnly: false,
    );
    final all = <CustomerActivityItem>[...active, ...past];
    all.sort((a, b) => b.sortAt.compareTo(a.sortAt));
    return all.where(_matchesFilter).toList();
  }

  bool _matchesFilter(CustomerActivityItem item) {
    switch (_filter) {
      case _OrdersFilter.all:
        return true;
      case _OrdersFilter.inProgress:
        return item.isActive;
      case _OrdersFilter.completed:
        if (item is MarketplaceActivityItem) {
          return item.order.statusKey == 'completed';
        }
        if (item is TaxiActivityItem) return item.request.isCompleted;
        return false;
      case _OrdersFilter.cancelled:
        if (item is MarketplaceActivityItem) {
          final key = item.order.statusKey;
          return key == 'cancelled' || key == 'rejected';
        }
        if (item is TaxiActivityItem) return item.request.isCancelled;
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final checkout = context.watchCheckoutProvider();
    final taxi = context.watch<TaxiProvider>();
    final items = _collectItems(
      orders: checkout.orders,
      activeTaxi: taxi.currentRequest,
      taxiHistory: taxi.requests,
    );

    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          const ColoredBox(
            color: AppColors.primary,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 52,
                child: Center(
                  child: Text(
                    'طلباتي',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              children: [
                _filterChip('الكل', _OrdersFilter.all),
                _filterChip('قيد التنفيذ', _OrdersFilter.inProgress),
                _filterChip('مكتملة', _OrdersFilter.completed),
                _filterChip('ملغاة', _OrdersFilter.cancelled),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshAll,
              child: _buildFeed(
                items: items,
                emptyTitle: 'لا توجد طلبات',
                emptySubtitle: 'طلبات المتاجر ورحلات التكسي تظهر هنا',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, _OrdersFilter value) {
    final selected = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.primary,
            width: selected ? 1 : 1.2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: selected ? Colors.white : const Color(0xFF1A1A1A),
          ),
        ),
      ),
    );
  }

  List<Widget> _mapActivityCards(List<CustomerActivityItem> items) {
    return items.map((item) {
      if (item is MarketplaceActivityItem) {
        return _buildOrderCard(item.order);
      }
      if (item is TaxiActivityItem) {
        return _buildTaxiActivityCard(item.request);
      }
      return const SizedBox.shrink();
    }).toList();
  }

  Widget _buildFeed({
    required List<CustomerActivityItem> items,
    required String emptyTitle,
    required String emptySubtitle,
  }) {
    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.45,
            child: _buildEmptyState(emptyTitle, emptySubtitle),
          ),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: _mapActivityCards(items),
    );
  }

  Widget _buildEmptyState(String title, String subtitle) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            CupertinoIcons.doc_text,
            size: 80,
            color: CupertinoColors.systemGrey4,
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(
              color: CupertinoColors.systemGrey,
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: CupertinoColors.systemGrey2,
                fontFamily: 'Cairo',
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _statusPillColor(String statusKey) {
    switch (statusKey) {
      case 'completed':
        return const Color(0xFF2E7D32);
      case 'cancelled':
      case 'rejected':
        return const Color(0xFFC62828);
      case 'return_pending':
        return const Color(0xFFE65100);
      default:
        return AppColors.primary;
    }
  }

  Widget _statusPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          fontFamily: 'Cairo',
        ),
      ),
    );
  }

  Widget _ordersListShell({
    required VoidCallback onTap,
    required Widget child,
    List<Widget> below = const [],
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(14),
              child: Ink(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE8EEF0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      textDirection: TextDirection.ltr,
                      children: [
                        Container(
                          width: 4,
                          color: AppColors.accent,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                            child: child,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (below.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...below,
          ],
        ],
      ),
    );
  }

  Widget _buildTaxiActivityCard(TaxiRequest request) {
    final statusColor = request.isCancelled
        ? const Color(0xFFC62828)
        : request.isCompleted
            ? const Color(0xFF2E7D32)
            : AppColors.primary;
    final title = request.taxiTypeLabelAr.trim().isEmpty
        ? 'تكسي'
        : request.taxiTypeLabelAr;
    final subtitle =
        '${request.pickupAddress} ← ${request.dropoffAddress}';
    final rawId = request.id.trim();
    final idLabel = rawId.isEmpty
        ? 'TAXI'
        : 'TAXI-${rawId.length <= 4 ? rawId : rawId.substring(rawId.length - 4)}';

    return _ordersListShell(
      onTap: () => _openTaxiActivity(request),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  idLabel,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ),
              _statusPill(request.statusLabelAr, statusColor),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: Color(0xFF1A1A1A),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${request.fare.toLocaleString()} د.ع',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE8EEF0)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  request.createdAt != null
                      ? _formatActivityDate(request.createdAt!)
                      : '',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_left,
                size: 20,
                color: Color(0xFF9CA3AF),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatActivityDate(DateTime at) {
    final local = at.toLocal();
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'م' : 'ص';
    return '${months[local.month - 1]} ${local.year} • $hour:$minute $period';
  }

  void _openTaxiActivity(TaxiRequest request) {
    if (request.isPending) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TaxiWaitingScreen(
            createParams: TaxiTripCreateParams(
              pickupAddress: request.pickupAddress,
              dropoffAddress: request.dropoffAddress,
              pickupLat: request.pickupLat,
              pickupLng: request.pickupLng,
              dropoffLat: request.dropoffLat,
              dropoffLng: request.dropoffLng,
              distanceKm: request.distanceKm,
              taxiType: request.taxiType.toApiName,
              confirmedFare: request.fare,
              waypoints: request.waypoints,
              isRoundTrip: request.isRoundTrip,
              waitingMinutes: request.waitingMinutes,
            ),
            resumeExisting: true,
            transferred: request.statusAr.contains('تحويل') ||
                request.statusAr.contains('كابتن آخر'),
          ),
        ),
      );
      return;
    }

    if (request.hasAssignedDriver || request.canShowLiveTracking) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const TaxiLiveTrackingScreen()),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const TaxiCustomerShell()),
    );
  }

  Widget _buildOrderCard(ActiveOrder order) {
    final checkout = context.checkoutProvider;
    final isCompleted = order.statusKey == 'completed';
    final isRejected =
        order.statusKey == 'rejected' || order.statusKey == 'cancelled';
    final statusColor = _statusPillColor(order.statusKey);
    final storeName = (order.merchantStoreName ?? '').trim().isNotEmpty
        ? order.merchantStoreName!.trim()
        : (order.isRestaurantOrder ? 'مطعم' : 'متجر');
    final itemsLabel = order.itemsCount <= 0
        ? 'بدون أصناف'
        : '${order.itemsCount} ${order.itemsCount == 1 ? 'صنف' : 'أصناف'}';

    final below = <Widget>[];
    if (order.statusKey == 'pending') {
      below.add(
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _PendingApprovalCountdown(order: order),
        ),
      );
    }
    if (order.statusKey == 'adjustment_pending') {
      below.add(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _actionChip(
              label: 'موافقة على التعديل',
              color: Colors.green,
              onTap: () => _confirmAdjustmentResponse(order, true),
            ),
            _actionChip(
              label: 'رفض التعديل',
              color: Colors.red,
              onTap: () => _confirmAdjustmentResponse(order, false),
            ),
          ],
        ),
      );
    }
    if (_canRequestCancel(order)) {
      below.add(
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _actionChip(
            label: 'إلغاء الطلب',
            color: Colors.red,
            onTap: () => _confirmCancelRequest(order),
          ),
        ),
      );
    }
    if (order.statusKey == 'return_pending') {
      below.add(
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            'أُلغي الطلب وسيُرجع المنتج أو الطعام للمتجر',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFFE65100),
            ),
          ),
        ),
      );
    }
    if (order.statusKey == 'cancel_requested') {
      below.add(
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            'بانتظار موافقة التاجر على الإلغاء',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.deepOrange,
            ),
          ),
        ),
      );
    }
    if (isCompleted || isRejected) {
      below.add(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _actionChip(
              label: 'إعادة الطلب',
              color: AppColors.primary,
              onTap: () {
                final ok = checkout.reorderFromPreviousOrder(order);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'تمت إضافة نفس الطلب إلى السلة.'
                          : 'تعذر إعادة الطلب الآن (تحقق من المتجر أو وجود طلب نشط).',
                    ),
                  ),
                );
              },
            ),
            if (isCompleted && !order.isRated)
              _actionChip(
                label: 'قيم التاجر',
                color: Colors.amber.shade700,
                onTap: () => _showRatingDialog(order),
              ),
            if (order.isRated)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'تم التقييم ✓',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: Colors.grey,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return _ordersListShell(
      onTap: () => _showTrackingSheet(context, order),
      below: below,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  checkout.displayOrderNumber(order),
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ),
              _statusPill(order.customerFacingStatusAr, statusColor),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            storeName,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: Color(0xFF1A1A1A),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  itemsLabel,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ),
              Text(
                '${order.price.toLocaleString()} د.ع',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color:
                      isRejected ? const Color(0xFFC62828) : AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, thickness: 1, color: Color(0xFFE8EEF0)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  order.dateAr,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_left,
                size: 20,
                color: Color(0xFF9CA3AF),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionChip({
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
            fontSize: 12,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  bool _canRequestCancel(ActiveOrder order) {
    return order.statusKey != 'completed' &&
        order.statusKey != 'cancelled' &&
        order.statusKey != 'rejected' &&
        order.statusKey != 'cancel_requested' &&
        order.statusKey != 'return_pending';
  }

  Future<void> _confirmAdjustmentResponse(
    ActiveOrder order,
    bool approve,
  ) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(approve ? 'موافقة على التعديل' : 'رفض التعديل'),
        content: Text(
          approve
              ? 'سيتم قبول الطلب بمبلغ ${order.price.toLocaleString()} د.ع وبدء التجهيز.'
              : 'سيتم إلغاء الطلب بالكامل ولن يُنفَّذ.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('تراجع'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: !approve,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(approve ? 'موافقة' : 'رفض التعديل'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await context
        .checkoutProvider
        .respondToOrderAdjustment(order.id, approve: approve);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (approve ? 'تم قبول الطلب المعدّل.' : 'تم إلغاء الطلب.')
              : 'تعذر تنفيذ العملية. حاول مجدداً.',
        ),
      ),
    );
  }

  Future<void> _confirmCancelRequest(ActiveOrder order) async {
    final reasonController = TextEditingController();
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('إلغاء الطلب'),
        content: Column(
          children: [
            const SizedBox(height: 8),
            Text(
              order.statusKey == 'delivering' &&
                      (order.deliveryStatusKey == 'picked_up' ||
                          order.deliveryStatusKey == 'on_way')
                  ? 'الطلب مع المندوب. سيُرجع المنتج أو الطعام للمتجر بعد الإلغاء. اكتب سبب الإلغاء (3 كلمات على الأقل).'
                  : 'سيتم إلغاء الطلب مباشرة بدون موافقة التاجر. اكتب سبب الإلغاء (3 كلمات على الأقل).',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
            ),
            const SizedBox(height: 12),
            CupertinoTextField(
              controller: reasonController,
              placeholder: 'سبب الإلغاء',
              maxLines: 3,
              padding: const EdgeInsets.all(10),
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
            ),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('تراجع'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تأكيد الإلغاء'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      reasonController.dispose();
      return;
    }
    final reason = reasonController.text.trim();
    reasonController.dispose();
    final words =
        reason.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'سبب الإلغاء مطلوب ويجب أن يكون 3 كلمات على الأقل.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    final ok = context.checkoutProvider.requestOrderCancellation(
      order.id,
      reason: reason,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'تم إلغاء الطلب.'
              : 'لا يمكن إلغاء هذا الطلب حالياً.',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
      ),
    );
  }

  void _showTrackingSheet(BuildContext context, ActiveOrder order) {
    showCupertinoModalPopup(
      context: context,
      builder: (context) => OrderTrackingSheet(order: order),
    );
  }

  void _showRatingDialog(ActiveOrder order) {
    int selectedStars = 5;
    final commentController = TextEditingController();
    bool isSubmitting = false;

    showCupertinoDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => CupertinoAlertDialog(
          title:
              const Text('تقييم المتجر', style: TextStyle(fontFamily: 'Cairo')),
          content: Column(
            children: [
              const SizedBox(height: 12),
              Text(order.merchantStoreName ?? 'المتجر',
                  style: const TextStyle(fontFamily: 'Cairo')),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  return GestureDetector(
                    onTap: () =>
                        setDialogState(() => selectedStars = index + 1),
                    child: Icon(
                      index < selectedStars
                          ? CupertinoIcons.star_fill
                          : CupertinoIcons.star,
                      color: index < selectedStars
                          ? Colors.amber
                          : Colors.grey.shade400,
                      size: 28,
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),
              CupertinoTextField(
                controller: commentController,
                placeholder: 'اكتب رأيك هنا (اختياري)',
                maxLines: 3,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
              ),
            ],
          ),
          actions: [
            CupertinoDialogAction(
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
              onPressed: () => Navigator.pop(context),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: isSubmitting
                  ? null
                  : () async {
                      setDialogState(() => isSubmitting = true);
                      try {
                        await context.checkoutProvider.submitMerchantReview(
                              orderId: order.id,
                              stars: selectedStars,
                              comment: commentController.text.trim(),
                            );
                        if (context.mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('شكراً لتقييمك!')),
                          );
                        }
                      } catch (e) {
                        setDialogState(() => isSubmitting = false);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('خطأ: $e')),
                        );
                      }
                    },
              child: isSubmitting
                  ? const CupertinoActivityIndicator()
                  : const Text('إرسال', style: TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        ),
      ),
    );
  }
}

// Taxi request status banner removed (old taxi service)

class _PendingApprovalCountdown extends StatefulWidget {
  final ActiveOrder order;

  const _PendingApprovalCountdown({required this.order});

  @override
  State<_PendingApprovalCountdown> createState() =>
      _PendingApprovalCountdownState();
}

class _PendingApprovalCountdownState extends State<_PendingApprovalCountdown> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = context
        .checkoutProvider
        .pendingApprovalRemainingLabelAr(widget.order);
    if (label == null) return const SizedBox.shrink();
    return Text(
      label,
      style: const TextStyle(
        color: Colors.red,
        fontSize: 11,
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

// Taxi notice details removed (old taxi service)
