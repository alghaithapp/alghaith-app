import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/orders/order_adjustment.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/app_models.dart';
import '../../../providers/app_provider.dart';
import '../../../utils/extensions.dart';
import '../../../utils/helpers.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/internal_chat_button.dart';
import '../../../widgets/internal_contact_buttons.dart';
import '../../marketplace/providers/customer_checkout_context.dart';
import '../providers/merchant_provider_context.dart';
import '../services/merchant_service.dart';

class OrderDetailsScreen extends StatefulWidget {
  final ActiveOrder order;

  const OrderDetailsScreen({super.key, required this.order});

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen> {
  late List<OrderLineItem> _lineItems;
  bool _submitting = false;
  Timer? _countdownTicker;

  @override
  void initState() {
    super.initState();
    _lineItems = widget.order.lineItems
        .map((item) => item.copyWith(isAvailable: true))
        .toList();
    _countdownTicker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        context.merchantProvider.markIncomingOrderAsRead(widget.order.id),
      );
    });
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
    super.dispose();
  }

  ActiveOrder get _liveOrder {
    final merchant = context.watchMerchantProvider();
    return merchant.merchantIncomingOrders.firstWhere(
      (order) => order.id == widget.order.id,
      orElse: () => widget.order,
    );
  }

  int get _adjustedTotal => computeAdjustedOrderTotal(_liveOrder, _lineItems);

  bool get _hasLineChanges {
    String keyOf(OrderLineItem item) =>
        '${item.productId ?? ''}|${item.nameAr}|${item.quantity}|${item.isAvailable}|${item.price}';
    final original = widget.order.lineItems
        .map((item) => item.copyWith(isAvailable: true))
        .map(keyOf)
        .toList()
      ..sort();
    final current = _lineItems.map(keyOf).toList()..sort();
    return original.join('||') != current.join('||');
  }

  int get _availableCount =>
      _lineItems.where((item) => item.isAvailable).length;

  bool get _hasCustomerLocation {
    final lat = _liveOrder.customerLatitude;
    final lng = _liveOrder.customerLongitude;
    return lat != null &&
        lng != null &&
        lat.abs() > 0.001 &&
        lng.abs() > 0.001;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final checkout = context.watchCheckoutProvider();
    final merchant = context.watchMerchantProvider();
    final order = _liveOrder;
    final labels = merchant.merchantLabels;
    final canAdjust = order.statusKey == 'pending';
    final waitingCustomer = order.statusKey == 'adjustment_pending';
    if (!_hasLineChanges &&
        _lineItems.isEmpty &&
        order.lineItems.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _hasLineChanges) return;
        setState(() {
          _lineItems = order.lineItems
              .map((item) => item.copyWith(isAvailable: true))
              .toList();
        });
      });
    }
    final itemsSubtotal = resolveOrderItemsSubtotal(order);
    final deliveryFee = resolveOrderDeliveryFee(order);
    final promo = resolveOrderPromoDiscount(order);
    final remaining = checkout.pendingApprovalRemainingSeconds(order);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          foregroundColor: AppColors.accent,
          iconTheme: const IconThemeData(color: AppColors.accent),
          title: const Text(
            'تفاصيل الطلب',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w900,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          checkout.displayOrderNumber(order),
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      _StatusPill(label: order.statusAr, statusKey: order.statusKey),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    checkout.orderElapsedLabelAr(order).isNotEmpty
                        ? checkout.orderElapsedLabelAr(order)
                        : order.dateAr,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${order.price.toPrice()} د.ع',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w900,
                      fontSize: 22,
                      color: AppColors.accentDark,
                    ),
                  ),
                  if (order.statusKey == 'pending' && remaining != null) ...[
                    const SizedBox(height: 12),
                    _CountdownBanner(seconds: remaining),
                  ],
                  if (waitingCustomer) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'أُرسل التعديل للزبون وبانتظار موافقته أو رفضه.',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE65100),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'بيانات الزبون',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _KV('الاسم', order.customerNameAr),
                  _KV('الهاتف', order.customerPhone),
                  if (order.customerPhone.trim().isNotEmpty &&
                      order.customerPhone != '07700000000') ...[
                    const SizedBox(height: 8),
                    InternalContactButtons.order(
                      orderId: order.id,
                      otherPartyName: order.customerNameAr,
                      receiverPhone: order.customerPhone,
                      chatLabel: 'مراسلة الزبون',
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'موقع التوصيل',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    order.addressAr.trim().isEmpty
                        ? 'لا يوجد عنوان مكتوب'
                        : order.addressAr,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w700,
                      height: 1.45,
                    ),
                  ),
                  if (_hasCustomerLocation) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => AppHelpers.openExternalMapNavigation(
                        latitude: order.customerLatitude!,
                        longitude: order.customerLongitude!,
                        context: context,
                      ),
                      icon: const Icon(Icons.map_outlined),
                      label: const Text(
                        'فتح الموقع على الخريطة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: BorderSide(
                          color: AppColors.primary.withValues(alpha: 0.35),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: '${labels.itemPluralAr} المطلوبة',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (canAdjust) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'تعديل الطلب قبل القبول:\n• زد أو أنقص كمية أي صنف\n• أضف منتجاً جديداً من متجرك\n• أو أزل صنفاً غير متوفر\nثم أرسل التعديل للزبون مع السبب.',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_lineItems.isEmpty)
                    const Text(
                      'لا توجد عناصر مفصلة. يمكنك إضافة منتجات من متجرك.',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        color: AppColors.textSecondary,
                      ),
                    )
                  else
                    for (var i = 0; i < _lineItems.length; i++) ...[
                      if (i > 0) const Divider(height: 18),
                      _ItemRow(
                        item: _lineItems[i],
                        canAdjust: canAdjust,
                        enabled: !_submitting,
                        onAvailabilityChanged: (value) {
                          setState(() {
                            _lineItems[i] =
                                _lineItems[i].copyWith(isAvailable: value);
                          });
                        },
                        onQuantityChanged: (qty) {
                          setState(() {
                            _lineItems[i] = _lineItems[i].copyWith(
                              quantity: qty < 1 ? 1 : qty,
                              isAvailable: true,
                            );
                          });
                        },
                      ),
                    ],
                  if (canAdjust) ...[
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: _submitting
                          ? null
                          : () => _openAddProductSheet(merchant),
                      icon: const Icon(Icons.add_shopping_cart_rounded),
                      label: const Text(
                        'إضافة منتج جديد إلى الطلب',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'الملخص المالي',
              child: Column(
                children: [
                  _KV(
                    'مجموع الأصناف',
                    '${(_hasLineChanges && canAdjust ? orderLineItemsSubtotal(_lineItems, onlyAvailable: true) : (itemsSubtotal > 0 ? itemsSubtotal : order.price)).toPrice()} د.ع',
                  ),
                  if (deliveryFee > 0)
                    _KV('أجور التوصيل', '${deliveryFee.toPrice()} د.ع'),
                  if (promo > 0)
                    _KV('الخصم', '- ${promo.toPrice()} د.ع'),
                  if (_hasLineChanges && canAdjust)
                    _KV(
                      'بعد التعديل',
                      '${_adjustedTotal.toPrice()} د.ع',
                      emphasize: true,
                    )
                  else
                    _KV(
                      'الإجمالي',
                      '${order.price.toPrice()} د.ع',
                      emphasize: true,
                    ),
                  _KV('طريقة الدفع', order.paymentMethodAr),
                  if (order.deliveryStatusAr != null &&
                      order.deliveryStatusAr!.trim().isNotEmpty)
                    _KV('حالة التوصيل', order.deliveryStatusAr!),
                ],
              ),
            ),
            if (_hasAssignedCourier(order)) ...[
              const SizedBox(height: 12),
              _SectionCard(
                title: 'مندوب التوصيل',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _KV(
                      'الاسم',
                      (order.assignedCourierName ?? '').trim().isNotEmpty
                          ? order.assignedCourierName!.trim()
                          : 'مندوب التوصيل',
                    ),
                    if ((order.courierPhone ?? '').trim().isNotEmpty)
                      _KV('الهاتف', order.courierPhone!.trim()),
                    const SizedBox(height: 8),
                    _MerchantCourierContactButtons(order: order),
                  ],
                ),
              ),
            ],
            if (order.noteAr.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              _SectionCard(
                title: order.noteAr.contains('التاجر عدّل')
                    ? 'ملاحظات / سبب التعديل'
                    : 'ملاحظات الزبون',
                child: Text(
                  order.noteAr,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    height: 1.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 80),
          ],
        ),
        bottomNavigationBar: _BottomActions(
          order: order,
          canAdjust: canAdjust,
          hasChanges: _hasLineChanges,
          availableCount: _availableCount,
          submitting: _submitting,
          onAccept: () => app.updateOrderStatus(
            order.id,
            'accepted',
            'تمت الموافقة',
            'Approved',
          ),
          onSendAdjustment: () => _sendAdjustment(merchant),
          onReject: () => _rejectWithReason(context, app, order.id),
          onReadyOrComplete: () {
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
          onApproveCancel: () =>
              app.resolveCustomerCancellationRequestByMerchant(
            order.id,
            approve: true,
          ),
          onRejectCancel: () =>
              app.resolveCustomerCancellationRequestByMerchant(
            order.id,
            approve: false,
          ),
        ),
      ),
    );
  }

  Future<void> _openAddProductSheet(MerchantService merchant) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: CircularProgressIndicator(),
          ),
        ),
      ),
    );
    try {
      await merchant.refreshMerchantProductsFromCloud();
    } catch (_) {
      // نستخدم القائمة المحلية إن تعذّر التحديث
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();

    final products = merchant.merchantCatalogForOrderAdjust;
    if (products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا توجد منتجات متاحة للإضافة. تأكد أن منتجاتك معتمدة ومتاحة.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    final selected = await showModalBottomSheet<ListItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        var query = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filtered = products.where((item) {
              if (query.trim().isEmpty) return true;
              final q = query.trim();
              return item.nameAr.contains(q) || item.nameEn.contains(q);
            }).toList();
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.75,
                child: Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Text(
                        'إضافة منتج جديد إلى الطلب',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        onChanged: (value) =>
                            setModalState(() => query = value),
                        decoration: const InputDecoration(
                          hintText: 'بحث عن منتج…',
                          hintStyle: TextStyle(fontFamily: 'Cairo'),
                          prefixIcon: Icon(Icons.search),
                          border: OutlineInputBorder(),
                        ),
                        style: const TextStyle(fontFamily: 'Cairo'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(
                              child: Text(
                                'لا نتائج',
                                style: TextStyle(fontFamily: 'Cairo'),
                              ),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final item = filtered[index];
                                return ListTile(
                                  leading: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: SizedBox(
                                      width: 44,
                                      height: 44,
                                      child: AppImage(
                                        imageData: item.image,
                                        width: 44,
                                        height: 44,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    item.nameAr,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${item.price.toPrice()} د.ع',
                                    style: const TextStyle(fontFamily: 'Cairo'),
                                  ),
                                  trailing: const Icon(
                                    Icons.add_circle,
                                    color: AppColors.primary,
                                  ),
                                  onTap: () => Navigator.pop(context, item),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (selected == null || !mounted) return;

    setState(() {
      final existingIndex = _lineItems.indexWhere(
        (line) =>
            line.isAvailable &&
            ((line.productId ?? '') == selected.id ||
                line.nameAr == selected.nameAr),
      );
      if (existingIndex >= 0) {
        final current = _lineItems[existingIndex];
        _lineItems[existingIndex] = current.copyWith(
          quantity: current.quantity + 1,
          isAvailable: true,
        );
      } else {
        _lineItems = [
          ..._lineItems,
          OrderLineItem(
            productId: selected.id,
            nameAr: selected.nameAr,
            nameEn: selected.nameEn,
            quantity: 1,
            price: selected.price,
            image: selected.image,
            isAvailable: true,
            subCategory: selected.subCategory,
          ),
        ];
      }
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تمت إضافة «${selected.nameAr}» — زد الكمية إن لزم ثم أرسل التعديل.',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
      ),
    );
  }

  Future<void> _sendAdjustment(MerchantService merchant) async {
    if (_availableCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'يجب أن يبقى منتج واحد متوفراً على الأقل.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }
    if (!_hasLineChanges) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لم يتم تعديل أي صنف بعد.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    final removed = unavailableItemNamesAr(_lineItems);
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'سبب تعديل الطلب',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'المبلغ الجديد: ${_adjustedTotal.toPrice()} د.ع'
              '${removed.isEmpty ? '' : '\nأصناف غير متوفرة: ${removed.join('، ')}'}',
              style: const TextStyle(fontFamily: 'Cairo', height: 1.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 3,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'اكتب سبب التعديل ليظهر للزبون',
                hintStyle: TextStyle(fontFamily: 'Cairo'),
                border: OutlineInputBorder(),
              ),
              style: const TextStyle(fontFamily: 'Cairo'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('تراجع', style: TextStyle(fontFamily: 'Cairo')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text(
              'إرسال للزبون',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (reason == null || !mounted) return;
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'يجب كتابة سبب التعديل.',
            style: TextStyle(fontFamily: 'Cairo'),
          ),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    final ok = await merchant.proposeOrderAdjustment(
      widget.order.id,
      _lineItems,
      reasonAr: reason,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'تم إرسال التعديل للزبون.' : 'تعذر إرسال التعديل. حاول مجدداً.',
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
      ),
    );
  }

  Future<void> _rejectWithReason(
    BuildContext context,
    AppProvider app,
    String orderId,
  ) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'سبب رفض الطلب',
          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'اكتب سبب الرفض ليظهر للزبون',
            border: OutlineInputBorder(),
          ),
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text(
              'تأكيد الرفض',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || reason.trim().isEmpty) return;
    app.updateOrderStatus(
      orderId,
      'cancelled',
      'ملغي من التاجر',
      'Cancelled by merchant',
      noteAr: 'سبب الرفض: ${reason.trim()}',
      noteEn: 'Rejected reason: ${reason.trim()}',
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String? title;
  final Widget child;

  const _SectionCard({this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w900,
                fontSize: 15,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

class _KV extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasize;

  const _KV(this.label, this.value, {this.emphasize = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: emphasize ? FontWeight.w900 : FontWeight.w700,
                fontSize: emphasize ? 15 : 13,
                color: emphasize ? AppColors.primary : AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final String statusKey;

  const _StatusPill({required this.label, required this.statusKey});

  @override
  Widget build(BuildContext context) {
    final color = switch (statusKey) {
      'pending' => AppColors.accent,
      'accepted' || 'delivering' || 'adjustment_pending' => AppColors.primary,
      'completed' => AppColors.success,
      'cancelled' => AppColors.error,
      'cancel_requested' => AppColors.accent,
      _ => AppColors.textSecondary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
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

class _CountdownBanner extends StatelessWidget {
  final int seconds;

  const _CountdownBanner({required this.seconds});

  @override
  Widget build(BuildContext context) {
    final urgent = seconds <= 120;
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    final color = urgent ? AppColors.error : AppColors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, color: color, size: 18),
          const SizedBox(width: 8),
          Text(
            'متبقي للقبول $minutes:$secs',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _QtyButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _QtyButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled
          ? AppColors.primary.withValues(alpha: 0.12)
          : Colors.grey.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            icon,
            size: 20,
            color: enabled ? AppColors.primary : Colors.grey,
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  final OrderLineItem item;
  final bool canAdjust;
  final bool enabled;
  final ValueChanged<bool> onAvailabilityChanged;
  final ValueChanged<int> onQuantityChanged;

  const _ItemRow({
    required this.item,
    required this.canAdjust,
    required this.enabled,
    required this.onAvailabilityChanged,
    required this.onQuantityChanged,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = (item.image ?? '').trim().isNotEmpty;
    return Row(
      children: [
        GestureDetector(
          onTap: hasImage ? () => _showImage(context) : null,
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: item.isAvailable
                  ? AppColors.accent.withValues(alpha: 0.12)
                  : Colors.grey.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: hasImage
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      AppImage(
                        imageData: item.image,
                        width: 52,
                        height: 52,
                        fit: BoxFit.cover,
                      ),
                      if (!item.isAvailable)
                        Container(
                          color: Colors.white.withValues(alpha: 0.55),
                          child: const Icon(
                            Icons.block_rounded,
                            color: Colors.grey,
                            size: 22,
                          ),
                        ),
                    ],
                  )
                : Icon(
                    item.isAvailable
                        ? Icons.shopping_bag_outlined
                        : Icons.block_rounded,
                    color: item.isAvailable ? AppColors.accentDark : Colors.grey,
                    size: 22,
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.nameAr,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  decoration:
                      item.isAvailable ? null : TextDecoration.lineThrough,
                  color: item.isAvailable ? Colors.black : Colors.grey,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${item.quantity} × ${item.price.toPrice()} د.ع',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              if (!item.isAvailable)
                const Text(
                  'غير متوفر',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.error,
                  ),
                ),
              if (canAdjust && item.isAvailable) ...[
                const SizedBox(height: 8),
                const Text(
                  'الكمية',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _QtyButton(
                      icon: Icons.remove_rounded,
                      enabled: enabled && item.quantity > 1,
                      onTap: () => onQuantityChanged(item.quantity - 1),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        '${item.quantity}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    _QtyButton(
                      icon: Icons.add_rounded,
                      enabled: enabled,
                      onTap: () => onQuantityChanged(item.quantity + 1),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'زيادة / إنقاص',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (canAdjust)
          Column(
            children: [
              Switch(
                value: item.isAvailable,
                activeThumbColor: Colors.green,
                onChanged: enabled ? onAvailabilityChanged : null,
              ),
              Text(
                item.isAvailable ? 'متوفر' : 'إزالة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: item.isAvailable
                      ? AppColors.textSecondary
                      : AppColors.error,
                ),
              ),
            ],
          ),
      ],
    );
  }

  void _showImage(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topLeft,
          children: [
            InteractiveViewer(
              child: AppImage(
                imageData: item.image,
                fit: BoxFit.contain,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                color: Colors.black54,
                shape: const CircleBorder(),
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomActions extends StatelessWidget {
  final ActiveOrder order;
  final bool canAdjust;
  final bool hasChanges;
  final int availableCount;
  final bool submitting;
  final VoidCallback onAccept;
  final VoidCallback onSendAdjustment;
  final VoidCallback onReject;
  final VoidCallback onReadyOrComplete;
  final VoidCallback onApproveCancel;
  final VoidCallback onRejectCancel;

  const _BottomActions({
    required this.order,
    required this.canAdjust,
    required this.hasChanges,
    required this.availableCount,
    required this.submitting,
    required this.onAccept,
    required this.onSendAdjustment,
    required this.onReject,
    required this.onReadyOrComplete,
    required this.onApproveCancel,
    required this.onRejectCancel,
  });

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[];

    if (canAdjust && !hasChanges) {
      buttons.add(
        _BottomBtn(
          label: 'قبول الطلب كاملاً',
          color: AppColors.accent,
          onTap: submitting ? null : onAccept,
        ),
      );
    }
    if (canAdjust && hasChanges && availableCount > 0) {
      buttons.add(
        _BottomBtn(
          label: 'إرسال التعديل للزبون',
          color: AppColors.primary,
          onTap: submitting ? null : onSendAdjustment,
        ),
      );
    }
    if (canAdjust) {
      buttons.add(
        _BottomBtn(
          label: 'رفض الطلب',
          color: AppColors.error,
          outlined: true,
          onTap: submitting ? null : onReject,
        ),
      );
    }
    if (order.statusKey == 'accepted') {
      buttons.add(
        _BottomBtn(
          label: order.requiresDelivery ? 'جاهز للتوصيل' : 'إكمال الطلب',
          color: AppColors.primary,
          onTap: onReadyOrComplete,
        ),
      );
    }
    if (order.statusKey == 'cancel_requested') {
      buttons.add(
        _BottomBtn(
          label: 'موافقة على الإلغاء',
          color: AppColors.error,
          onTap: onApproveCancel,
        ),
      );
      buttons.add(
        _BottomBtn(
          label: 'رفض طلب الإلغاء',
          color: AppColors.primary,
          outlined: true,
          onTap: onRejectCancel,
        ),
      );
    }

    if (buttons.isEmpty) return const SizedBox.shrink();

    return Material(
      elevation: 10,
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < buttons.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                buttons[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomBtn extends StatelessWidget {
  final String label;
  final Color color;
  final bool outlined;
  final VoidCallback? onTap;

  const _BottomBtn({
    required this.label,
    required this.color,
    this.outlined = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (outlined) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            side: BorderSide(color: color),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    }
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

bool _hasAssignedCourier(ActiveOrder order) {
  final name = order.assignedCourierName?.trim() ?? '';
  final phone = order.courierPhone?.trim() ?? '';
  return name.isNotEmpty || phone.isNotEmpty;
}

class _MerchantCourierContactButtons extends StatelessWidget {
  final ActiveOrder order;

  const _MerchantCourierContactButtons({required this.order});

  String get _courierLabel {
    final name = order.assignedCourierName?.trim() ?? '';
    return name.isNotEmpty ? name : 'مندوب التوصيل';
  }

  String get _courierPhone => order.courierPhone?.trim() ?? '';

  @override
  Widget build(BuildContext context) {
    final phone = _courierPhone;
    return Row(
      children: [
        Expanded(
          child: InternalChatButton.order(
            orderId: order.id,
            otherPartyName: _courierLabel,
            receiverPhone: phone.isNotEmpty ? phone : null,
            label: 'مراسلة المندوب',
            expanded: true,
          ),
        ),
        if (phone.isNotEmpty) ...[
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => AppHelpers.makePhoneCall(phone),
              icon: const Icon(Icons.call, size: 16),
              label: const Text(
                'اتصال',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
