import React from 'react';
import { useQuery } from '@tanstack/react-query';
import { loadAdminReports } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import { WhatsAppButton } from '../../components/WhatsAppButton';

import { formatAdminDateTime, formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';

export function DashboardPage() {
  const token = useAdminToken();
  const { data, isLoading, error } = useQuery({
    queryKey: ['admin-reports'],
    queryFn: () => loadAdminReports(token),
  });

  if (isLoading) return <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>;
  if (error) return <p className="adm-error">{error instanceof Error ? error.message : 'خطأ'}</p>;

  const peopleStats = [
    {
      label: 'الزبائن',
      hint: 'حسابات مسجّلة كزبون فقط',
      value: data?.totalCustomers ?? 0,
    },
    {
      label: 'التجار',
      hint: 'متاجر (بدون المهنيين)',
      value: data?.totalStoreMerchants ?? data?.totalMerchants ?? 0,
    },
    {
      label: 'المهنيون',
      hint: 'حسابات مهنية',
      value: data?.totalProfessionals ?? 0,
    },
    {
      label: 'السائقون',
      hint: '',
      value: data?.totalDrivers ?? 0,
    },
    {
      label: 'المندوبون',
      hint: '',
      value: data?.totalCouriers ?? 0,
    },
    {
      label: 'المنتجات',
      hint: '',
      value: data?.totalProducts ?? 0,
    },
  ];

  const orderStats = [
    {
      label: 'طلبات المتاجر اليوم',
      value: data?.merchantOrdersToday ?? 0,
    },
    {
      label: 'آخر 7 أيام',
      value: data?.merchantOrdersLast7Days ?? 0,
    },
    {
      label: 'آخر 30 يوم',
      value: data?.merchantOrdersLast30Days ?? 0,
    },
    {
      label: 'إجمالي الطلبات (عينة حديثة)',
      value: data?.totalOrders ?? 0,
    },
  ];

  return (
    <div>
      <div className="adm-page-header">
        <h1>الإحصائيات</h1>
      </div>

      <h3 style={{ marginTop: 0, marginBottom: 12 }}>الحسابات</h3>
      <div className="adm-grid adm-grid-3">
        {peopleStats.map((s) => (
          <div key={s.label} className="adm-card">
            <div className="adm-stat-value">{formatAdminNumber(s.value)}</div>
            <div className="adm-stat-label">{s.label}</div>
            {s.hint ? (
              <div style={{ marginTop: 6, fontSize: 12, color: 'var(--adm-muted)' }}>{s.hint}</div>
            ) : null}
          </div>
        ))}
      </div>

      <h3 style={{ marginTop: 28, marginBottom: 12 }}>طلبات المتاجر</h3>
      <div className="adm-grid adm-grid-3">
        {orderStats.map((s) => (
          <div key={s.label} className="adm-card">
            <div className="adm-stat-value">{formatAdminNumber(s.value)}</div>
            <div className="adm-stat-label">{s.label}</div>
          </div>
        ))}
      </div>

      {data?.recentOrders && data.recentOrders.length > 0 && (
        <div className="adm-card" style={{ marginTop: 24 }}>
          <h3 style={{ marginTop: 0 }}>أحدث الطلبات</h3>
          <div className="adm-table-wrap">
            <table className="adm-table">
              <thead>
                <tr>
                  <th>التاريخ والوقت</th>
                  <th>الزبون</th>
                  <th>التاجر</th>
                  <th>الحالة</th>
                  <th>المبلغ</th>
                  <th>تواصل</th>
                </tr>
              </thead>
              <tbody>
                {data.recentOrders.slice(0, 8).map((o) => (
                  <tr key={o.id || o.orderNumber}>
                    <td dir="ltr" style={{ whiteSpace: 'nowrap' }}>
                      {formatAdminDateTime(o.createdAt || o.updatedAt)}
                    </td>
                    <td>
                      {o.customerNameAr || '—'}
                      {o.customerPhone ? (
                        <div style={{ fontSize: 12, color: 'var(--adm-muted)' }} dir="ltr">
                          {o.customerPhone}
                        </div>
                      ) : null}
                    </td>
                    <td>{o.merchantStoreName || '—'}</td>
                    <td>
                      <div>{o.statusAr || o.statusKey}</div>
                      {o.cancelledByAr ? (
                        <div
                          style={{
                            fontSize: 12,
                            fontWeight:
                              o.cancelReasonKey === 'system_timeout'
                                ? 800
                                : undefined,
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
                      {o.noteAr && o.statusKey === 'cancelled' ? (
                        <div
                          style={{
                            fontSize: 11,
                            color: 'var(--adm-muted)',
                            maxWidth: 220,
                          }}
                        >
                          {o.noteAr}
                        </div>
                      ) : null}
                    </td>
                    <td>{formatAdminMoney(o.price)}</td>
                    <td>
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
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}
    </div>
  );
}
