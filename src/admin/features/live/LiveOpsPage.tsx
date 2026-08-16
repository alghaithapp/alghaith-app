import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { io, type Socket } from 'socket.io-client';
import { loadAdminLiveOverview } from '../../../admin-api';
import type { AdminLiveOverview } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { formatAdminDateTime, formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';

export function LiveOpsPage() {
  const token = useAdminToken();
  const [data, setData] = useState<AdminLiveOverview | null>(null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const [newItems, setNewItems] = useState(0);
  const prevRef = useRef<AdminLiveOverview | null>(null);
  const socketRef = useRef<Socket | null>(null);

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
    const timer = window.setInterval(() => void refresh(), 18000);
    return () => window.clearInterval(timer);
  }, [refresh]);

  // اتصال فوري عبر الـ Socket: أحداث جديدة (طلبات/شكاوى/تذاكر/رحلات تكسي)
  // تُدفع فوراً بدل انتظار دورة الاستطلاع (18 ثانية).
  useEffect(() => {
    const url =
      (import.meta.env.VITE_SOCKET_URL as string | undefined) ||
      'https://socket.alghaithst.com';
    const socket = io(url, {
      transports: ['websocket'],
      reconnectionAttempts: 1000,
      reconnectionDelay: 500,
      reconnectionDelayMax: 3000,
    });
    socketRef.current = socket;
    socket.on('connect', () => {
      socket.emit('join', 'admin:ops');
    });
    socket.on('live:ops', (payload) => {
      void refresh(true);
      setNewItems((n) => n + 1);
    });
    return () => {
      socket.disconnect();
      socketRef.current = null;
    };
  }, [refresh]);

  if (loading && !data) {
    return <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>;
  }

  return (
    <div>
      <div className="adm-page-header">
        <h1 style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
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
        <div style={{ display: 'flex', gap: 8 }}>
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
