import React, { useCallback, useEffect, useRef, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import {
  adminCancelOrder,
  adminConfirmOrderReturn,
  adminDisputeOrder,
  adminReassignCourier,
  adminUpdateOrderStatus,
  loadAdminOrders,
} from '../../../admin-api';
import type { AdminOpsOrder } from '../../../admin-types';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import { AdminPagination } from '../../components/AdminPagination';
import { formatAdminDateTime, formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { googleMapsDirUrl } from '../../utils/googleMaps';
import { OrderCourierCell } from './OrderCourierCell';
import { AssignCourierModal } from './AssignCourierModal';

const PAGE_SIZE = 15;

function statusBadge(statusKey?: string, statusAr?: string) {
  const s = statusKey || '';
  const label = statusAr || s || '—';
  if (['completed', 'delivered', 'done'].includes(s)) {
    return <span className="adm-badge adm-badge-success">{label}</span>;
  }
  if (['cancelled', 'cancelled_by_driver', 'cancelled_by_customer', 'rejected'].includes(s)) {
    return <span className="adm-badge adm-badge-danger">{label}</span>;
  }
  if (s === 'return_pending') {
    return <span className="adm-badge adm-badge-warning">{label || 'إرجاع للمتجر'}</span>;
  }
  if (
    ['pending', 'accepted', 'preparing', 'delivering', 'confirmed', 'ready', 'waiting'].includes(s)
  ) {
    return <span className="adm-badge adm-badge-warning">{label}</span>;
  }
  return <span className="adm-badge adm-badge-muted">{label}</span>;
}

function deliveryBadge(key?: string, ar?: string) {
  const s = key || '';
  const label = ar || DELIVERY_BADGE_LABELS[s] || s || '—';
  if (s === 'delivered' || s === 'returned') {
    return <span className="adm-badge adm-badge-success">{label}</span>;
  }
  if (['accepted', 'picked_up', 'on_way', 'returning', 'return_arrived'].includes(s)) {
    return <span className="adm-badge adm-badge-warning">{label}</span>;
  }
  return <span className="adm-badge adm-badge-muted">{label}</span>;
}

const DELIVERY_BADGE_LABELS: Record<string, string> = {
  waiting: 'بانتظار مندوب',
  accepted: 'مقبول',
  picked_up: 'تم الاستلام',
  on_way: 'في الطريق',
  delivered: 'تم التسليم',
  returning: 'إرجاع للمتجر',
  return_arrived: 'وصل للمتجر',
  returned: 'استلم التاجر الإرجاع',
};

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
      <span style={{ fontSize: 11, color: 'var(--adm-muted)' }}>لا موقع محفوظ للمسار</span>
    );
  }
  return (
    <a
      className="adm-btn adm-btn-sm adm-btn-primary"
      href={href}
      target="_blank"
      rel="noopener noreferrer"
      style={{ textDecoration: 'none' }}
      title="فتح مسار الطلب: المتجر → الزبون على خرائط Google"
    >
      المسار على الخريطة
    </a>
  );
}

export function OrdersOpsPage() {
  const token = useAdminToken();
  const { role } = useAuth();
  const canOperate =
    role === 'super_admin' || role === 'admin' || role === 'moderator' || role === 'support';
  const [params] = useSearchParams();
  const [orders, setOrders] = useState<AdminOpsOrder[]>([]);
  const [page, setPage] = useState(1);
  const [phone, setPhone] = useState(params.get('phone') || '');
  const [orderNumber, setOrderNumber] = useState(params.get('id') || '');
  const [status, setStatus] = useState('');
  const [deliveryStatus, setDeliveryStatus] = useState('');
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState('');
  const [busyId, setBusyId] = useState('');
  const [assignOrder, setAssignOrder] = useState<AdminOpsOrder | null>(null);
  const [lastRefreshed, setLastRefreshed] = useState<Date | null>(null);
  const firstLoadDone = useRef(false);

  const refresh = useCallback(
    async (opts?: { silent?: boolean }) => {
      if (!token) return;
      if (!opts?.silent) {
        setLoading(true);
        setError('');
      } else {
        setRefreshing(true);
      }
      try {
        const rows = await loadAdminOrders(token, {
          phone: phone || undefined,
          orderNumber: orderNumber || undefined,
          status: status || undefined,
          deliveryStatus: deliveryStatus || undefined,
        });
        setOrders(rows);
        setPage(1);
        setLastRefreshed(new Date());
        firstLoadDone.current = true;
      } catch (e: unknown) {
        setError(e instanceof Error ? e.message : 'تعذّر تحميل الطلبات');
      } finally {
        setLoading(false);
        setRefreshing(false);
      }
    },
    [token, phone, orderNumber, status, deliveryStatus],
  );

  useEffect(() => {
    void refresh();
  }, [refresh]);

  // تحديث تلقائي صامت كل 15 ثانية — لا يلمع «جاري التحميل»، تظهر الطلبات
  // المقبولة (مندوب/كابتن) فوراً دون تشويش.
  useEffect(() => {
    const timer = window.setInterval(() => {
      void refresh({ silent: true });
    }, 15000);
    return () => window.clearInterval(timer);
  }, [refresh]);

  const pageRows = (() => {
    const offset = (page - 1) * PAGE_SIZE;
    return orders.slice(offset, offset + PAGE_SIZE);
  })();

  const stats = {
    delivering: orders.filter((o) => o.statusKey === 'delivering').length,
    waiting: orders.filter((o) => o.deliveryStatusKey === 'waiting').length,
    returning: orders.filter(
      (o) =>
        o.statusKey === 'return_pending' ||
        ['returning', 'return_arrived'].includes(o.deliveryStatusKey || ''),
    ).length,
    completed: orders.filter(
      (o) => ['completed', 'delivered'].includes(o.statusKey),
    ).length,
    cancelled: orders.filter(
      (o) =>
        ['cancelled', 'cancelled_by_driver', 'cancelled_by_customer'].includes(
          o.statusKey,
        ) && o.deliveryStatusKey !== 'returned',
    ).length,
  };

  async function runAction(orderId: string, action: () => Promise<unknown>) {
    setBusyId(orderId);
    setError('');
    try {
      await action();
      await refresh({ silent: true });
      return true;
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'فشلت العملية');
      return false;
    } finally {
      setBusyId('');
    }
  }

  return (
    <div>
      <div className="adm-page-header">
        <div>
          <h1 style={{ marginBottom: 4 }}>إدارة الطلبات</h1>
          <div style={{ fontSize: 12, color: 'var(--adm-muted)', display: 'flex', gap: 10, alignItems: 'center' }}>
            {refreshing ? 'جارٍ التحديث التلقائي...' : 'تحديث تلقائي كل 15 ثانية'}
            {lastRefreshed ? (
              <span dir="ltr">آخر تحديث: {formatAdminDateTime(lastRefreshed.toISOString())}</span>
            ) : null}
          </div>
        </div>
        <button type="button" className="adm-btn" onClick={() => void refresh()}>
          {loading ? 'تحديث...' : 'تحديث'}
        </button>
      </div>

      <div className="adm-grid adm-grid-3" style={{ marginBottom: 16 }}>
        <div className="adm-card">
          <div className="adm-stat-value">{formatAdminNumber(stats.delivering)}</div>
          <div className="adm-stat-label">قيد التوصيل</div>
        </div>
        <div className="adm-card">
          <div className="adm-stat-value">{formatAdminNumber(stats.waiting)}</div>
          <div className="adm-stat-label">بانتظار مندوب</div>
        </div>
        <div className="adm-card">
          <div className="adm-stat-value">{formatAdminNumber(stats.returning)}</div>
          <div className="adm-stat-label">إرجاع للمتجر</div>
        </div>
        <div className="adm-card">
          <div className="adm-stat-value">{formatAdminNumber(stats.completed)}</div>
          <div className="adm-stat-label">مكتملة</div>
        </div>
        <div className="adm-card">
          <div className="adm-stat-value">{formatAdminNumber(stats.cancelled)}</div>
          <div className="adm-stat-label">ملغاة</div>
        </div>
      </div>

      <div
        className="adm-card"
        style={{
          marginBottom: 16,
          display: 'flex',
          gap: 8,
          flexWrap: 'wrap',
          alignItems: 'center',
        }}
      >
        <input
          className="adm-input"
          placeholder="هاتف الزبون"
          value={phone}
          onChange={(e) => setPhone(e.target.value)}
          dir="ltr"
          style={{ flex: 1, minWidth: 150 }}
        />
        <input
          className="adm-input"
          placeholder="رقم/معرف الطلب"
          value={orderNumber}
          onChange={(e) => setOrderNumber(e.target.value)}
          dir="ltr"
          style={{ flex: 1, minWidth: 150 }}
        />
        <select className="adm-input" value={status} onChange={(e) => setStatus(e.target.value)}>
          <option value="">كل الحالات</option>
          <option value="pending">بانتظار</option>
          <option value="accepted">مقبول</option>
          <option value="preparing">تجهيز</option>
          <option value="delivering">توصيل</option>
          <option value="return_pending">إرجاع للمتجر</option>
          <option value="completed">مكتمل</option>
          <option value="cancelled">ملغي</option>
        </select>
        <select
          className="adm-input"
          value={deliveryStatus}
          onChange={(e) => setDeliveryStatus(e.target.value)}
        >
          <option value="">كل حالات التوصيل</option>
          <option value="waiting">بانتظار مندوب</option>
          <option value="accepted">مقبول (مندوب/كابتن)</option>
          <option value="picked_up">تم الاستلام من المتجر</option>
          <option value="on_way">في الطريق للزبون</option>
          <option value="returning">إرجاع للمتجر</option>
          <option value="return_arrived">وصل للمتجر</option>
          <option value="returned">استلم التاجر الإرجاع</option>
          <option value="delivered">تم التسليم</option>
        </select>
        <button type="button" className="adm-btn adm-btn-primary" onClick={() => void refresh()}>
          بحث
        </button>
      </div>

      {error && <p className="adm-error">{error}</p>}

      {loading && !firstLoadDone.current ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : (
        <div className="adm-card adm-table-wrap">
          <table className="adm-table">
            <thead>
              <tr>
                <th>الطلب</th>
                <th>الزبون</th>
                <th>التاجر</th>
                <th>الحالة</th>
                <th>التوصيل</th>
                <th>قبل الطلب</th>
                <th>سعر التوصيل</th>
                <th>المبلغ</th>
                <th>إجراءات</th>
              </tr>
            </thead>
            <tbody>
              {pageRows.map((o) => (
                <tr key={o.id}>
                  <td>
                    <div style={{ fontWeight: 700 }}>{o.orderNumber || o.id.slice(0, 8)}</div>
                    <div style={{ fontSize: 12, color: 'var(--adm-muted)' }} dir="ltr">
                      {formatAdminDateTime(o.createdAt)}
                    </div>
                    {o.disputeOpen ? (
                      <div
                        style={{
                          fontSize: 12,
                          color: 'var(--adm-warning)',
                          marginTop: 2,
                          fontWeight: 700,
                        }}
                      >
                        نزاع مفتوح
                      </div>
                    ) : null}
                  </td>
                  <td>
                    {o.customerNameAr || '—'}
                    <div style={{ fontSize: 12, color: 'var(--adm-muted)' }} dir="ltr">
                      {o.customerPhone}
                    </div>
                  </td>
                  <td>{o.merchantStoreName || o.merchantPhone || '—'}</td>
                  <td>
                    {statusBadge(o.statusKey, o.statusAr)}
                    {o.cancelledByAr ? (
                      <div style={{ fontSize: 11, color: 'var(--adm-muted)', marginTop: 4 }}>
                        {o.cancelledByAr}
                      </div>
                    ) : null}
                    {o.noteAr &&
                    (o.statusKey === 'cancelled' || o.statusKey === 'rejected') ? (
                      <div
                        style={{
                          fontSize: 11,
                          color: 'var(--adm-muted)',
                          maxWidth: 200,
                          marginTop: 2,
                        }}
                      >
                        {o.noteAr}
                      </div>
                    ) : null}
                  </td>
                  <td>
                    {deliveryBadge(o.deliveryStatusKey, o.deliveryStatusAr)}
                  </td>
                  <td>
                    <OrderCourierCell order={o} />
                  </td>
                  <td style={{ whiteSpace: 'nowrap' }}>
                    {o.deliveryFeeIqd != null && o.deliveryFeeIqd > 0
                      ? formatAdminMoney(o.deliveryFeeIqd)
                      : '—'}
                  </td>
                  <td style={{ whiteSpace: 'nowrap' }}>{formatAdminMoney(o.price)}</td>
                  <td style={{ minWidth: 200 }}>
                    <div
                      style={{
                        display: 'flex',
                        flexDirection: 'column',
                        gap: 4,
                        alignItems: 'stretch',
                      }}
                    >
                      <WhatsAppButton
                        phone={o.customerPhone}
                        role="customer"
                        displayName={o.customerNameAr}
                        label="تواصل مع الزبون"
                        message={
                          o.orderNumber || o.id
                            ? `السلام عليكم، تواصل من إدارة تطبيق الغيث بخصوص طلبكم رقم ${o.orderNumber || o.id}.`
                            : undefined
                        }
                      />
                      <OrderRouteButton order={o} />
                      {canOperate ? (
                      <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap' }}>
                        {o.statusKey === 'return_pending' ? (
                          <button
                            type="button"
                            className="adm-btn"
                            style={{ color: 'var(--adm-ok, #27ae60)' }}
                            disabled={busyId === o.id}
                            onClick={() => {
                              if (
                                !window.confirm(
                                  'تأكيد أن التاجر استلم البضاعة المُرجعة؟ سيُغلق الطلب كملغي بعد الإرجاع.',
                                )
                              ) {
                                return;
                              }
                              void runAction(o.id, () => adminConfirmOrderReturn(token, o.id));
                            }}
                          >
                            تأكيد استلام الإرجاع
                          </button>
                        ) : null}
                        {o.statusKey !== 'completed' &&
                        o.statusKey !== 'cancelled' &&
                        o.statusKey !== 'return_pending' ? (
                          <button
                            type="button"
                            className="adm-btn"
                            style={{ color: 'var(--adm-ok, #27ae60)' }}
                            disabled={busyId === o.id}
                            onClick={() => {
                              if (
                                !window.confirm('تأكيد إكمال الطلب؟ سيُعلَّم كمكتمل وتم التسليم.')
                              ) {
                                return;
                              }
                              void runAction(o.id, () =>
                                adminUpdateOrderStatus(token, o.id, {
                                  statusKey: 'completed',
                                  deliveryStatusKey: 'delivered',
                                }),
                              );
                            }}
                          >
                            إكمال
                          </button>
                        ) : null}
                        {o.statusKey !== 'delivering' && o.statusKey !== 'return_pending' ? (
                          <button
                            type="button"
                            className="adm-btn"
                            disabled={busyId === o.id}
                            onClick={() =>
                              void runAction(o.id, () =>
                                adminUpdateOrderStatus(token, o.id, { statusKey: 'delivering' }),
                              )
                            }
                          >
                            توصيل
                          </button>
                        ) : null}
                        <button
                          type="button"
                          className="adm-btn"
                          disabled={busyId === o.id}
                          onClick={() => setAssignOrder(o)}
                        >
                          {o.assignedCourierName || o.courierPhone ? 'تغيير المندوب' : 'تعيين مندوب'}
                        </button>
                        <button
                          type="button"
                          className="adm-btn"
                          disabled={busyId === o.id}
                          onClick={() => {
                            const note = window.prompt('ملاحظة النزاع') || '';
                            void runAction(o.id, () =>
                              adminDisputeOrder(token, o.id, {
                                open: !o.disputeOpen,
                                note,
                              }),
                            );
                          }}
                        >
                          {o.disputeOpen ? 'إغلاق نزاع' : 'نزاع'}
                        </button>
                        <button
                          type="button"
                          className="adm-btn"
                          style={{ color: 'var(--adm-danger)' }}
                          disabled={busyId === o.id}
                          onClick={() => {
                            const reason = window.prompt('سبب الإلغاء') || '';
                            if (!reason) return;
                            void runAction(o.id, () => adminCancelOrder(token, o.id, reason));
                          }}
                        >
                          إلغاء
                        </button>
                      </div>
                      ) : null}
                    </div>
                  </td>
                </tr>
              ))}
              {orders.length === 0 && (
                <tr>
                  <td colSpan={9} style={{ color: 'var(--adm-muted)' }}>
                    لا توجد طلبات في النافذة الحالية
                  </td>
                </tr>
              )}
            </tbody>
          </table>
          <AdminPagination
            page={page}
            pageSize={PAGE_SIZE}
            total={orders.length}
            onPageChange={setPage}
          />
        </div>
      )}

      {assignOrder ? (
        <AssignCourierModal
          order={assignOrder}
          busy={busyId === assignOrder.id}
          onClose={() => setAssignOrder(null)}
          onAssign={(courier) => {
            void runAction(assignOrder.id, () =>
              adminReassignCourier(token, assignOrder.id, {
                courierPhone: courier.phone,
                courierName: courier.name,
              }),
            ).then((ok) => {
              if (ok) setAssignOrder(null);
            });
          }}
          onClear={() => {
            void runAction(assignOrder.id, () =>
              adminReassignCourier(token, assignOrder.id, { clear: true }),
            ).then((ok) => {
              if (ok) setAssignOrder(null);
            });
          }}
        />
      ) : null}
    </div>
  );
}
