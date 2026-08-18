import React, { useMemo, useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { loadAdminAuditLogs } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import { formatAdminDateTime } from '../../utils/formatNumbers';

const ENTITY_LABELS: Record<string, string> = {
  order: 'طلب',
  merchant: 'تاجر',
  driver: 'سائق',
  courier: 'مندوب',
  product: 'منتج',
};

const ACTION_LABELS: Record<string, string> = {
  'order.status': 'تعديل حالة طلب',
  'order.cancel': 'إلغاء طلب',
  'order.reassign': 'تعيين مندوب',
  'order.dispute_open': 'فتح نزاع',
  'order.dispute_close': 'إغلاق نزاع',
  'order.return_confirm': 'تأكيد إرجاع',
  'account.approve': 'موافقة على حساب',
  'account.unapprove': 'سحب موافقة',
  'account.reject': 'رفض حساب',
  'product.approve': 'موافقة على منتج',
  'product.reject': 'رفض منتج',
};

export function AuditLogsPage() {
  const token = useAdminToken();
  const [entityType, setEntityType] = useState('');
  const { data, isLoading, error, refetch, isFetching } = useQuery({
    queryKey: ['admin-audit', entityType],
    queryFn: () =>
      loadAdminAuditLogs(token, {
        entityType: entityType || undefined,
        limit: 100,
      }),
  });

  const items = data?.items ?? [];
  const types = useMemo(() => {
    const set = new Set(items.map((row) => row.entityType).filter(Boolean));
    return Array.from(set);
  }, [items]);

  return (
    <div>
      <div className="adm-page-header">
        <div>
          <h1>سجل التدقيق</h1>
          <p style={{ margin: '4px 0 0', color: 'var(--adm-muted)', fontSize: 13 }}>
            من عدّل طلباً أو وافق على حساب ومتى.
          </p>
        </div>
        <button type="button" className="adm-btn" onClick={() => void refetch()}>
          {isFetching ? 'تحديث...' : 'تحديث'}
        </button>
      </div>

      <div className="adm-card" style={{ marginBottom: 16, display: 'flex', gap: 8, flexWrap: 'wrap' }}>
        <select
          className="adm-input"
          value={entityType}
          onChange={(e) => setEntityType(e.target.value)}
        >
          <option value="">كل الأنواع</option>
          <option value="order">طلبات</option>
          <option value="merchant">تجار</option>
          <option value="driver">سائقون</option>
          <option value="courier">مندوبون</option>
          <option value="product">منتجات</option>
          {types
            .filter((type) => !['order', 'merchant', 'driver', 'courier', 'product'].includes(type))
            .map((type) => (
              <option key={type} value={type}>
                {type}
              </option>
            ))}
        </select>
      </div>

      {error ? <p className="adm-error">{error instanceof Error ? error.message : 'تعذّر التحميل'}</p> : null}

      {isLoading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : (
        <div className="adm-card adm-table-wrap">
          <table className="adm-table">
            <thead>
              <tr>
                <th>الوقت</th>
                <th>المشرف</th>
                <th>الإجراء</th>
                <th>النوع</th>
                <th>المعرف</th>
                <th>التفاصيل</th>
              </tr>
            </thead>
            <tbody>
              {items.map((row) => (
                <tr key={row.id}>
                  <td dir="ltr" style={{ whiteSpace: 'nowrap' }}>
                    {formatAdminDateTime(row.createdAt)}
                  </td>
                  <td dir="ltr">{row.actorPhone || '—'}</td>
                  <td>{ACTION_LABELS[row.action] || row.action}</td>
                  <td>{ENTITY_LABELS[row.entityType] || row.entityType}</td>
                  <td dir="ltr">{row.entityId || '—'}</td>
                  <td>{row.summaryAr || '—'}</td>
                </tr>
              ))}
              {items.length === 0 ? (
                <tr>
                  <td colSpan={6} style={{ color: 'var(--adm-muted)' }}>
                    لا يوجد سجل بعد. يظهر هنا بعد تعديل طلب أو الموافقة على حساب.
                  </td>
                </tr>
              ) : null}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}
