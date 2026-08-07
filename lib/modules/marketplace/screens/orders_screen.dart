import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_bottom_nav_style.dart';
import '../../marketplace/providers/customer_checkout_context.dart';
import '../../../models/app_models.dart';
import '../../../utils/extensions.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/internal_contact_buttons.dart';
import '../../../widgets/order_tracking_sheet.dart';
import '../models/customer_activity_item.dart';
import '../../taxi/models/taxi_request.dart';
import '../../taxi/providers/taxi_provider.dart';
import '../../taxi/screens/customer/taxi_customer_shell.dart';
import '../../taxi/screens/customer/taxi_live_tracking_screen.dart';
import '../../taxi/screens/customer/taxi_waiting_screen.dart';
import '../../taxi/utils/taxi_labels.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  int _selectedSegment = 0;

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

  @override
  Widget build(BuildContext context) {
    final checkout = context.watchCheckoutProvider();
    final taxi = context.watch<TaxiProvider>();
    final activeItems = buildCustomerActivityFeed(
      orders: checkout.orders,
      activeTaxi: taxi.currentRequest,
      taxiHistory: taxi.requests,
      activeOnly: true,
    );
    final pastItems = buildCustomerActivityFeed(
      orders: checkout.orders,
      activeTaxi: taxi.currentRequest,
      taxiHistory: taxi.requests,
      activeOnly: false,
    );

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      navigationBar: const CupertinoNavigationBar(
        middle: Text('نشاطي', style: TextStyle(fontWeight: FontWeight.bold)),
        border: null,
      ),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                child: CupertinoSlidingSegmentedControl<int>(
                  groupValue: _selectedSegment,
                  onValueChanged: (value) =>
                      setState(() => _selectedSegment = value!),
                  children: const {
                    0: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'النشاط الحالي',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    1: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'السابق',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  },
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refreshAll,
                child: _selectedSegment == 0
                    ? _buildFeed(
                        items: activeItems,
                        emptyTitle: 'لا يوجد نشاط حالياً',
                        emptySubtitle:
                            'طلبات المتاجر ورحلات التكسي النشطة تظهر هنا',
                      )
                    : _buildPastFeed(pastItems),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPastFeed(List<CustomerActivityItem> pastItems) {
    final split = splitPastCustomerActivity(pastItems);
    if (split.today.isEmpty && split.last7Days.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.45,
            child: _buildEmptyState(
              'لا يوجد سجل حديث',
              'يظهر هنا طلبات اليوم وآخر 7 أيام فقط',
            ),
          ),
        ],
      );
    }

    final children = <Widget>[];
    if (split.today.isNotEmpty) {
      children.add(_sectionHeader('طلبات اليوم'));
      children.addAll(_mapActivityCards(split.today, past: true));
    }
    if (split.last7Days.isNotEmpty) {
      children.add(_sectionHeader('آخر 7 أيام'));
      children.addAll(_mapActivityCards(split.last7Days, past: true));
    }
    children.add(const SizedBox(height: 8));

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: children,
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: Color(0xFF334155),
        ),
      ),
    );
  }

  List<Widget> _mapActivityCards(
    List<CustomerActivityItem> items, {
    required bool past,
  }) {
    var marketplaceIndex = 0;
    return items.map((item) {
      if (item is MarketplaceActivityItem) {
        marketplaceIndex += 1;
        if (past) return _buildHistoryItem(item.order);
        return _buildOrderCard(item.order, displayIndex: marketplaceIndex);
      }
      if (item is TaxiActivityItem) {
        return _buildTaxiActivityCard(item.request, past: past);
      }
      return const SizedBox.shrink();
    }).toList();
  }

  Widget _buildFeed({
    required List<CustomerActivityItem> items,
    required String emptyTitle,
    required String emptySubtitle,
    bool past = false,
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
      padding: const EdgeInsets.all(16),
      children: _mapActivityCards(items, past: past),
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

  Widget _buildTaxiActivityCard(TaxiRequest request, {required bool past}) {
    final statusColor = request.isCancelled
        ? const Color(0xFFC62828)
        : request.isCompleted
            ? const Color(0xFF2E7D32)
            : AppColors.primary;
    final route =
        '${request.pickupAddress} ← ${request.dropoffAddress}';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CupertinoColors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'تكسي',
                  style: TextStyle(
                    color: Color(0xFF0369A1),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'Cairo',
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  request.statusLabelAr,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Cairo',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            route,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${request.taxiTypeLabelAr} · ${request.fare.toLocaleString()} د.ع',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: CupertinoColors.systemGrey,
            ),
          ),
          if ((request.driverName ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '${TaxiLabels.captain}: ${request.driverName}',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: CupertinoColors.systemGrey,
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: AppBottomNavStyle.primaryActionButton(
              onPressed: () => _openTaxiActivity(request),
              radius: 12,
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                past
                    ? 'عرض في خدمة التكسي'
                    : request.isPending
                        ? 'متابعة البحث'
                        : 'تتبع الرحلة',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  fontFamily: 'Cairo',
                ),
              ),
            ),
          ),
        ],
      ),
    );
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

  Widget _buildOrderCard(
    ActiveOrder order, {
    required int displayIndex,
  }) {
    final checkout = context.checkoutProvider;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CupertinoColors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10)
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (order.isRestaurantOrder
                                  ? Colors.orange
                                  : AppColors.primary)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          order.isRestaurantOrder ? 'مطعم' : 'متجر',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'Cairo',
                            color: order.isRestaurantOrder
                                ? Colors.orange.shade800
                                : AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'طلب $displayIndex',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  Text(order.dateAr,
                      style: const TextStyle(
                          color: CupertinoColors.systemGrey, fontSize: 11)),
                  const SizedBox(height: 2),
                  Text(
                    checkout.orderElapsedLabelAr(order),
                    style: const TextStyle(
                      color: CupertinoColors.systemGrey2,
                      fontSize: 11,
                      fontFamily: 'Cairo',
                    ),
                  ),
                  if (order.statusKey == 'pending') ...[
                    const SizedBox(height: 2),
                    _PendingApprovalCountdown(order: order),
                  ],
                  if (order.statusKey == 'adjustment_pending') ...[
                    const SizedBox(height: 2),
                    const Text(
                      'التاجر عدّل الطلب — راجع التفاصيل أدناه',
                      style: TextStyle(
                        color: Colors.deepOrange,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'Cairo',
                      ),
                    ),
                  ],
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20)),
                child: Text(order.statusAr,
                    style: TextStyle(
                        color: Colors.orange[800],
                        fontSize: 10,
                        fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          if (order.deliveryStatusKey != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  order.deliveryStatusAr ?? '',
                  style: TextStyle(
                    color: Colors.blue[800],
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
          if ((order.assignedCourierName ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'المندوب: ${order.assignedCourierName}',
              style: const TextStyle(
                fontSize: 11,
                color: CupertinoColors.systemGrey,
              ),
            ),
          ],
          if (order.statusKey == 'cancelled' &&
              order.noteAr.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  order.noteAr,
                  style: const TextStyle(
                    color: Colors.red,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Cairo',
                  ),
                ),
              ),
            ),
          ],
          if (order.statusKey == 'pending' &&
              order.merchantReadAt != null &&
              order.merchantReadAt!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'تمت قراءة الطلب من التاجر',
                  style: TextStyle(
                    color: Colors.blue,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Cairo',
                  ),
                ),
              ),
            ),
          ],
          if (order.codConfirmed) ...[
            const SizedBox(height: 6),
            const Text(
              '✓ تم الدفع نقداً',
              style: TextStyle(
                fontSize: 11,
                color: Colors.green,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
          if (order.statusKey == 'adjustment_pending') ...[
            const SizedBox(height: 10),
            ...order.lineItems.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(
                      item.isAvailable ? Icons.check_circle : Icons.cancel,
                      size: 16,
                      color: item.isAvailable ? Colors.green : Colors.red,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${item.nameAr} (${item.quantity} × ${item.price.toLocaleString()} د.ع)',
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'Cairo',
                          decoration: item.isAvailable
                              ? null
                              : TextDecoration.lineThrough,
                          color:
                              item.isAvailable ? Colors.black87 : Colors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (order.noteAr.contains('سبب التعديل:')) ...[
              const SizedBox(height: 6),
              Text(
                order.noteAr,
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'Cairo',
                  height: 1.4,
                  color: Colors.deepOrange,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if ((order.originalPrice ?? 0) > 0 &&
                order.originalPrice != order.price) ...[
              const SizedBox(height: 4),
              Text(
                'السعر السابق: ${order.originalPrice!.toLocaleString()} د.ع',
                style: const TextStyle(
                  fontSize: 11,
                  color: CupertinoColors.systemGrey,
                  decoration: TextDecoration.lineThrough,
                  fontFamily: 'Cairo',
                ),
              ),
            ],
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12.0),
            child: Divider(height: 1, color: Color(0xFFF2F2F7)),
          ),
          Row(
            children: [
              if (order.image != null)
                AppImage(
                  imageData: order.image,
                  width: 50,
                  height: 50,
                  borderRadius: BorderRadius.circular(12),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(order.itemsNameAr,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w500),
                        maxLines: 1),
                    Text("${order.itemsCount} عناصر",
                        style: const TextStyle(
                            color: CupertinoColors.systemGrey, fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text("${order.price.toLocaleString()} د.ع",
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 16)),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  if (order.statusKey == 'adjustment_pending') ...[
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(10),
                      minimumSize: const Size(0, 35),
                      onPressed: () => _confirmAdjustmentResponse(order, true),
                      child: const Text(
                        'موافقة على التعديل',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(10),
                      minimumSize: const Size(0, 35),
                      onPressed: () => _confirmAdjustmentResponse(order, false),
                      child: const Text(
                        'رفض التعديل',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ),
                  ],
                  if (_canRequestCancel(order))
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(10),
                      minimumSize: const Size(0, 35),
                      onPressed: () => _confirmCancelRequest(order),
                      child: const Text(
                        'إلغاء الطلب',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ),
                  if (order.statusKey == 'cancel_requested')
                    Container(
                      margin: const EdgeInsetsDirectional.only(start: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'بانتظار موافقة التاجر',
                        style: TextStyle(
                          color: Colors.orange,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          fontFamily: 'Cairo',
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    color: Colors.orange,
                    borderRadius: BorderRadius.circular(10),
                    minimumSize: const Size(0, 35),
                    onPressed: () => _showTrackingSheet(context, order),
                    child: const Text("تتبع الطلب",
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.white)),
                  ),
                ],
              ),
            ],
          ),
          if ((order.merchantPhone ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            InternalContactButtons.order(
              orderId: order.id,
              otherPartyName: order.merchantStoreName ?? 'التاجر',
              receiverPhone: order.merchantPhone,
              chatLabel: 'مراسلة التاجر',
            ),
          ],
        ],
      ),
    );
  }

  bool _canRequestCancel(ActiveOrder order) {
    return order.statusKey != 'completed' &&
        order.statusKey != 'cancelled' &&
        order.statusKey != 'rejected' &&
        order.statusKey != 'cancel_requested';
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
            const Text(
              'سيتم إلغاء الطلب مباشرة بدون موافقة التاجر. اكتب سبب الإلغاء (3 كلمات على الأقل).',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 13),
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

  Widget _buildHistoryItem(ActiveOrder order) {
    final checkout = context.checkoutProvider;
    final isRejected =
        order.statusKey == 'rejected' || order.statusKey == 'cancelled';
    final isCompleted = order.statusKey == 'completed';

    final typeLabel = order.isRestaurantOrder ? 'مطعم' : 'متجر';
    final typeColor = order.isRestaurantOrder
        ? Colors.orange.shade700
        : AppColors.primary;

    final items = order.lineItems.isNotEmpty
        ? order.lineItems
        : order.itemsNameAr.isNotEmpty
            ? order.itemsNameAr
                .split(',')
                .map((name) => OrderLineItem(
                      nameAr: name.trim(),
                      nameEn: name.trim(),
                      quantity: 1,
                      price: 0,
                    ))
                .toList()
            : <OrderLineItem>[];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: CupertinoColors.white,
          borderRadius: BorderRadius.circular(15)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── الرقم + النوع + الحالة ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      checkout.displayOrderNumber(order),
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Text(order.dateAr,
                        style: const TextStyle(
                            color: CupertinoColors.systemGrey, fontSize: 11)),
                  ],
                ),
              ),
              if (order.merchantStoreName != null) ...[
                Text(order.merchantStoreName!,
                    style: const TextStyle(
                        fontSize: 12, color: CupertinoColors.systemGrey)),
                const SizedBox(width: 8),
              ],
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  typeLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: typeColor,
                    fontFamily: 'Cairo',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // ── حالة الطلب ──
          Row(
            children: [
              Icon(
                isCompleted
                    ? CupertinoIcons.check_mark_circled_solid
                    : CupertinoIcons.xmark_circle_fill,
                size: 14,
                color: isCompleted
                    ? CupertinoColors.systemGreen
                    : Colors.red,
              ),
              const SizedBox(width: 4),
              Text(
                isCompleted ? order.statusAr : order.statusAr,
                style: TextStyle(
                  fontSize: 12,
                  color: isCompleted
                      ? CupertinoColors.systemGreen
                      : Colors.red,
                  fontFamily: 'Cairo',
                ),
              ),
            ],
          ),
          // ── محتويات الطلب ──
          if (items.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0xFFF2F2F7)),
            const SizedBox(height: 8),
            ...items.take(5).map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      if (item.image != null && item.image!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: AppImage(
                            imageData: item.image!,
                            width: 36,
                            height: 36,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      Expanded(
                        child: Text(
                          item.nameAr,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w500),
                          maxLines: 1,
                        ),
                      ),
                      Text(
                        'x${item.quantity}',
                        style: const TextStyle(
                            fontSize: 12,
                            color: CupertinoColors.systemGrey),
                      ),
                      if (item.price > 0) ...[
                        const SizedBox(width: 8),
                        Text(
                          '${(item.price * item.quantity).toPrice()} د.ع',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                )),
            if (items.length > 5)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '+${items.length - 5} عناصر أخرى',
                  style: const TextStyle(
                    fontSize: 12,
                    color: CupertinoColors.systemGrey,
                    fontFamily: 'Cairo',
                  ),
                ),
              ),
          ] else if (order.itemsNameAr.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(order.itemsNameAr,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w500),
                maxLines: 2,
                overflow: TextOverflow.ellipsis),
          ],
          const SizedBox(height: 8),
          const Divider(height: 1, color: Color(0xFFF2F2F7)),
          const SizedBox(height: 8),
          // ── تفاصيل السعر ──
          if (order.itemsSubtotalIqd != null && order.itemsSubtotalIqd! > 0)
            _priceRow('المجموع الفرعي', order.itemsSubtotalIqd!, null),
          if (order.deliveryFeeIqd != null && order.deliveryFeeIqd! > 0)
            _priceRow('التوصيل', order.deliveryFeeIqd!, null),
          if (order.promoDiscountIqd != null && order.promoDiscountIqd! > 0)
            _priceRow('الخصم', -order.promoDiscountIqd!,
                CupertinoColors.systemGreen),
          if (order.originalPrice != null &&
              order.originalPrice! > 0 &&
              order.originalPrice != order.price)
            _priceRow('السعر الأصلي', order.originalPrice!,
                CupertinoColors.systemGrey),
          _priceRow(
            'المجموع الكلي',
            order.price,
            isRejected ? Colors.red : CupertinoColors.systemGreen,
            bold: true,
          ),
          const SizedBox(height: 12),
          // ── أزرار الإجراءات ──
          Row(
            children: [
              Expanded(
                child: AppBottomNavStyle.primaryActionButton(
                  onPressed: () {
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
                    if (ok) {
                      setState(() => _selectedSegment = 0);
                    }
                  },
                  radius: 10,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: const Text(
                    'إعادة الطلب',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
              ),
              if (isCompleted && !order.isRated) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    color: Colors.amber.shade700,
                    borderRadius: BorderRadius.circular(10),
                    onPressed: () => _showRatingDialog(order),
                    child: const Text(
                      'قيم التاجر',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: Colors.white,
                        fontFamily: 'Cairo',
                      ),
                    ),
                  ),
                ),
              ],
              if (order.isRated) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'تم التقييم ✓',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: Colors.grey,
                        fontFamily: 'Cairo',
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _priceRow(String label, int amount, Color? color,
      {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                fontSize: 12,
                fontFamily: 'Cairo',
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                color: bold ? Colors.black : CupertinoColors.systemGrey,
              )),
          Text(
            '${amount.abs().toPrice()} د.ع',
            style: TextStyle(
              fontSize: 12,
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              color: color ??
                  (amount < 0
                      ? CupertinoColors.systemGreen
                      : Colors.black),
            ),
          ),
        ],
      ),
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
