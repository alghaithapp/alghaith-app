import React from 'react';
import {
  adminCancelOrder,
  adminConfirmOrderReturn,
  adminDisputeOrder,
  adminReassignCourier,
  adminUpdateOrderStatus,
} from '../../../admin-api';
import type { AdminOpsOrder } from '../../../admin-types';
import { SupportChatButton } from '../../components/SupportChatButton';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { formatAdminDateTime, formatAdminMoney } from '../../utils/formatNumbers';
import {
  orderRequiresDelivery,
  resolveAdminOrderDeliveryFee,
  resolveAdminOrderItemsSubtotal,
} from '../../utils/orderMoney';
import { googleMapsDirUrl } from '../../utils/googleMaps';
import { OrderCourierCell } from './OrderCourierCell';

export function orderCustomerWhatsAppMessage(order: AdminOpsOrder): string | undefined {
  const ref = order.orderNumber || order.id;
  if (!ref) return undefined;
  return `السلام عليكم، بخصوص طلبكم رقم ${ref}.`;
}

export function orderMerchantWhatsAppMessage(order: AdminOpsOrder): string | undefined {
  const ref = order.orderNumber || order.id;
  const items = String(order.itemsNameAr || order.itemsNameEn || '').trim();
  if (!ref) return undefined;
  return `السلام عليكم، لديكم طلب جديد رقم ${ref}${items ? `: ${items}` : ''}. يرجى تجهيزه.`;
}

type OrderOpsSharedProps = {
  order: AdminOpsOrder;
  canOperate: boolean;
  busy: boolean;
  token: string;
  onAssign: (order: AdminOpsOrder) => void;
  runAction: (orderId: string, action: () => Promise<unknown>) => void;
  statusBadge: (statusKey?: string, statusAr?: string) => React.ReactNode;
  deliveryBadge: (key?: string, ar?: string) => React.ReactNode;
};

export function OrderContactCell({ order }: { order: AdminOpsOrder }) {
  return (
    <div className="adm-orders-contact-stack">
      <SupportChatButton
        phone={order.customerPhone}
        displayName={order.customerNameAr}
        orderRef={order.orderNumber || order.id}
        label="محادثة"
        title="محادثة في التطبيق"
      />
      <WhatsAppButton
        phone={order.customerPhone}
        role="customer"
        displayName={order.customerNameAr}
        label="واتساب"
        message={orderCustomerWhatsAppMessage(order)}
      />
    </div>
  );
}

export function OrderMoneyCell({ order }: { order: AdminOpsOrder }) {
  const itemsSubtotal = resolveAdminOrderItemsSubtotal(order);
  const deliveryFee = resolveAdminOrderDeliveryFee(order);
  const requiresDelivery = orderRequiresDelivery(order);
  const showDelivery = requiresDelivery && deliveryFee > 0;
  const showMissingDelivery = requiresDelivery && deliveryFee <= 0;
  const orderTotal = itemsSubtotal + (showDelivery ? deliveryFee : 0);

  return (
    <div className="adm-orders-money">
      {showDelivery ? (
        <>
          <div className="adm-orders-money-sub">منتجات {formatAdminMoney(itemsSubtotal)}</div>
          <div className="adm-orders-money-sub">توصيل {formatAdminMoney(deliveryFee)}</div>
          <div className="adm-orders-money-total">{formatAdminMoney(orderTotal)}</div>
        </>
      ) : (
        <>
          <div className="adm-orders-money-total">{formatAdminMoney(itemsSubtotal)}</div>
          {showMissingDelivery ? (
            <div className="adm-orders-money-sub adm-orders-money-sub--muted">توصيل: —</div>
          ) : null}
        </>
      )}
    </div>
  );
}

function formatOrderLineLabel(item: {
  nameAr?: string;
  nameEn?: string;
  quantity?: number;
  price?: number;
}): string {
  const name = String(item.nameAr || item.nameEn || 'صنف').trim() || 'صنف';
  const qty = Number(item.quantity) > 0 ? Number(item.quantity) : 1;
  const price = Number(item.price) || 0;
  if (price > 0) {
    return `${name} × ${qty} — ${formatAdminMoney(price * qty)}`;
  }
  return `${name} × ${qty}`;
}

export function OrderItemsCell({ order }: { order: AdminOpsOrder }) {
  const lines = Array.isArray(order.lineItems) ? order.lineItems : [];
  const summary = String(order.itemsNameAr || order.itemsNameEn || '').trim();

  if (lines.length === 0 && !summary) {
    return <span className="adm-orders-cell-meta">لا توجد أصناف مسجّلة</span>;
  }

  if (lines.length > 0) {
    return (
      <ul className="adm-orders-items">
        {lines.map((item, index) => (
          <li key={`${item.productId || item.nameAr || 'item'}-${index}`}>
            {formatOrderLineLabel(item)}
          </li>
        ))}
      </ul>
    );
  }

  return (
    <div className="adm-orders-items-summary">
      {summary}
      {order.itemsCount ? (
        <div className="adm-orders-cell-meta">{order.itemsCount} صنف</div>
      ) : null}
    </div>
  );
}

function OrderRouteButton({ order }: { order: AdminOpsOrder }) {
  const href = googleMapsDirUrl({
    originLat: order.merchantLatitude,
    originLng: order.merchantLongitude,
    originQuery: order.merchantStoreName || '',
    destLat: order.customerLatitude,
    destLng: order.customerLongitude,
    destQuery: order.addressAr || '',
  });

  if (!href) {
    return (
      <span className="adm-orders-route-empty">لا موقع للمسار</span>
    );
  }

  return (
    <a
      className="adm-btn adm-btn-sm adm-btn-primary adm-orders-route-btn"
      href={href}
      target="_blank"
      rel="noopener noreferrer"
      title="فتح مسار الطلب: المتجر → الزبون على خرائط Google"
    >
      الخريطة
    </a>
  );
}

export function OrderOpsActions({
  order,
  canOperate,
  busy,
  token,
  onAssign,
  runAction,
}: Pick<OrderOpsSharedProps, 'order' | 'canOperate' | 'busy' | 'token' | 'onAssign' | 'runAction'>) {
  return (
    <div className="adm-orders-ops">
      <OrderRouteButton order={order} />
      {canOperate ? (
        <>
          <div className="adm-orders-ops-grid">
            {order.statusKey === 'pending' ? (
              <button
                type="button"
                className="adm-btn adm-btn-sm adm-btn-primary adm-orders-ops-span-2"
                disabled={busy}
                onClick={() => {
                  if (!window.confirm('قبول الطلب وبدء تجهيزه؟ سيُخصم من مخزون المتجر ويُبلَّغ الزبون.')) {
                    return;
                  }
                  runAction(order.id, () =>
                    adminUpdateOrderStatus(token, order.id, { statusKey: 'accepted' }),
                  );
                }}
              >
                قبول الطلب
              </button>
            ) : null}
            {order.statusKey === 'accepted' ? (
              <button
                type="button"
                className="adm-btn adm-btn-sm"
                disabled={busy}
                onClick={() =>
                  runAction(order.id, () =>
                    adminUpdateOrderStatus(token, order.id, { statusKey: 'preparing' }),
                  )
                }
              >
                قيد التجهيز
              </button>
            ) : null}
            {order.statusKey === 'cancel_requested' ? (
              <>
                <button
                  type="button"
                  className="adm-btn adm-btn-sm"
                  disabled={busy}
                  onClick={() => {
                    if (!window.confirm('رفض طلب الإلغاء؟ سيستمر تنفيذ الطلب ويُبلَّغ الزبون.')) {
                      return;
                    }
                    runAction(order.id, () =>
                      adminUpdateOrderStatus(token, order.id, {
                        statusKey: order.deliveryStatusKey ? 'delivering' : 'accepted',
                      }),
                    );
                  }}
                >
                  رفض الإلغاء
                </button>
                <button
                  type="button"
                  className="adm-btn adm-btn-sm adm-btn-danger"
                  disabled={busy}
                  onClick={() => {
                    const reason =
                      window.prompt('سبب الموافقة على الإلغاء', 'تمت الموافقة على إلغاء الطلب') || '';
                    if (!reason) return;
                    runAction(order.id, () => adminCancelOrder(token, order.id, reason));
                  }}
                >
                  موافقة على الإلغاء
                </button>
              </>
            ) : null}
            {order.statusKey === 'return_pending' ? (
              <button
                type="button"
                className="adm-btn adm-btn-sm adm-orders-ops-span-2"
                style={{ color: 'var(--adm-ok, #27ae60)' }}
                disabled={busy}
                onClick={() => {
                  if (
                    !window.confirm(
                      'تأكيد أن التاجر استلم البضاعة المُرجعة؟ سيُغلق الطلب كملغي بعد الإرجاع.',
                    )
                  ) {
                    return;
                  }
                  runAction(order.id, () => adminConfirmOrderReturn(token, order.id));
                }}
              >
                تأكيد الإرجاع
              </button>
            ) : null}
            {order.statusKey !== 'completed' &&
            order.statusKey !== 'cancelled' &&
            order.statusKey !== 'return_pending' &&
            order.statusKey !== 'cancel_requested' ? (
              <button
                type="button"
                className="adm-btn adm-btn-sm"
                style={{ color: 'var(--adm-ok, #27ae60)' }}
                disabled={busy}
                onClick={() => {
                  if (!window.confirm('تأكيد إكمال الطلب؟ سيُعلَّم كمكتمل وتم التسليم.')) {
                    return;
                  }
                  runAction(order.id, () =>
                    adminUpdateOrderStatus(token, order.id, {
                      statusKey: 'completed',
                      deliveryStatusKey: 'delivered',
                    }),
                  );
                }}
              >
                إكمال
              </button>
            ) : null}
            {order.statusKey !== 'delivering' &&
            order.statusKey !== 'return_pending' &&
            order.statusKey !== 'cancel_requested' &&
            order.statusKey !== 'completed' &&
            order.statusKey !== 'cancelled' ? (
              <button
                type="button"
                className="adm-btn adm-btn-sm"
                disabled={busy}
                onClick={() =>
                  runAction(order.id, () =>
                    adminUpdateOrderStatus(token, order.id, { statusKey: 'delivering' }),
                  )
                }
              >
                توصيل
              </button>
            ) : null}
            {order.statusKey === 'delivering' &&
            order.deliveryStatusKey !== 'on_way' &&
            order.deliveryStatusKey !== 'delivered' ? (
              <button
                type="button"
                className="adm-btn adm-btn-sm"
                disabled={busy}
                onClick={() =>
                  runAction(order.id, () =>
                    adminUpdateOrderStatus(token, order.id, {
                      deliveryStatusKey: 'on_way',
                    }),
                  )
                }
              >
                في الطريق
              </button>
            ) : null}
            <button
              type="button"
              className="adm-btn adm-btn-sm adm-orders-ops-span-2"
              disabled={busy}
              onClick={() => onAssign(order)}
            >
              {order.assignedCourierName || order.courierPhone ? 'تغيير المندوب' : 'تعيين مندوب'}
            </button>
          </div>
          <div className="adm-orders-ops-danger">
            <button
              type="button"
              className="adm-btn adm-btn-sm"
              disabled={busy}
              onClick={() => {
                const note = window.prompt('ملاحظة النزاع') || '';
                runAction(order.id, () =>
                  adminDisputeOrder(token, order.id, {
                    open: !order.disputeOpen,
                    note,
                  }),
                );
              }}
            >
              {order.disputeOpen ? 'إغلاق نزاع' : 'نزاع'}
            </button>
            <button
              type="button"
              className="adm-btn adm-btn-sm adm-btn-danger"
              disabled={busy}
              onClick={() => {
                const reason = window.prompt('سبب الإلغاء') || '';
                if (!reason) return;
                runAction(order.id, () => adminCancelOrder(token, order.id, reason));
              }}
            >
              إلغاء
            </button>
          </div>
        </>
      ) : null}
    </div>
  );
}

export function OrderOpsTableRow({
  order,
  canOperate,
  busy,
  token,
  onAssign,
  runAction,
  statusBadge,
  deliveryBadge,
}: OrderOpsSharedProps & { busy: boolean }) {
  return (
    <tr className="adm-orders-row">
      <td className="adm-orders-cell adm-orders-cell--id">
        <div className="adm-orders-cell-title">#{order.orderNumber || order.id.slice(0, 8)}</div>
        <div className="adm-orders-cell-meta" dir="ltr">
          {formatAdminDateTime(order.createdAt)}
        </div>
        {order.disputeOpen ? (
          <div className="adm-orders-dispute-flag">نزاع مفتوح</div>
        ) : null}
      </td>
      <td className="adm-orders-cell adm-orders-cell--customer">
        <div className="adm-orders-cell-title">{order.customerNameAr || '—'}</div>
        <div className="adm-orders-cell-meta" dir="ltr">
          {order.customerPhone || '—'}
        </div>
      </td>
      <td className="adm-orders-cell adm-orders-cell--contact">
        <OrderContactCell order={order} />
      </td>
      <td className="adm-orders-cell adm-orders-cell--merchant">
        <div className="adm-orders-cell-title">{order.merchantStoreName || '—'}</div>
        {order.merchantPhone ? (
          <div className="adm-orders-cell-meta" dir="ltr">
            {order.merchantPhone}
          </div>
        ) : null}
        <WhatsAppButton
          phone={order.merchantPhone}
          role="merchant"
          displayName={order.merchantStoreName}
          label="واتساب"
          message={orderMerchantWhatsAppMessage(order)}
          title="أبلغ المتجر بالطلب لتجهيزه"
        />
      </td>
      <td className="adm-orders-cell adm-orders-cell--items">
        <OrderItemsCell order={order} />
      </td>
      <td className="adm-orders-cell adm-orders-cell--status">
        {statusBadge(order.statusKey, order.statusAr)}
        {order.cancelledByAr ? (
          <div className="adm-orders-cell-meta">{order.cancelledByAr}</div>
        ) : null}
        {order.noteAr && (order.statusKey === 'cancelled' || order.statusKey === 'rejected') ? (
          <div className="adm-orders-cell-note">{order.noteAr}</div>
        ) : null}
      </td>
      <td className="adm-orders-cell adm-orders-cell--delivery">
        {deliveryBadge(order.deliveryStatusKey, order.deliveryStatusAr)}
      </td>
      <td className="adm-orders-cell adm-orders-cell--courier">
        <OrderCourierCell order={order} />
      </td>
      <td className="adm-orders-cell adm-orders-cell--money">
        <OrderMoneyCell order={order} />
      </td>
      <td className="adm-orders-cell adm-orders-cell--actions">
        <OrderOpsActions
          order={order}
          canOperate={canOperate}
          busy={busy}
          token={token}
          onAssign={onAssign}
          runAction={runAction}
        />
      </td>
    </tr>
  );
}

export function OrderOpsCard({
  order,
  canOperate,
  busy,
  token,
  onAssign,
  runAction,
  statusBadge,
  deliveryBadge,
}: OrderOpsSharedProps & { busy: boolean }) {
  return (
    <article className="adm-order-card">
      <div className="adm-order-card-head">
        <div>
          <div className="adm-order-card-id">#{order.orderNumber || order.id.slice(0, 8)}</div>
          <div className="adm-order-card-date" dir="ltr">
            {formatAdminDateTime(order.createdAt)}
          </div>
        </div>
        <div className="adm-order-card-badges">
          {statusBadge(order.statusKey, order.statusAr)}
          {deliveryBadge(order.deliveryStatusKey, order.deliveryStatusAr)}
        </div>
      </div>

      <div className="adm-order-card-grid">
        <div className="adm-order-card-field">
          <span className="adm-order-card-label">الزبون</span>
          <strong>{order.customerNameAr || '—'}</strong>
          <span className="adm-order-card-sub" dir="ltr">
            {order.customerPhone || '—'}
          </span>
        </div>
        <div className="adm-order-card-field">
          <span className="adm-order-card-label">التاجر</span>
          <strong>{order.merchantStoreName || '—'}</strong>
          {order.merchantPhone ? (
            <span className="adm-order-card-sub" dir="ltr">
              {order.merchantPhone}
            </span>
          ) : null}
        </div>
        <div className="adm-order-card-field adm-order-card-field--items">
          <span className="adm-order-card-label">المطلوب</span>
          <OrderItemsCell order={order} />
        </div>
        <div className="adm-order-card-field">
          <span className="adm-order-card-label">المندوب</span>
          <OrderCourierCell order={order} />
        </div>
        <div className="adm-order-card-field">
          <span className="adm-order-card-label">المبلغ</span>
          <OrderMoneyCell order={order} />
        </div>
      </div>

      {order.disputeOpen ? <div className="adm-orders-dispute-flag">نزاع مفتوح</div> : null}
      {order.cancelledByAr ? (
        <div className="adm-order-card-note">{order.cancelledByAr}</div>
      ) : null}
      {order.noteAr && (order.statusKey === 'cancelled' || order.statusKey === 'rejected') ? (
        <div className="adm-order-card-note">{order.noteAr}</div>
      ) : null}

      <div className="adm-order-card-section">
        <span className="adm-order-card-label">تواصل مع المتجر</span>
        <div className="adm-orders-contact-stack">
          <WhatsAppButton
            phone={order.merchantPhone}
            role="merchant"
            displayName={order.merchantStoreName}
            label="واتساب المتجر"
            message={orderMerchantWhatsAppMessage(order)}
            title="أبلغ المتجر بالطلب لتجهيزه"
          />
          {order.merchantPhone ? (
            <a className="adm-btn adm-btn-sm" href={`tel:${order.merchantPhone}`}>
              اتصال بالمتجر
            </a>
          ) : null}
        </div>
      </div>

      <div className="adm-order-card-section">
        <span className="adm-order-card-label">تواصل مع الزبون</span>
        <OrderContactCell order={order} />
      </div>

      <div className="adm-order-card-section">
        <span className="adm-order-card-label">إجراءات</span>
        <OrderOpsActions
          order={order}
          canOperate={canOperate}
          busy={busy}
          token={token}
          onAssign={onAssign}
          runAction={runAction}
        />
      </div>
    </article>
  );
}
