import React, { useCallback, useEffect, useRef, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import {
  adminReassignCourier,
  loadAdminOrders,
} from '../../../admin-api';
import type { AdminOpsOrder } from '../../../admin-types';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import { useAdminOpsRealtime } from '../../context/AdminOpsRealtimeContext';
import { AdminPagination } from '../../components/AdminPagination';
import { formatAdminDateTime, formatAdminNumber } from '../../utils/formatNumbers';
import { AssignCourierModal } from './AssignCourierModal';
import { OrderOpsCard, OrderOpsTableRow } from './OrderOpsItem';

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
  const { subscribe } = useAdminOpsRealtime();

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

  // تحديث تلقائي صامت كل 30 ثانية — أبطأ عند إخفاء التبويب.
  useEffect(() => {
    const timer = window.setInterval(() => {
      if (typeof document !== 'undefined' && document.hidden) return;
      void refresh({ silent: true });
    }, 30000);
    return () => window.clearInterval(timer);
  }, [refresh]);

  // طلب جديد أو تحديث يصل لحظياً عبر غرفة admin:ops.
  useEffect(() => {
    return subscribe(() => {
      void refresh({ silent: true });
    });
  }, [refresh, subscribe]);

  const pageRows = (() => {
    const offset = (page - 1) * PAGE_SIZE;
    return orders.slice(offset, offset + PAGE_SIZE);
  })();

  const stats = {
    delivering: orders.filter((o) => o.statusKey === 'delivering').length,
    waiting: orders.filter(
      (o) => o.statusKey === 'delivering' && o.deliveryStatusKey === 'waiting',
    ).length,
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
        <div className="adm-card adm-table-wrap adm-orders-table-wrap">
          <table className="adm-table adm-orders-table">
            <thead>
              <tr>
                <th>الطلب</th>
                <th>الزبون</th>
                <th>تواصل</th>
                <th>التاجر</th>
                <th>المطلوب</th>
                <th>الحالة</th>
                <th>التوصيل</th>
                <th>المندوب</th>
                <th>المبلغ</th>
                <th>إجراءات</th>
              </tr>
            </thead>
            <tbody>
              {pageRows.map((o) => (
                <OrderOpsTableRow
                  key={o.id}
                  order={o}
                  canOperate={canOperate}
                  busy={busyId === o.id}
                  token={token}
                  onAssign={setAssignOrder}
                  runAction={runAction}
                  statusBadge={statusBadge}
                  deliveryBadge={deliveryBadge}
                />
              ))}
              {orders.length === 0 && (
                <tr>
                  <td colSpan={10} style={{ color: 'var(--adm-muted)' }}>
                    لا توجد طلبات في النافذة الحالية
                  </td>
                </tr>
              )}
            </tbody>
          </table>
          <div className="adm-orders-cards">
            {pageRows.map((o) => (
              <OrderOpsCard
                key={o.id}
                order={o}
                canOperate={canOperate}
                busy={busyId === o.id}
                token={token}
                onAssign={setAssignOrder}
                runAction={runAction}
                statusBadge={statusBadge}
                deliveryBadge={deliveryBadge}
              />
            ))}
            {orders.length === 0 ? (
              <p style={{ color: 'var(--adm-muted)', margin: 0 }}>لا توجد طلبات في النافذة الحالية</p>
            ) : null}
          </div>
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
