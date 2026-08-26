import type { AdminOpsOrder } from '../../admin-types';

export function resolveAdminOrderItemsSubtotal(order: AdminOpsOrder): number {
  const subtotal = Number(order.itemsSubtotalIqd ?? 0);
  if (subtotal > 0) return subtotal;
  return Number(order.price ?? 0);
}

export function resolveAdminOrderDeliveryFee(order: AdminOpsOrder): number {
  const fromField = Number(order.deliveryFeeIqd ?? 0);
  if (Number.isFinite(fromField) && fromField > 0) return fromField;

  const note = `${String(order.noteAr ?? '')}\n${String(order.noteEn ?? '')}`;
  const match = note.match(/(?:رسوم التوصيل|Delivery fee)\s*:\s*(\d+)/i);
  return match ? Number.parseInt(match[1], 10) || 0 : 0;
}

export function orderRequiresDelivery(order: AdminOpsOrder): boolean {
  return order.requiresDelivery !== false;
}
