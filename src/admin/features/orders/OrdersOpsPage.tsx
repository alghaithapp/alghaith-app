import React, { useCallback, useEffect, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import {
  adminCancelOrder,
  adminDisputeOrder,
  adminReassignCourier,
  adminUpdateOrderStatus,
  loadAdminOrders,
} from '../../../admin-api';
import type { AdminOpsOrder } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { AdminPagination } from '../../components/AdminPagination';
import { formatAdminDateTime, formatAdminMoney } from '../../utils/formatNumbers';
import { WhatsAppButton } from '../../components/WhatsAppButton';

export function OrdersOpsPage() {
  const token = useAdminToken();
  const [params] = useSearchParams();
  const [orders, setOrders] = useState<AdminOpsOrder[]>([]);
  const [page, setPage] = useState(1);
  const PAGE_SIZE = 15;
  const [phone, setPhone] = useState(params.get('phone') || '');
  const [orderNumber, setOrderNumber] = useState(params.get('id') || '');
  const [status, setStatus] = useState('');
  const [deliveryStatus, setDeliveryStatus] = useState('');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [busyId, setBusyId] = useState('');

  const refresh = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    setError('');
    try {
      const rows = await loadAdminOrders(token, {
        phone: phone || undefined,
        orderNumber: orderNumber || undefined,
        status: status || undefined,
        deliveryStatus: deliveryStatus || undefined,
      });
      setOrders(rows);
      setPage(1);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل الطلبات');
    } finally {
      setLoading(false);
    }
  }, [token, phone, orderNumber, status, deliveryStatus]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  // تحديث تلقائي كل 15 ثانية — تظهر الطلبات المقبولة (مندوب/كابتن) فوراً
  // دون الحاجة لضغط «تحديث» يدوياً.
  useEffect(() => {
    const timer = window.setInterval(() => {
      void refresh();
    }, 15000);
    return () => window.clearInterval(timer);
  }, [refresh]);

  const pageRows = (() => {
    const offset = (page - 1) * PAGE_SIZE;
    return orders.slice(offset, offset + PAGE_SIZE);
  })();

  async function runAction(orderId: string, action: () => Promise<unknown>) {
    setBusyId(orderId);
    setError('');
    try {
      await action();
      await refresh();
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'فشلت العملية');
    } finally {
      setBusyId('');
    }
  }

  return (
    <div>
      <div className="adm-page-header">
        <h1>إدارة الطلبات</h1>
        <button type="button" className="adm-btn" onClick={() => void refresh()}>
          تحديث
        </button>
      </div>

      <div className="adm-card" style={{ marginBottom: 16, display: 'flex', gap: 8, flexWrap: 'wrap' }}>
        <input
          className="adm-input"
          placeholder="هاتف الزبون"
          value={phone}
          onChange={(e) => setPhone(e.target.value)}
          dir="ltr"
        />
        <input
          className="adm-input"
          placeholder="رقم/معرف الطلب"
          value={orderNumber}
          onChange={(e) => setOrderNumber(e.target.value)}
          dir="ltr"
        />
        <select className="adm-input" value={status} onChange={(e) => setStatus(e.target.value)}>
          <option value="">كل الحالات</option>
          <option value="pending">بانتظار</option>
          <option value="accepted">مقبول</option>
          <option value="preparing">تجهيز</option>
          <option value="delivering">توصيل</option>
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
          <option value="delivered">تم التسليم</option>
        </select>
        <button type="button" className="adm-btn adm-btn-primary" onClick={() => void refresh()}>
          بحث
        </button>
      </div>

      {error && <p className="adm-error">{error}</p>}
      {loading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : (
        <div className="adm-card adm-table-wrap">
          <table className="adm-table">
            <thead>
              <tr>
                <th>الوقت</th>
                <th>الطلب</th>
                <th>الزبون</th>
                <th>التاجر</th>
                <th>الحالة</th>
                <th>التوصيل</th>
                <th>المبلغ</th>
                <th>إجراءات</th>
              </tr>
            </thead>
            <tbody>
              {pageRows.map((o) => (
                <tr key={o.id}>
                  <td dir="ltr">{formatAdminDateTime(o.createdAt)}</td>
                  <td>
                    {o.orderNumber || o.id.slice(0, 8)}
                    {o.disputeOpen ? (
                      <span style={{ color: 'var(--adm-warning)', marginRight: 6 }}>نزاع</span>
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
                    {o.statusAr || o.statusKey}
                    {o.cancelledByAr ? (
                      <div
                        style={{
                          fontSize: 12,
                          fontWeight:
                            o.cancelReasonKey === 'system_timeout' ? 800 : undefined,
                          color:
                            o.cancelReasonKey === 'system_timeout'
                              ? 'var(--adm-warning)'
                              : 'var(--adm-muted)',
                        }}
                      >
                        {o.cancelReasonKey === 'system_timeout'
                          ? 'انتهت المهلة — أُلغي تلقائياً'
                          : o.cancelledByAr}
                      </div>
                    ) : null}
                    {o.noteAr &&
                    (o.statusKey === 'cancelled' || o.statusKey === 'rejected') ? (
                      <div style={{ fontSize: 12, color: 'var(--adm-muted)', maxWidth: 220 }}>
                        {o.noteAr}
                      </div>
                    ) : null}
                  </td>
                  <td>
                    {o.deliveryStatusAr || o.deliveryStatusKey || '—'}
                    {o.assignedCourierName || o.courierPhone ? (
                      <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>
                        {o.assignedCourierName || o.courierPhone}
                      </div>
                    ) : null}
                  </td>
                  <td>{formatAdminMoney(o.price)}</td>
                  <td style={{ minWidth: 220 }}>
                    <div style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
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
                      <button
                        type="button"
                        className="adm-btn"
                        disabled={busyId === o.id}
                        onClick={() => {
                          const courierPhone = window.prompt('رقم المندوب (فارغ لإرجاع للـ pool)');
                          if (courierPhone === null) return;
                          void runAction(o.id, () =>
                            adminReassignCourier(
                              token,
                              o.id,
                              courierPhone.trim()
                                ? { courierPhone: courierPhone.trim() }
                                : { clear: true },
                            ),
                          );
                        }}
                      >
                        تعيين مندوب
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
                        {o.disputeOpen ? 'إغلاق نزاع' : 'فتح نزاع'}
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
                  </td>
                </tr>
              ))}
              {orders.length === 0 && (
                <tr>
                  <td colSpan={8} style={{ color: 'var(--adm-muted)' }}>
                    لا توجد طلبات في النافذة الحالية
                  </td>
                </tr>
              )}
            </tbody>
          </table>
          <AdminPagination page={page} pageSize={PAGE_SIZE} total={orders.length} onPageChange={setPage} />
        </div>
      )}
    </div>
  );
}
