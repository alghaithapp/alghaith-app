import '../../models/app_models.dart';

int orderLineItemsSubtotal(
  List<OrderLineItem> items, {
  bool onlyAvailable = false,
}) {
  return items
      .where((item) => !onlyAvailable || item.isAvailable)
      .fold(0, (sum, item) => sum + item.price * item.quantity);
}

int orderAvailableItemsCount(List<OrderLineItem> items) {
  return items
      .where((item) => item.isAvailable)
      .fold(0, (sum, item) => sum + item.quantity);
}

String orderAvailableItemsLabelAr(List<OrderLineItem> items) {
  return items
      .where((item) => item.isAvailable)
      .map((item) => item.nameAr)
      .join(' ، ');
}

String orderAvailableItemsLabelEn(List<OrderLineItem> items) {
  return items
      .where((item) => item.isAvailable)
      .map((item) => item.nameEn)
      .join(', ');
}

int resolveOrderItemsSubtotal(ActiveOrder order) {
  return order.itemsSubtotalIqd ?? orderLineItemsSubtotal(order.lineItems);
}

int resolveOrderDeliveryFee(ActiveOrder order) {
  final fromField = order.deliveryFeeIqd;
  if (fromField != null && fromField > 0) return fromField;

  final arMatch =
      RegExp(r'رسوم التوصيل:\s*(\d+)').firstMatch(order.noteAr);
  if (arMatch != null) {
    return int.tryParse(arMatch.group(1) ?? '') ?? 0;
  }
  final enMatch =
      RegExp(r'Delivery fee:\s*(\d+)', caseSensitive: false)
          .firstMatch(order.noteEn);
  if (enMatch != null) {
    return int.tryParse(enMatch.group(1) ?? '') ?? 0;
  }
  return fromField ?? 0;
}

/// مبلغ المنتجات للتحصيل (بدون أجور التوصيل).
int resolveOrderItemsCollectAmount(ActiveOrder order) {
  final subtotal = resolveOrderItemsSubtotal(order);
  if (subtotal > 0) return subtotal;
  return order.price;
}

/// إجمالي ما يُحصَّل من الزبون = منتجات + توصيل − خصم.
int resolveOrderCodCollectAmount(ActiveOrder order) {
  final items = resolveOrderItemsCollectAmount(order);
  final delivery = resolveOrderDeliveryFee(order);
  final promo = resolveOrderPromoDiscount(order).clamp(0, items);
  return items + delivery - promo;
}

int resolveOrderPromoDiscount(ActiveOrder order) {
  return order.promoDiscountIqd ?? 0;
}

int computeAdjustedOrderTotal(
  ActiveOrder order,
  List<OrderLineItem> lineItems,
) {
  final subtotal = orderLineItemsSubtotal(lineItems, onlyAvailable: true);
  final delivery = resolveOrderDeliveryFee(order);
  final promo = resolveOrderPromoDiscount(order).clamp(0, subtotal);
  return subtotal + delivery - promo;
}

List<String> unavailableItemNamesAr(List<OrderLineItem> items) {
  return items
      .where((item) => !item.isAvailable)
      .map((item) => item.nameAr)
      .toList();
}

List<String> unavailableItemNamesEn(List<OrderLineItem> items) {
  return items
      .where((item) => !item.isAvailable)
      .map((item) => item.nameEn)
      .toList();
}

bool orderHasUnavailableItems(List<OrderLineItem> items) {
  return items.any((item) => !item.isAvailable);
}

bool isCustomerRejectedAdjustment(ActiveOrder order) {
  return order.noteAr.contains('رفض الزبون الطلب المعدّل') ||
      order.noteEn.contains('Customer rejected adjusted order');
}

bool isCustomerApprovedAdjustment(ActiveOrder order) {
  return order.noteAr.contains('وافق الزبون على الطلب المعدّل') ||
      order.noteEn.contains('Customer approved adjusted order');
}
