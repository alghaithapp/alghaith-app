import React from 'react';
import { useQuery } from '@tanstack/react-query';
import { loadAdminReports } from '../../../admin-api';
import type { AdminDailyPoint, AdminReports } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { formatAdminDateTime, formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';

const STATUS_LABELS: Record<string, string> = {
  pending: 'بانتظار',
  accepted: 'مقبول',
  preparing: 'تجهيز',
  delivering: 'توصيل',
  completed: 'مكتمل',
  cancelled: 'ملغي',
  rejected: 'مرفوض',
  return_pending: 'إرجاع للمتجر',
  confirmed: 'مؤكد',
  ready: 'جاهز',
};

function formatDayLabel(day: string) {
  const parts = day.split('-');
  if (parts.length !== 3) return day;
  return `${parts[2]}/${parts[1]}`;
}

function BarChart({
  points,
  valueKey = 'count',
}: {
  points: AdminDailyPoint[];
  valueKey?: 'count' | 'completed' | 'cancelled';
}) {
  const max = Math.max(1, ...points.map((p) => Number(p[valueKey]) || 0));
  return (
    <div className="adm-chart">
      <div className="adm-chart-bars">
        {points.map((point) => {
          const value = Number(point[valueKey]) || 0;
          const height = Math.max(value > 0 ? 8 : 2, Math.round((value / max) * 140));
          return (
            <div key={point.day} className="adm-chart-col" title={`${point.day}: ${value}`}>
              <div className="adm-chart-bar" style={{ height }} />
              <span className="adm-chart-x">{formatDayLabel(point.day)}</span>
            </div>
          );
        })}
      </div>
    </div>
  );
}

function StatusBars({ data }: { data: AdminReports }) {
  const rows = [
    { key: 'completed', label: 'مكتمل', value: data.completedOrders },
    { key: 'delivering', label: 'توصيل', value: data.deliveringOrders },
    { key: 'pending', label: 'بانتظار', value: data.pendingOrders },
    { key: 'return_pending', label: 'إرجاع', value: data.returningOrders || 0 },
    { key: 'cancelled', label: 'ملغي', value: data.cancelledOrders || 0 },
  ];
  const max = Math.max(1, ...rows.map((row) => row.value));
  return (
    <div className="adm-chart-stack">
      {rows.map((row) => (
        <div key={row.key} className="adm-chart-row">
          <span>{row.label}</span>
          <div className="adm-chart-track">
            <div
              className={`adm-chart-fill adm-chart-fill-${row.key}`}
              style={{ width: `${Math.round((row.value / max) * 100)}%` }}
            />
          </div>
          <strong>{formatAdminNumber(row.value)}</strong>
        </div>
      ))}
    </div>
  );
}

export function DashboardPage() {
  const token = useAdminToken();
  const fullQuery = useQuery({
    queryKey: ['admin-reports', 'full'],
    queryFn: async () => {
      const report = await loadAdminReports(token, 'full');
      if (!report || report.degraded || report.reportMode !== 'full') {
        throw new Error('تعذر تحديث الإحصائيات مؤقتاً.');
      }
      return report;
    },
    refetchInterval: query => query.state.data?.stale || query.state.error ? 10_000 : 30_000,
    retry: 1,
  });

  const data = fullQuery.data;
  const error = fullQuery.error;
  const isStale = Boolean(data && (data.stale || error));
  if (!data && fullQuery.isLoading) return <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>;
  if (!data) return <div className="adm-card">
    <p className="adm-error">{error instanceof Error ? error.message : 'لا تتوفر إحصائيات مؤكدة الآن.'}</p>
    <button className="adm-btn adm-btn-primary" disabled={fullQuery.isFetching} onClick={() => void fullQuery.refetch()}>إعادة المحاولة</button>
  </div>;

  const peopleStats = [
    { label: 'الزبائن', hint: 'حسابات مسجّلة كزبون فقط', value: data.totalCustomers ?? 0 },
    { label: 'التجار', hint: 'متاجر (بدون المهنيين)', value: data.totalStoreMerchants ?? data.totalMerchants ?? 0 },
    { label: 'المهنيون', hint: 'حسابات مهنية', value: data.totalProfessionals ?? 0 },
    { label: 'السائقون', hint: '', value: data.totalDrivers ?? 0 },
    { label: 'المندوبون', hint: '', value: data.totalCouriers ?? 0 },
    { label: 'المنتجات', hint: '', value: data.totalProducts ?? 0 },
  ];

  const orderStats = [
    { label: 'كل الطلبات', value: data.totalOrders },
    { label: 'طلبات اليوم', value: data.merchantOrdersToday ?? 0 },
    { label: 'آخر 7 أيام', value: data.merchantOrdersLast7Days ?? 0 },
    { label: 'آخر 30 يوم', value: data.merchantOrdersLast30Days ?? 0 },
    { label: 'مكتملة', value: data.completedOrders },
    { label: 'إرجاع للمتجر', value: data.returningOrders ?? 0 },
  ];

  const taxiStats = [
    { label: 'كل رحلات التكسي', value: data.taxiTripsTotal ?? 0 },
    { label: 'رحلات اليوم', value: data.taxiTripsToday ?? 0 },
    { label: 'آخر 7 أيام', value: data.taxiTripsLast7Days ?? 0 },
    { label: 'آخر 30 يوم', value: data.taxiTripsLast30Days ?? 0 },
  ];

  const dailyOrders = data.dailyOrders || [];
  const dailyTaxi = data.dailyTaxi || [];
  const statusMix = data.ordersByStatus || {};

  return (
    <div>
      <div className="adm-page-header">
        <div>
          <h1>الإحصائيات</h1>
          <p style={{ margin: '4px 0 0', color: 'var(--adm-muted)', fontSize: 13 }}>
            الأعداد من قاعدة البيانات كاملة — المبيعات لآخر 30 يوماً من الطلبات المكتملة.
            {fullQuery.isFetching ? ' جاري تحديث الإحصائيات…' : ''}
          </p>
        </div>
        <button className="adm-btn adm-btn-secondary" disabled={fullQuery.isFetching} onClick={() => void fullQuery.refetch()}>تحديث</button>
      </div>
      {isStale && <div className="adm-card" style={{ marginBottom: 12 }}>
        تعذر جلب تحديث جديد حالياً. نعرض آخر إحصائيات صحيحة حتى يكتمل التحديث.
        {data.asOf && <span> آخر تحديث {formatAdminDateTime(data.asOf)}</span>}
      </div>}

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

      <h3 style={{ marginTop: 28, marginBottom: 12 }}>الطلبات</h3>
      <div className="adm-grid adm-grid-3">
        {orderStats.map((s) => (
          <div key={s.label} className="adm-card">
            <div className="adm-stat-value">{formatAdminNumber(s.value)}</div>
            <div className="adm-stat-label">{s.label}</div>
          </div>
        ))}
        <div className="adm-card">
          <div className="adm-stat-value">{formatAdminMoney(data.totalSales)}</div>
          <div className="adm-stat-label">مبيعات مكتملة — 30 يوماً</div>
        </div>
        <div className="adm-card">
          <div className="adm-stat-value">{formatAdminMoney(data.avgOrderValue || 0)}</div>
          <div className="adm-stat-label">متوسط الطلب المكتمل</div>
        </div>
      </div>

      <div className="adm-grid adm-grid-2" style={{ marginTop: 20 }}>
        <div className="adm-card">
          <h3 style={{ marginTop: 0 }}>الطلبات خلال 14 يوماً</h3>
          {dailyOrders.length > 0 ? <BarChart points={dailyOrders} /> : (
            <p style={{ color: 'var(--adm-muted)' }}>لا بيانات بعد.</p>
          )}
        </div>
        <div className="adm-card">
          <h3 style={{ marginTop: 0 }}>توزيع الحالات</h3>
          <StatusBars data={data} />
          {Object.keys(statusMix).length > 0 ? (
            <div style={{ marginTop: 12, fontSize: 12, color: 'var(--adm-muted)' }}>
              آخر 14 يوماً:{' '}
              {Object.entries(statusMix)
                .sort((a, b) => b[1] - a[1])
                .slice(0, 6)
                .map(([key, value]) => `${STATUS_LABELS[key] || key} ${formatAdminNumber(value)}`)
                .join(' · ')}
            </div>
          ) : null}
        </div>
      </div>

      <h3 style={{ marginTop: 28, marginBottom: 12 }}>التكسي</h3>
      <div className="adm-grid adm-grid-3">
        {taxiStats.map((s) => (
          <div key={s.label} className="adm-card">
            <div className="adm-stat-value">{formatAdminNumber(s.value)}</div>
            <div className="adm-stat-label">{s.label}</div>
          </div>
        ))}
      </div>
      <div className="adm-card" style={{ marginTop: 16 }}>
        <h3 style={{ marginTop: 0 }}>رحلات التكسي خلال 14 يوماً</h3>
        {dailyTaxi.length > 0 ? <BarChart points={dailyTaxi} /> : (
          <p style={{ color: 'var(--adm-muted)' }}>لا بيانات بعد.</p>
        )}
      </div>

      {data.topMerchants && data.topMerchants.length > 0 ? (
        <div className="adm-card" style={{ marginTop: 24 }}>
          <h3 style={{ marginTop: 0 }}>أعلى التجار — 30 يوماً</h3>
          <div className="adm-table-wrap">
            <table className="adm-table">
              <thead>
                <tr>
                  <th>المتجر</th>
                  <th>الطلبات</th>
                  <th>المبيعات</th>
                </tr>
              </thead>
              <tbody>
                {data.topMerchants.map((m) => (
                  <tr key={m.phone}>
                    <td>{m.storeName}</td>
                    <td>{formatAdminNumber(m.orderCount)}</td>
                    <td>{formatAdminMoney(m.revenue)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      ) : null}

      {data.recentOrders && data.recentOrders.length > 0 && (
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
                      <div>{o.statusAr || STATUS_LABELS[o.statusKey] || o.statusKey}</div>
                      {o.cancelledByAr ? (
                        <div
                          style={{
                            fontSize: 12,
                            fontWeight: o.cancelReasonKey === 'system_timeout' ? 800 : undefined,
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
