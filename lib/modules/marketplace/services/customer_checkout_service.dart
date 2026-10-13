import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/checkout/cart_promo.dart';
import '../../../core/orders/order_adjustment.dart';
import '../../../models/app_models.dart';
import '../../../modules/notifications/services/notification_hub.dart';
import '../../../providers/app_cart_state.dart';
import '../../../providers/app_customer_orders_state.dart';
import '../../../services/supabase_service.dart';
import 'customer_service.dart';

/// سلة الزبون وطلباته — منفصلة عن [AppProvider].
class CustomerCheckoutService extends ChangeNotifier {
  static const Duration pendingApprovalTimeout = Duration(minutes: 20);

  final AppCartState cartState = AppCartState();
  final AppCustomerOrdersState ordersState = AppCustomerOrdersState();

  String? Function()? _authPhoneResolver;
  CustomerService Function()? _customerResolver;
  NotificationHub Function()? _notificationHubResolver;

  void bindAuthPhone(String? Function() resolver) {
    _authPhoneResolver = resolver;
  }

  void bindCustomer(CustomerService Function() resolver) {
    _customerResolver = resolver;
  }

  void bindNotificationHub(NotificationHub Function() resolver) {
    _notificationHubResolver = resolver;
  }

  String? get _authPhone {
    final phone = _authPhoneResolver?.call()?.trim();
    if (phone == null || phone.isEmpty) return null;
    return phone;
  }

  CustomerService? get _customer => _customerResolver?.call();

  NotificationHub? get _notificationHub => _notificationHubResolver?.call();

  List<CartItem> get cart => cartState.cart;
  List<ActiveOrder> get orders => ordersState.orders;
  int get customerActiveOrdersCount => ordersState.activeCount;

  static const _courierRatedOrdersKey = 'customer_courier_rated_orders_v1';
  final Set<String> _courierRatedOrderIds = {};
  bool _courierRatedLoaded = false;
  List<String> get addresses => List<String>.unmodifiable(ordersState.addresses);

  String get selectedCategory => cartState.selectedCategory;
  String? get activeSubCategory => cartState.activeSubCategory;

  int get cartTotal => cartState.total;
  CartPromoDefinition? get appliedCartPromo => cartState.appliedPromo;
  int get cartPromoDiscountIqd => cartState.promoDiscountIqd;
  int get cartPayableTotal => cartState.payableTotal;
  int get cartCount => cartState.count;
  bool get cartHasMultipleMerchants => cartState.hasMultipleMerchants;
  String? get lastCartBlockReason => cartState.lastBlockReason;

  void setCategory(String category) {
    cartState.selectedCategory = category;
    if (category != 'all') {
      cartState.activeSubCategory = null;
    }
    notifyListeners();
  }

  void resetHomeCategory() {
    cartState.resetHome();
    notifyListeners();
  }

  bool addToCart(ListItem item, {bool fromStoreListing = false}) {
    if (!cartState.canAddItem(item, fromStoreListing: fromStoreListing)) {
      notifyListeners();
      return false;
    }
    cartState.addItem(item);
    notifyListeners();
    return true;
  }

  bool addStoreProductToCart(
    Map<String, dynamic> product,
    Map<String, dynamic> profile,
  ) {
    final customer = _customer;
    if (customer == null) return false;
    return addToCart(
      customer.listItemFromStoreProduct(product, profile),
      fromStoreListing: true,
    );
  }

  bool incrementCartItem(String id) {
    final ok = cartState.incrementItem(id);
    notifyListeners();
    return ok;
  }

  void decrementCartItem(String id) {
    cartState.decrementItem(id);
    notifyListeners();
  }

  void removeFromCart(String id) {
    cartState.removeItem(id);
    notifyListeners();
  }

  void clearCart() {
    if (cartState.cart.isEmpty) return;
    cartState.clear();
    notifyListeners();
  }

  bool reorderFromPreviousOrder(ActiveOrder order) {
    return reorderFromPreviousOrderWithGuard(
      order,
      hasActiveOrderForMerchant: hasActiveOrderForMerchant,
    );
  }

  bool reorderFromPreviousOrderWithGuard(
    ActiveOrder order, {
    required bool Function(String merchantPhone) hasActiveOrderForMerchant,
  }) {
    final merchantPhone = order.merchantPhone?.trim();
    if (merchantPhone == null || merchantPhone.isEmpty || order.lineItems.isEmpty) {
      return false;
    }
    if (hasActiveOrderForMerchant(merchantPhone)) return false;
    final c = cartState.cart;
    if (c.isNotEmpty) {
      final existingMerchant = c.first.merchantPhone?.trim();
      if (existingMerchant != null &&
          existingMerchant.isNotEmpty &&
          existingMerchant != merchantPhone) {
        return false;
      }
    }
    final category = order.isRestaurantOrder ? 'restaurant' : 'product';
    for (var i = 0; i < order.lineItems.length; i++) {
      final line = order.lineItems[i];
      c.add(CartItem(
        id: 'reorder-${order.id}-$i',
        nameAr: line.nameAr,
        nameEn: line.nameEn,
        price: line.price,
        count: line.quantity,
        image: line.image ?? '',
        category: category,
        originalCategory: category,
        merchantPhone: order.merchantPhone,
        merchantStoreName: order.merchantStoreName,
        merchantLatitude: order.merchantLatitude,
        merchantLongitude: order.merchantLongitude,
      ));
    }
    notifyListeners();
    return true;
  }

  Future<CartPromoApplyResult> applyCartPromoCode(String code) async {
    final normalized = code.trim();
    if (normalized.isEmpty) {
      return const CartPromoApplyResult(
        success: false,
        messageAr: 'يرجى إدخال كود الخصم.',
      );
    }
    if (!SupabaseService.isConfigured) {
      return const CartPromoApplyResult(
        success: false,
        messageAr: 'الخدمة غير متاحة حالياً.',
      );
    }
    try {
      final row = await SupabaseService.validatePromoCode(
        code: normalized,
        subtotalIqd: cartTotal,
      );
      final valid = row['valid'] == true;
      if (!valid) {
        return CartPromoApplyResult(
          success: false,
          messageAr:
              row['messageAr']?.toString() ?? 'كود الخصم غير صحيح أو منتهي.',
        );
      }
      final promo = CartPromoDefinition.fromMap(row);
      cartState.appliedPromo = promo;
      final discount = promo.discountForSubtotal(cartTotal);
      _notificationHub?.onPromoApplied(promo.code, discount);
      notifyListeners();
      return CartPromoApplyResult(
        success: true,
        messageAr: 'تم تطبيق ${promo.labelAr} بنجاح.',
        promo: promo,
        discountAmountIqd: discount,
      );
    } catch (error) {
      debugPrint('PROMO_VALIDATE_ERROR: $error');
      return const CartPromoApplyResult(
        success: false,
        messageAr: 'تعذر التحقق من كود الخصم. حاول مجدداً.',
      );
    }
  }

  void clearCartPromo() {
    if (cartState.appliedPromo == null) return;
    cartState.clearPromo();
    notifyListeners();
  }

  Future<void> addAddress(String address) async {
    final value = address.trim();
    if (!ordersState.addAddress(value)) return;
    notifyListeners();
    final phone = _authPhone;
    if (phone != null) {
      try {
        await SupabaseService.saveCustomerAddress(phone, value, sortOrder: 0);
      } catch (error) {
        debugPrint('DB_ERROR: Failed to save address: $error');
      }
    }
  }

  /// استبدال قائمة العناوين من السيرفر/النسخة المحلية دون حذفها من DB.
  void replaceAddresses(List<String> addresses) {
    ordersState.replaceAddresses(addresses);
    notifyListeners();
  }

  Future<void> removeAddress(int index) async {
    final removed = ordersState.removeAddressAt(index);
    if (removed == null) return;
    notifyListeners();
    final phone = _authPhone;
    if (phone != null) {
      try {
        await SupabaseService.deleteCustomerAddress(phone, removed);
      } catch (error) {
        debugPrint('DB_ERROR: Failed to delete address: $error');
      }
    }
  }

  static const Duration _ordersMinRefreshInterval = Duration(seconds: 20);

  Future<void> refreshOrders({bool force = false}) async {
    final phone = _authPhone;
    if (phone == null || !SupabaseService.isConfigured) return;
    if (!force &&
        ordersState.lastFetch != null &&
        DateTime.now().difference(ordersState.lastFetch!) <
            _ordersMinRefreshInterval) {
      return;
    }
    try {
      ordersState.orders = await SupabaseService.loadCustomerOrders(phone);
      ordersState.lastFetch = DateTime.now();
      notifyListeners();
    } catch (error) {
      debugPrint('CUSTOMER_ORDERS_LOAD_ERROR: $error');
    }
  }

  void setOrders(List<ActiveOrder> orders, {DateTime? lastFetch}) {
    ordersState.orders = orders;
    ordersState.lastFetch = lastFetch;
    notifyListeners();
  }

  void prependOrders(Iterable<ActiveOrder> newOrders) {
    ordersState.prependOrders(newOrders);
    notifyListeners();
  }

  void replaceOrderAt(int index, ActiveOrder order) {
    if (index < 0 || index >= ordersState.orders.length) return;
    ordersState.orders[index] = order;
    notifyListeners();
  }

  int? orderIndex(String orderId) => ordersState.indexOf(orderId);

  bool hasActiveOrderForMerchant(String merchantPhone) {
    return ordersState.orders.any((order) {
      final sameMerchant =
          _trimmedOrNull(order.merchantPhone) == _trimmedOrNull(merchantPhone);
      if (!sameMerchant) return false;
      if (order.statusKey == 'pending') {
        final createdAt = parseOrderCreatedAt(order);
        if (createdAt != null &&
            DateTime.now().difference(createdAt) >= pendingApprovalTimeout) {
          return false;
        }
      }
      return order.statusKey != 'completed' &&
          order.statusKey != 'cancelled' &&
          order.statusKey != 'rejected';
    });
  }

  bool requestOrderCancellation(String orderId, {String? reason}) {
    final index = ordersState.indexOf(orderId);
    if (index == null) return false;
    final order = ordersState.orders[index];
    if (order.statusKey == 'completed' ||
        order.statusKey == 'cancelled' ||
        order.statusKey == 'rejected' ||
        order.statusKey == 'return_pending') {
      return false;
    }
    final cleanedReason = (reason ?? '').trim();
    // الحد الأدنى 3 أحرف (يطابق حوار الإلغاء والتكسي) — لا يشترط 3 كلمات
    // حتى تعمل الخيارات القصيرة مثل «طلبت بالخطأ».
    if (cleanedReason.length < 3) return false;

    final goodsWithCourier = order.statusKey == 'delivering' &&
        (order.deliveryStatusKey == 'picked_up' ||
            order.deliveryStatusKey == 'on_way');
    if (goodsWithCourier) {
      final updated = order.copyWith(
        statusKey: 'return_pending',
        statusAr: 'بانتظار إرجاع الطلب للمتجر',
        statusEn: 'Awaiting return to store',
        deliveryStatusKey: 'returning',
        deliveryStatusAr: 'إرجاع للمتجر بسبب إلغاء الزبون',
        deliveryStatusEn: 'Returning to merchant after customer cancel',
        noteAr: 'ألغى الزبون الطلب أثناء التوصيل. السبب: $cleanedReason',
        noteEn:
            'Customer cancelled during delivery. Reason: $cleanedReason',
      );
      ordersState.orders[index] = updated;
      notifyListeners();
      unawaited(_persistOrder(updated));
      return true;
    }

    updateOrderStatus(
      orderId,
      'cancelled',
      'ملغي من الزبون',
      'Cancelled by customer',
      noteAr: 'ألغى الزبون الطلب. السبب: $cleanedReason',
      noteEn: 'Cancelled by customer. Reason: $cleanedReason',
    );
    return true;
  }

  void updateOrderStatus(
    String orderId,
    String newStatusKey,
    String statusAr,
    String statusEn, {
    String? noteAr,
    String? noteEn,
  }) {
    final index = ordersState.indexOf(orderId);
    if (index == null) return;
    final order = ordersState.orders[index];
    final nowIso = DateTime.now().toIso8601String();
    final updated = ActiveOrder(
      id: order.id,
      orderNumber: order.orderNumber,
      dateAr: order.dateAr,
      dateEn: order.dateEn,
      customerNameAr: order.customerNameAr,
      customerNameEn: order.customerNameEn,
      customerPhone: order.customerPhone,
      addressAr: order.addressAr,
      addressEn: order.addressEn,
      noteAr: noteAr ?? order.noteAr,
      noteEn: noteEn ?? order.noteEn,
      paymentMethodAr: order.paymentMethodAr,
      paymentMethodEn: order.paymentMethodEn,
      statusKey: newStatusKey,
      statusAr: statusAr,
      statusEn: statusEn,
      price: order.price,
      itemsCount: order.itemsCount,
      itemsNameAr: order.itemsNameAr,
      itemsNameEn: order.itemsNameEn,
      lineItems: order.lineItems,
      image: order.image,
      iconName: order.iconName,
      deliveryStatusKey: order.deliveryStatusKey,
      deliveryStatusAr: order.deliveryStatusAr,
      deliveryStatusEn: order.deliveryStatusEn,
      assignedCourierName: order.assignedCourierName,
      isRestaurantOrder: order.isRestaurantOrder,
      merchantPhone: order.merchantPhone,
      merchantStoreName: order.merchantStoreName,
      merchantLatitude: order.merchantLatitude,
      merchantLongitude: order.merchantLongitude,
      requiresDelivery: order.requiresDelivery,
      codConfirmed: order.codConfirmed,
      deliveredAt: order.deliveredAt,
      estimatedArrivalMinutes: order.estimatedArrivalMinutes,
      estimatedArrivalAt: order.estimatedArrivalAt,
      courierPhone: order.courierPhone,
      customerLatitude: order.customerLatitude,
      customerLongitude: order.customerLongitude,
      createdAt: order.createdAt,
      merchantReadAt: order.merchantReadAt,
      merchantDecisionAt:
          newStatusKey == 'cancelled' ? nowIso : order.merchantDecisionAt,
      isPriceLocked: order.isPriceLocked,
    );
    ordersState.orders[index] = updated;
    notifyListeners();
    unawaited(_persistOrder(updated));
  }

  Future<bool> respondToOrderAdjustment(
    String orderId, {
    required bool approve,
  }) async {
    final index = ordersState.indexOf(orderId);
    if (index == null) return false;
    final order = ordersState.orders[index];
    if (order.statusKey != 'adjustment_pending') return false;

    if (approve) {
      final availableItems =
          order.lineItems.where((item) => item.isAvailable).toList();
      final updated = order.copyWith(
        statusKey: 'accepted',
        statusAr: 'تمت الموافقة',
        statusEn: 'Approved',
        lineItems: availableItems,
        itemsCount: orderAvailableItemsCount(availableItems),
        itemsNameAr: orderAvailableItemsLabelAr(availableItems),
        itemsNameEn: orderAvailableItemsLabelEn(availableItems),
        isPriceLocked: true,
        noteAr: 'وافق الزبون على الطلب المعدّل.',
        noteEn: 'Customer approved adjusted order.',
      );
      ordersState.orders[index] = updated;
      _notificationHub?.onOrderAdjustmentAccepted(updated);
      notifyListeners();
      try {
        await _persistOrder(updated);
      } catch (error) {
        debugPrint('ACCEPT_ORDER_ADJUSTMENT_ERROR: $error');
        return false;
      }
      return true;
    }

    final updated = order.copyWith(
      statusKey: 'cancelled',
      statusAr: 'ملغي من الزبون',
      statusEn: 'Cancelled by customer',
      noteAr: 'رفض الزبون الطلب المعدّل.',
      noteEn: 'Customer rejected adjusted order.',
    );
    ordersState.orders[index] = updated;
    _notificationHub?.onOrderAdjustmentRejected(updated);
    notifyListeners();
    try {
      await _persistOrder(updated);
    } catch (error) {
      debugPrint('REJECT_ORDER_ADJUSTMENT_ERROR: $error');
      return false;
    }
    return true;
  }

  Future<void> submitMerchantReview({
    required String orderId,
    required int stars,
    String? comment,
  }) async {
    final index = ordersState.indexOf(orderId);
    if (index == null) return;
    final order = ordersState.orders[index];
    final merchantPhone = _trimmedOrNull(order.merchantPhone);
    if (merchantPhone == null) return;

    final customer = _customer;
    final customerPhone =
        _authPhone ?? _trimmedOrNull(customer?.customerPhone) ?? '';
    if (customerPhone.isEmpty) return;

    await SupabaseService.submitMerchantReview(
      merchantPhone: merchantPhone,
      customerPhone: customerPhone,
      customerName: customer != null && customer.customerName.isNotEmpty
          ? customer.customerName
          : 'زبون الغيث',
      orderId: orderId,
      stars: stars,
      comment: comment,
    );

    final updated = order.copyWith(isRated: true);
    ordersState.orders[index] = updated;
    await _persistOrder(updated);
    notifyListeners();
  }

  Future<void> _ensureCourierRatedLoaded() async {
    if (_courierRatedLoaded) return;
    _courierRatedLoaded = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_courierRatedOrdersKey) ?? const [];
    _courierRatedOrderIds
      ..clear()
      ..addAll(raw.map((e) => e.trim()).where((e) => e.isNotEmpty));
  }

  bool isCourierRated(String orderId) {
    final id = orderId.trim();
    if (id.isEmpty) return false;
    return _courierRatedOrderIds.contains(id);
  }

  Future<bool> submitCourierReview({
    required String orderId,
    required String courierPhone,
    required int stars,
    String? comment,
  }) async {
    final id = orderId.trim();
    final phone = courierPhone.trim();
    if (id.isEmpty || phone.isEmpty) return false;

    await _ensureCourierRatedLoaded();
    await SupabaseService.rateCourier(
      courierPhone: phone,
      stars: stars,
      comment: comment,
    );

    _courierRatedOrderIds.add(id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _courierRatedOrdersKey,
      _courierRatedOrderIds.toList(),
    );
    notifyListeners();
    return true;
  }

  Future<int> checkout({
    int deliveryFeeIqd = 0,
    Map<String, int>? merchantDeliveryFees,
    String? orderNotes,
  }) async {
    if (cartState.cart.isEmpty) return 0;

    final phone = _authPhone;
    if (phone == null) {
      throw StateError(
        'انتهت جلسة تسجيل الدخول. يرجى تسجيل الدخول مرة أخرى قبل إتمام الطلب.',
      );
    }

    final customer = _customer;
    if (customer == null) {
      throw StateError('بيانات الزبون غير متاحة.');
    }

    for (final item in cartState.cart) {
      final blocked = cartState.ordersBlockedReasonForCartItem(item);
      if (blocked != null) {
        throw StateError(blocked);
      }
    }

    if (cartState.appliedPromo != null && cartPromoDiscountIqd <= 0) {
      throw StateError('كود الخصم لم يعد ينطبق على السلة الحالية.');
    }

    final grouped = <String, List<CartItem>>{};
    for (final item in cartState.cart) {
      final key = _trimmedOrNull(item.merchantPhone) ?? 'unknown';
      grouped.putIfAbsent(key, () => []).add(item);
    }

    final trimmedNotes = orderNotes?.trim() ?? '';
    final createdOrders = <ActiveOrder>[];

    for (final entry in grouped.entries) {
      final groupItems = entry.value;
      if (groupItems.isEmpty) continue;

      final subtotal =
          groupItems.fold(0, (sum, item) => sum + (item.price * item.count));
      final merchantPhone = entry.key == 'unknown' ? null : entry.key;
      if (merchantPhone == null) continue;
      if (hasActiveOrderForMerchant(merchantPhone)) continue;

      final now = DateTime.now();
      final orderId = _generateUuid();

      final newOrder = ActiveOrder(
        id: orderId,
        orderNumber:
            '#${(now.millisecondsSinceEpoch % 1000000).toString().padLeft(6, '0')}',
        dateAr: 'الآن',
        dateEn: 'Just now',
        customerNameAr: customer.customerName.isNotEmpty
            ? customer.customerName
            : 'زبون الغيث',
        customerNameEn: customer.customerName.isNotEmpty
            ? customer.customerName
            : 'Al-Ghaith Customer',
        customerPhone: phone,
        addressAr: customer.customerAddress.isNotEmpty
            ? customer.customerAddress
            : 'لم يتم تحديد الموقع',
        addressEn: customer.customerAddress.isNotEmpty
            ? customer.customerAddress
            : 'Location not set',
        noteAr: trimmedNotes,
        noteEn: trimmedNotes,
        paymentMethodAr: 'نقداً عند الاستلام',
        paymentMethodEn: 'Cash on Delivery',
        statusKey: 'pending',
        statusAr: 'بانتظار الموافقة',
        statusEn: 'Pending Approval',
        price: subtotal,
        itemsCount: groupItems.length,
        itemsNameAr: groupItems.map((e) {
          final option = e.optionAr?.trim();
          return (option != null && option.isNotEmpty)
              ? '${e.nameAr} ($option)'
              : e.nameAr;
        }).join(' ، '),
        itemsNameEn: groupItems.map((e) {
          final option = e.optionEn?.trim();
          return (option != null && option.isNotEmpty)
              ? '${e.nameEn} ($option)'
              : e.nameEn;
        }).join(', '),
        lineItems: groupItems.map((item) {
          final optionAr = item.optionAr?.trim();
          final optionEn = item.optionEn?.trim();
          final sub = item.subCategory?.trim();
          final posDept = (sub == 'home_goods')
              ? 'household'
              : (sub == 'grocery' || sub == 'food_items')
                  ? 'grocery'
                  : null;
          return OrderLineItem(
            productId: item.id,
            nameAr: (optionAr != null && optionAr.isNotEmpty)
                ? '${item.nameAr} ($optionAr)'
                : item.nameAr,
            nameEn: (optionEn != null && optionEn.isNotEmpty)
                ? '${item.nameEn} ($optionEn)'
                : item.nameEn,
            quantity: item.count,
            price: item.price,
            image: item.image,
            subCategory: sub,
            posDepartment: posDept,
          );
        }).toList(),
        isRestaurantOrder:
            groupItems.any((item) => item.category == 'restaurant'),
        requiresDelivery: true,
        codConfirmed: false,
        customerLatitude: customer.customerLatitude,
        customerLongitude: customer.customerLongitude,
        merchantPhone: merchantPhone,
        merchantStoreName: groupItems.first.merchantStoreName,
        merchantLatitude: groupItems.first.merchantLatitude,
        merchantLongitude: groupItems.first.merchantLongitude,
        createdAt: now.toIso8601String(),
        isPriceLocked: false,
        itemsSubtotalIqd: subtotal,
        deliveryFeeIqd: merchantDeliveryFees?[merchantPhone] ?? deliveryFeeIqd,
        promoDiscountIqd: 0,
        originalPrice: subtotal,
      );

      try {
        await SupabaseService.saveCustomerOrder(phone, newOrder);
        createdOrders.add(newOrder);
      } catch (error) {
        debugPrint('CHECKOUT_SAVE_ERROR (${newOrder.id}): $error');
      }
    }

    if (createdOrders.isNotEmpty) {
      ordersState.prependOrders(createdOrders.reversed);
      cartState.clear();
      _notificationHub?.onCheckoutSuccess(createdOrders);
      notifyListeners();
    }

    return createdOrders.length;
  }

  String displayOrderNumber(ActiveOrder order) {
    final raw = order.orderNumber.trim();
    if (raw.isNotEmpty && raw.length <= 14) return raw;
    final idSeed = order.id.split('-').first;
    final seed = int.tryParse(idSeed);
    if (seed != null) {
      return '#${(seed % 1000000).toString().padLeft(6, '0')}';
    }
    final hexSeed = int.tryParse(idSeed, radix: 16);
    if (hexSeed != null) {
      return '#${(hexSeed % 1000000).toString().padLeft(6, '0')}';
    }
    final tail = order.id.replaceAll('-', '');
    if (tail.length >= 6) return '#${tail.substring(tail.length - 6)}';
    return raw.isNotEmpty ? raw : '#${order.id.substring(0, 8)}';
  }

  String orderElapsedLabelAr(ActiveOrder order) {
    final createdAt = parseOrderCreatedAt(order);
    if (createdAt == null) return 'الوقت غير متاح';
    final diff = DateTime.now().difference(createdAt);
    if (diff.inMinutes < 1) return 'منذ أقل من دقيقة';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return 'منذ ${diff.inDays} يوم';
  }

  DateTime? parseOrderCreatedAt(ActiveOrder order) {
    final raw = order.createdAt?.trim();
    if (raw != null && raw.isNotEmpty) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed.toLocal();
    }
    final idPrefix = order.id.split('-').first;
    final ts = int.tryParse(idPrefix);
    if (ts == null || ts < 1000000000000) return null;
    return DateTime.fromMillisecondsSinceEpoch(ts).toLocal();
  }

  int? pendingApprovalRemainingSeconds(ActiveOrder order) {
    if (order.statusKey != 'pending') return null;
    final createdAt = parseOrderCreatedAt(order);
    if (createdAt == null) return null;
    final elapsed = DateTime.now().difference(createdAt).inSeconds;
    final remaining = pendingApprovalTimeout.inSeconds - elapsed;
    return remaining > 0 ? remaining : 0;
  }

  String? pendingApprovalRemainingLabelAr(ActiveOrder order) {
    final remaining = pendingApprovalRemainingSeconds(order);
    if (remaining == null) return null;
    final minutes = (remaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (remaining % 60).toString().padLeft(2, '0');
    return 'المهلة المتبقية: $minutes:$seconds';
  }

  void tickNotificationTimers() {
    final hub = _notificationHub;
    if (hub == null) return;

    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final c = cartState.cart;

    if (c.isNotEmpty && cartState.lastActivityMs > 0) {
      const abandoned = Duration(minutes: 30);
      if (nowMs - cartState.lastActivityMs >= abandoned.inMilliseconds &&
          !cartState.timerEmitted.contains('cart_abandoned')) {
        cartState.timerEmitted.add('cart_abandoned');
        hub.onAbandonedCart(cartCount);
      }
    }

    for (final order in ordersState.orders) {
      final id = order.id;
      if (order.statusKey == 'delivering' ||
          order.deliveryStatusKey == 'on_way') {
        if (!cartState.timerEmitted.contains('delay:$id')) {
          final eta = order.estimatedArrivalAt;
          if (eta != null && eta.isNotEmpty) {
            final parsed = DateTime.tryParse(eta);
            if (parsed != null && now.isAfter(parsed)) {
              cartState.timerEmitted.add('delay:$id');
              hub.onDeliveryDelay(order);
            }
          }
        }
      }
      if (order.requiresDelivery &&
          !order.codConfirmed &&
          (order.statusKey == 'delivering' ||
              order.deliveryStatusKey == 'on_way' ||
              order.deliveryStatusKey == 'picked_up')) {
        final key = 'cod:$id';
        if (!cartState.timerEmitted.contains(key)) {
          cartState.timerEmitted.add(key);
          hub.onCustomerCodReminder(order);
        }
      }
    }
  }

  String statusArFromKey(String statusKey) {
    switch (statusKey) {
      case 'pending':
        return 'بانتظار الموافقة';
      case 'accepted':
        return 'تمت الموافقة';
      case 'completed':
        return 'مكتمل';
      case 'cancelled':
        return 'ملغي';
      case 'cancel_requested':
        return 'طلب إلغاء بانتظار موافقة الإدارة';
      case 'adjustment_pending':
        return 'بانتظار موافقة الزبون على التعديل';
      default:
        return statusKey;
    }
  }

  String statusEnFromKey(String statusKey) {
    switch (statusKey) {
      case 'pending':
        return 'Pending Approval';
      case 'accepted':
        return 'Approved';
      case 'completed':
        return 'Completed';
      case 'cancelled':
        return 'Cancelled';
      case 'cancel_requested':
        return 'Cancellation Requested';
      case 'adjustment_pending':
        return 'Awaiting customer approval';
      default:
        return statusKey;
    }
  }

  void reset() {
    cartState.reset();
    ordersState.reset();
    notifyListeners();
  }

  Future<void> _persistOrder(ActiveOrder order) async {
    final phone = _authPhone;
    if (phone == null) return;
    await SupabaseService.saveCustomerOrder(phone, order);
  }

  String? _trimmedOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  String _generateUuid() {
    final rng = math.Random.secure();
    const hex = '0123456789abcdef';
    String seg(int len) =>
        List.generate(len, (_) => hex[rng.nextInt(16)]).join();
    return '${seg(8)}-${seg(4)}-4${seg(3)}-${hex[8 + rng.nextInt(4)]}${seg(3)}-${seg(12)}';
  }
}
