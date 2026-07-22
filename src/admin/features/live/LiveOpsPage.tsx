import React, { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { loadAdminLiveOverview } from '../../../admin-api';
import type { AdminLiveOverview } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { formatAdminDateTime, formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';

export function LiveOpsPage() {
  const token = useAdminToken();
  const [data, setData] = useState<AdminLiveOverview | null>(null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);

  const refresh = useCallback(async () => {
    if (!token) return;
    try {
      setData(await loadAdminLiveOverview(token));
      setError('');
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر التحديث');
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refresh();
    const timer = window.setInterval(() => void refresh(), 18000);
    return () => window.clearInterval(timer);
  }, [refresh]);

  if (loading && !data) {
    return <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>;
  }

  return (
    <div>
      <div className="adm-page-header">
        <h1>المراقبة اللحظية</h1>
        <button type="button" className="adm-btn" onClick={() => void refresh()}>
          تحديث الآن
        </button>
      </div>
      {error && <p className="adm-error">{error}</p>}
      {data && (
        <>
          <div className="adm-grid adm-grid-3" style={{ marginBottom: 16 }}>
            <div className="adm-card">
              <div className="adm-stat-value">{formatAdminNumber(data.driversOnline)}</div>
              <div className="adm-stat-label">كباتن متصلون</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-value">{formatAdminNumber(data.activeTaxiTrips)}</div>
              <div className="adm-stat-label">رحلات تكسي نشطة</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-value">{formatAdminNumber(data.activeOrders)}</div>
              <div className="adm-stat-label">طلبات نشطة</div>
            </div>
          </div>
          <p style={{ color: 'var(--adm-muted)', fontSize: 13 }}>
            آخر تحديث: {formatAdminDateTime(data.refreshedAt)}
          </p>

          <div className="adm-card" style={{ marginTop: 16 }}>
            <h3 style={{ marginTop: 0 }}>الكباتن المتصلون</h3>
            <div className="adm-table-wrap">
              <table className="adm-table">
                <thead>
                  <tr>
                    <th>الاسم</th>
                    <th>الهاتف</th>
                    <th>النوع</th>
                    <th>الموقع</th>
                  </tr>
                </thead>
                <tbody>
                  {data.drivers.map((d) => (
                    <tr key={d.phone}>
                      <td>{d.name || '—'}</td>
                      <td dir="ltr">{d.phone}</td>
                      <td>{d.taxiType || '—'}</td>
                      <td>
                        {d.mapsUrl ? (
                          <a href={d.mapsUrl} target="_blank" rel="noreferrer">
                            فتح الخريطة
                          </a>
                        ) : (
                          '—'
                        )}
                      </td>
                    </tr>
                  ))}
                  {data.drivers.length === 0 && (
                    <tr>
                      <td colSpan={4} style={{ color: 'var(--adm-muted)' }}>
                        لا يوجد كباتن متصلون حالياً
                      </td>
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          </div>

          <div className="adm-card" style={{ marginTop: 16 }}>
            <h3 style={{ marginTop: 0 }}>
              رحلات نشطة <Link to="/admin/taxi">→ التكسي</Link>
            </h3>
            <div className="adm-table-wrap">
              <table className="adm-table">
                <thead>
                  <tr>
                    <th>الحالة</th>
                    <th>الزبون</th>
                    <th>الكابتن</th>
                    <th>الأجرة</th>
                  </tr>
                </thead>
                <tbody>
                  {data.taxiTrips.slice(0, 15).map((t) => (
                    <tr key={t.id}>
                      <td>{t.statusAr || t.statusKey}</td>
                      <td dir="ltr">{t.customerPhone}</td>
                      <td>{t.driverName || t.driverPhone || '—'}</td>
                      <td>{formatAdminMoney(t.fare)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>

          <div className="adm-card" style={{ marginTop: 16 }}>
            <h3 style={{ marginTop: 0 }}>
              طلبات نشطة <Link to="/admin/orders">→ الطلبات</Link>
            </h3>
            <div className="adm-table-wrap">
              <table className="adm-table">
                <thead>
                  <tr>
                    <th>الطلب</th>
                    <th>الحالة</th>
                    <th>التوصيل</th>
                    <th>المندوب</th>
                  </tr>
                </thead>
                <tbody>
                  {data.orders.slice(0, 15).map((o) => (
                    <tr key={o.id}>
                      <td>{o.orderNumber || o.id.slice(0, 8)}</td>
                      <td>{o.statusAr || o.statusKey}</td>
                      <td>{o.deliveryStatusAr || o.deliveryStatusKey || '—'}</td>
                      <td>{o.assignedCourierName || o.courierPhone || '—'}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        </>
      )}
    </div>
  );
}
