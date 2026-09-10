import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { loadAdminLiveOverview } from '../../../admin-api';
import type { AdminLiveOverview } from '../../../admin-types';
import { useAdminOpsRealtime } from '../../context/AdminOpsRealtimeContext';
import { useAdminToken } from '../../context/AuthContext';
import { formatAdminDateTime, formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';
import { OrderCourierCell } from '../orders/OrderCourierCell';
import { LiveFleetMapPanel } from './LiveFleetMapPanel';

export function LiveOpsPage() {
  const token = useAdminToken();
  const [data, setData] = useState<AdminLiveOverview | null>(null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const [newItems, setNewItems] = useState(0);
  const prevRef = useRef<AdminLiveOverview | null>(null);
  const { subscribe } = useAdminOpsRealtime();

  const refresh = useCallback(
    async (skipDiff = false) => {
      if (!token) return;
      try {
        const fresh = await loadAdminLiveOverview(token);
        const prev = prevRef.current;
        let added = 0;
        if (prev && !skipDiff) {
          const prevOrderIds = new Set(prev.orders.map((o) => o.id));
          const prevTripIds = new Set(prev.taxiTrips.map((t) => t.id));
          added += fresh.orders.filter((o) => !prevOrderIds.has(o.id)).length;
          added += fresh.taxiTrips.filter((t) => !prevTripIds.has(t.id)).length;
          if (
            fresh.latestComplaintAt &&
            fresh.latestComplaintAt !== prev.latestComplaintAt &&
            fresh.openComplaints > 0
          ) {
            added += 1;
          }
          if (
            fresh.latestTicketAt &&
            fresh.latestTicketAt !== prev.latestTicketAt &&
            fresh.openTickets > 0
          ) {
            added += 1;
          }
        }
        if (!skipDiff && added > 0) setNewItems((n) => n + added);
        prevRef.current = fresh;
        setData(fresh);
        setError('');
      } catch (e: unknown) {
        setError(e instanceof Error ? e.message : 'تعذّر التحديث');
      } finally {
        setLoading(false);
      }
    },
    [token],
  );

  useEffect(() => {
    void refresh();
    const timer = window.setInterval(() => void refresh(), 20000);
    return () => window.clearInterval(timer);
  }, [refresh]);

  // أحداث فورية من غرفة admin:ops (طلب جديد / تكسي / تذكرة)
  useEffect(() => {
    return subscribe(() => {
      void refresh(true);
      setNewItems((n) => n + 1);
    });
  }, [refresh, subscribe]);

  if (loading && !data) {
    return <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>;
  }

  return (
    <div>
      <div className="adm-page-header">
        <h1 style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
          المراقبة اللحظية
          {newItems > 0 && (
            <span
              style={{
                display: 'inline-flex',
                alignItems: 'center',
                gap: 6,
                background: 'rgba(192,57,43,0.12)',
                color: '#c0392b',
                borderRadius: 20,
                padding: '2px 10px',
                fontSize: 13,
                fontWeight: 700,
              }}
            >
              <span
                style={{
                  width: 10,
                  height: 10,
                  borderRadius: '50%',
                  background: '#c0392b',
                  boxShadow: '0 0 0 3px rgba(192,57,43,0.25)',
                }}
              />
              {newItems} عنصر جديد
            </span>
          )}
        </h1>
        <div className="adm-page-header-actions">
          {newItems > 0 && (
            <button type="button" className="adm-btn" onClick={() => setNewItems(0)}>
              مسح التنبيه
            </button>
          )}
          <button type="button" className="adm-btn" onClick={() => void refresh()}>
            تحديث الآن
          </button>
        </div>
      </div>
      {error && <p className="adm-error">{error}</p>}
      {data && (
        <>
          <div className="adm-card" style={{ marginBottom: 16 }}>
            <h3 style={{ marginTop: 0, marginBottom: 8 }}>القوة الجاهزة الآن</h3>
            <p style={{ color: 'var(--adm-muted)', fontSize: 13, marginTop: 0 }}>
              عدد من يستطيع استلام طلبات جديدة حالياً (متاح + معتمد + متصل/نشط).
            </p>
            <div className="adm-grid adm-grid-3">
              <div className="adm-card">
                <div className="adm-stat-value" style={{ color: '#0f766e' }}>
                  {formatAdminNumber(data.taxiCaptainsReady ?? data.driversOnline)}
                </div>
                <div className="adm-stat-label">كباتن تكسي جاهزون</div>
                <div style={{ fontSize: 12, color: 'var(--adm-muted)', marginTop: 6 }}>
                  بإشعارات: {formatAdminNumber(data.taxiCaptainsReadyWithPush ?? 0)}
                </div>
              </div>
              <div className="adm-card">
                <div className="adm-stat-value" style={{ color: '#1d4ed8' }}>
                  {formatAdminNumber(data.couriersAvailable ?? 0)}
                </div>
                <div className="adm-stat-label">مندوبو توصيل متاحون</div>
                <div style={{ fontSize: 12, color: 'var(--adm-muted)', marginTop: 6 }}>
                  نشطون بالموقع: {formatAdminNumber(data.couriersLiveNow ?? 0)} · بإشعارات:{' '}
                  {formatAdminNumber(data.couriersReadyWithPush ?? 0)}
                </div>
              </div>
              <div className="adm-card">
                <div className="adm-stat-label" style={{ marginBottom: 8 }}>
                  كباتن حسب النوع
                </div>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                  {Object.keys(data.taxiCaptainsByType || {}).length === 0 ? (
                    <span style={{ color: 'var(--adm-muted)', fontSize: 13 }}>لا يوجد</span>
                  ) : (
                    Object.entries(data.taxiCaptainsByType || {}).map(([type, count]) => (
                      <span key={type} className="adm-badge adm-badge-muted">
                        {type}: {formatAdminNumber(count)}
                      </span>
                    ))
                  )}
                </div>
              </div>
            </div>
          </div>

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
            <div className="adm-card">
              <div className="adm-stat-value" style={{ color: data.openComplaints ? '#c0392b' : undefined }}>
                {formatAdminNumber(data.openComplaints)}
              </div>
              <div className="adm-stat-label">
                شكاوى مفتوحة <Link to="/admin/taxi?tab=complaints">→</Link>
              </div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-value" style={{ color: data.openTickets ? '#c0392b' : undefined }}>
                {formatAdminNumber(data.openTickets)}
              </div>
              <div className="adm-stat-label">تذاكر دعم مفتوحة</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-value">
                {formatAdminNumber(data.activeOrders + data.activeTaxiTrips + data.openComplaints + data.openTickets)}
              </div>
              <div className="adm-stat-label">إجمالي البنود النشطة</div>
            </div>
          </div>
          <p style={{ color: 'var(--adm-muted)', fontSize: 13 }}>
            آخر تحديث: {formatAdminDateTime(data.refreshedAt)}
          </p>

          <div style={{ marginTop: 16, marginBottom: 16 }}>
            <LiveFleetMapPanel data={data} />
          </div>

          <div className="adm-card" style={{ marginTop: 16 }}>
            <h3 style={{ marginTop: 0 }}>الكباتن الجاهزون لاستقبال طلبات التكسي</h3>
            <div className="adm-table-wrap">
              <table className="adm-table">
                <thead>
                  <tr>
                    <th>الاسم</th>
                    <th>الهاتف</th>
                    <th>النوع</th>
                    <th>الإشعارات</th>
                    <th>الموقع</th>
                  </tr>
                </thead>
                <tbody>
                  {data.drivers.map((d) => (
                    <tr
                      key={d.phone}
                      style={
                        d.hasPushToken === false
                          ? { background: 'rgba(192, 57, 43, 0.06)' }
                          : undefined
                      }
                    >
                      <td>{d.name || '—'}</td>
                      <td dir="ltr">{d.phone}</td>
                      <td>{d.taxiType || '—'}</td>
                      <td>
                        {d.hasPushToken ? (
                          <span className="adm-badge adm-badge-success">جاهز</span>
                        ) : (
                          <span className="adm-badge adm-badge-danger">بدون إشعار</span>
                        )}
                      </td>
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
                      <td colSpan={5} style={{ color: 'var(--adm-muted)' }}>
                        لا يوجد كباتن جاهزون حالياً
                      </td>
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          </div>

          <div className="adm-card" style={{ marginTop: 16 }}>
            <h3 style={{ marginTop: 0 }}>مندوبو التوصيل المتاحون</h3>
            <div className="adm-table-wrap">
              <table className="adm-table">
                <thead>
                  <tr>
                    <th>الاسم</th>
                    <th>الهاتف</th>
                    <th>النشاط</th>
                    <th>الإشعارات</th>
                    <th>الموقع</th>
                  </tr>
                </thead>
                <tbody>
                  {(data.couriers ?? []).map((c) => (
                    <tr
                      key={c.phone}
                      style={
                        c.hasPushToken === false
                          ? { background: 'rgba(192, 57, 43, 0.06)' }
                          : undefined
                      }
                    >
                      <td>{c.name || '—'}</td>
                      <td dir="ltr">{c.phone}</td>
                      <td>
                        {c.liveNow ? (
                          <span className="adm-badge adm-badge-success">نشط الآن</span>
                        ) : (
                          <span className="adm-badge adm-badge-muted">متاح</span>
                        )}
                      </td>
                      <td>
                        {c.hasPushToken ? (
                          <span className="adm-badge adm-badge-success">جاهز</span>
                        ) : (
                          <span className="adm-badge adm-badge-danger">بدون إشعار</span>
                        )}
                      </td>
                      <td>
                        {c.mapsUrl ? (
                          <a href={c.mapsUrl} target="_blank" rel="noreferrer">
                            فتح الخريطة
                          </a>
                        ) : (
                          '—'
                        )}
                      </td>
                    </tr>
                  ))}
                  {(data.couriers?.length ?? 0) === 0 && (
                    <tr>
                      <td colSpan={5} style={{ color: 'var(--adm-muted)' }}>
                        لا يوجد مندوبون متاحون حالياً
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
                      <td>
                        <OrderCourierCell order={o} />
                      </td>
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
