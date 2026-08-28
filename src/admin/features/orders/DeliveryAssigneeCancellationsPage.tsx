import React, { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  loadAdminDeliveryAssigneeCancellations,
  reviewAdminDeliveryAssigneeCancellation,
} from '../../../admin-api';
import type { AdminDeliveryAssigneeCancellation } from '../../../admin-types';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import { AdminPagination } from '../../components/AdminPagination';
import { formatAdminDateTime } from '../../utils/formatNumbers';

const ROLE_LABELS: Record<string, string> = {
  driver: 'كابتن',
  delivery: 'مندوب',
};

const REVIEW_LABELS: Record<string, string> = {
  pending: 'بانتظار المراجعة',
  approved: 'موافقة (بلا عقوبة)',
  rejected: 'رفض (عقوبة)',
};

export function DeliveryAssigneeCancellationsPage() {
  const token = useAdminToken();
  const { role } = useAuth();
  const canOperate =
    role === 'super_admin' || role === 'admin' || role === 'moderator' || role === 'support';
  const [items, setItems] = useState<AdminDeliveryAssigneeCancellation[]>([]);
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(0);
  const [status, setStatus] = useState('pending');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [busyId, setBusyId] = useState('');
  const PAGE_SIZE = 25;

  const refresh = useCallback(
    async (pageOverride?: number) => {
      if (!token) return;
      const targetPage = pageOverride ?? page;
      setLoading(true);
      setError('');
      try {
        const result = await loadAdminDeliveryAssigneeCancellations(token, {
          status: status || undefined,
          page: targetPage,
          limit: PAGE_SIZE,
        });
        setItems(result.items);
        setTotal(result.total);
        if (result.page !== page) setPage(result.page);
      } catch (e: unknown) {
        setError(e instanceof Error ? e.message : 'تعذّر تحميل طلبات الإلغاء');
      } finally {
        setLoading(false);
      }
    },
    [token, status, page],
  );

  useEffect(() => {
    void refresh();
  }, [refresh]);

  async function review(
    item: AdminDeliveryAssigneeCancellation,
    decision: 'approved' | 'rejected',
  ) {
    const label = decision === 'approved' ? 'الموافقة بلا عقوبة' : 'الرفض واحتساب عقوبة';
    if (!window.confirm(`تأكيد ${label} لإلغاء ${item.orderNumber || item.orderId.slice(0, 8)}؟`)) {
      return;
    }
    const note =
      decision === 'rejected'
        ? window.prompt('ملاحظة الرفض (اختياري)') || ''
        : window.prompt('ملاحظة الموافقة (اختياري)') || '';
    setBusyId(item.id);
    setError('');
    try {
      await reviewAdminDeliveryAssigneeCancellation(token, item.id, { decision, note });
      await refresh();
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'فشلت المراجعة');
    } finally {
      setBusyId('');
    }
  }

  return (
    <div>
      <div className="adm-page-header">
        <h1>إلغاءات التوصيل</h1>
        <p style={{ color: 'var(--adm-muted)', margin: '6px 0 0' }}>
          يُعاد الطلب للمجمع فوراً عند إلغاء المندوب/الكابتن. هنا تراجع السبب: موافقة = بلا عقوبة،
          رفض = عقوبة. عند 3 عقوبات في نفس اليوم يُجمَّد حساب المندوب/الكابتن 3 ساعات.
        </p>
      </div>

      {error ? <p className="adm-error">{error}</p> : null}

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
        <select
          className="adm-input"
          value={status}
          onChange={(e) => {
            setStatus(e.target.value);
            setPage(1);
          }}
          style={{ minWidth: 180 }}
        >
          <option value="pending">بانتظار المراجعة</option>
          <option value="approved">موافق عليها</option>
          <option value="rejected">مرفوضة (عقوبة)</option>
          <option value="">الكل</option>
        </select>
        <button type="button" className="adm-btn adm-btn-primary" onClick={() => void refresh(1)}>
          تحديث
        </button>
        <span style={{ color: 'var(--adm-muted)', fontSize: 13 }}>
          الإجمالي: {total}
        </span>
      </div>

      {loading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : (
        <div className="adm-card adm-table-wrap">
          <table className="adm-table">
            <thead>
              <tr>
                <th>الوقت</th>
                <th>الطلب</th>
                <th>المندوب/الكابتن</th>
                <th>المتجر</th>
                <th>الزبون</th>
                <th>سبب الإلغاء</th>
                <th>الحالة عند الإلغاء</th>
                <th>المراجعة</th>
                <th>إجراء</th>
              </tr>
            </thead>
            <tbody>
              {items.map((item) => (
                <tr key={item.id}>
                  <td dir="ltr" style={{ whiteSpace: 'nowrap', fontSize: 12 }}>
                    {formatAdminDateTime(item.createdAt)}
                  </td>
                  <td>
                    <div dir="ltr">{item.orderNumber || item.orderId.slice(0, 8)}</div>
                    <Link to="/admin/orders" style={{ fontSize: 12 }}>
                      فتح الطلبات
                    </Link>
                  </td>
                  <td>
                    <div>{item.assigneeName || '—'}</div>
                    <div dir="ltr" style={{ fontSize: 12 }}>
                      {item.assigneePhone || '—'}
                    </div>
                    <span className="adm-badge adm-badge-muted">
                      {ROLE_LABELS[item.assigneeRole] || item.assigneeRole || '—'}
                    </span>
                  </td>
                  <td>{item.merchantStoreName || '—'}</td>
                  <td dir="ltr">{item.customerPhone || '—'}</td>
                  <td style={{ maxWidth: 280 }}>{item.reason || '—'}</td>
                  <td>{item.statusAtCancel || '—'}</td>
                  <td>
                    <span
                      className={
                        item.reviewStatus === 'pending'
                          ? 'adm-badge adm-badge-warning'
                          : item.reviewStatus === 'approved'
                            ? 'adm-badge adm-badge-success'
                            : 'adm-badge adm-badge-danger'
                      }
                    >
                      {REVIEW_LABELS[item.reviewStatus] || item.reviewStatus}
                    </span>
                    {item.reviewedAt ? (
                      <div style={{ fontSize: 11, color: 'var(--adm-muted)', marginTop: 4 }}>
                        {formatAdminDateTime(item.reviewedAt)}
                      </div>
                    ) : null}
                    {item.reviewNote ? (
                      <div style={{ fontSize: 11, color: 'var(--adm-muted)' }}>{item.reviewNote}</div>
                    ) : null}
                  </td>
                  <td>
                    {canOperate && item.reviewStatus === 'pending' ? (
                      <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap' }}>
                        <button
                          type="button"
                          className="adm-btn adm-btn-sm adm-btn-primary"
                          disabled={busyId === item.id}
                          onClick={() => void review(item, 'approved')}
                        >
                          موافقة
                        </button>
                        <button
                          type="button"
                          className="adm-btn adm-btn-sm"
                          style={{ color: 'var(--adm-danger)' }}
                          disabled={busyId === item.id}
                          onClick={() => void review(item, 'rejected')}
                        >
                          رفض + عقوبة
                        </button>
                      </div>
                    ) : (
                      <span style={{ color: 'var(--adm-muted)', fontSize: 12 }}>
                        {item.reviewStatus === 'pending' ? 'عرض فقط' : 'تمت المراجعة'}
                      </span>
                    )}
                  </td>
                </tr>
              ))}
              {items.length === 0 && (
                <tr>
                  <td colSpan={9} style={{ color: 'var(--adm-muted)' }}>
                    لا توجد طلبات إلغاء
                  </td>
                </tr>
              )}
            </tbody>
          </table>
          <AdminPagination
            page={page}
            pageSize={PAGE_SIZE}
            total={total}
            onPageChange={setPage}
          />
        </div>
      )}
    </div>
  );
}
