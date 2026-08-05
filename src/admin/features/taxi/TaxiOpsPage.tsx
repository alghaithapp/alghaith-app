import React, { useCallback, useEffect, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import {
  adminCancelTaxiTrip,
  adminCompleteTaxiTrip,
  adminResolveTaxiComplaint,
  loadAdminTaxiComplaints,
  loadAdminTaxiTripsFiltered,
  loadTaxiDriversPushHealth,
  loadTaxiPricing,
  saveTaxiPricing,
} from '../../../admin-api';
import type { AdminTaxiTrip } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { formatAdminDateTime, formatAdminMoney } from '../../utils/formatNumbers';

export function TaxiOpsPage() {
  const token = useAdminToken();
  const [params] = useSearchParams();
  const [tab, setTab] = useState<'trips' | 'complaints' | 'pricing' | 'push'>('trips');
  const [trips, setTrips] = useState<AdminTaxiTrip[]>([]);
  const [complaints, setComplaints] = useState<AdminTaxiTrip[]>([]);
  const [status, setStatus] = useState('');
  const [phone, setPhone] = useState(params.get('phone') || '');
  const [requestId, setRequestId] = useState(params.get('id') || '');
  const [pricingText, setPricingText] = useState('{}');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [busyId, setBusyId] = useState('');
  const [pushHealth, setPushHealth] = useState<{
    onlineCount: number;
    missingPushCount: number;
    missing: Array<{
      phone: string;
      name: string;
      taxiType: string;
      updatedAt: string | null;
      tokenCount: number;
      platforms: string[];
    }>;
    online: Array<{
      phone: string;
      name: string;
      taxiType: string;
      updatedAt: string | null;
      hasPushToken: boolean;
      tokenCount: number;
      platforms: string[];
    }>;
  } | null>(null);

  const refreshTrips = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    setError('');
    try {
      const rows = await loadAdminTaxiTripsFiltered(token, {
        status: status || undefined,
        phone: phone || undefined,
        requestId: requestId || undefined,
      });
      setTrips(rows);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل الرحلات');
    } finally {
      setLoading(false);
    }
  }, [token, status, phone, requestId]);

  const refreshComplaints = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    setError('');
    try {
      setComplaints(await loadAdminTaxiComplaints(token));
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل الشكاوى');
    } finally {
      setLoading(false);
    }
  }, [token]);

  const refreshPricing = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    setError('');
    try {
      const data = await loadTaxiPricing(token);
      setPricingText(JSON.stringify(data ?? {}, null, 2));
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل التسعير');
    } finally {
      setLoading(false);
    }
  }, [token]);

  const refreshPushHealth = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    setError('');
    try {
      setPushHealth(await loadTaxiDriversPushHealth(token));
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل مراقبة الإشعارات');
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    if (tab === 'trips') void refreshTrips();
    if (tab === 'complaints') void refreshComplaints();
    if (tab === 'pricing') void refreshPricing();
    if (tab === 'push') void refreshPushHealth();
  }, [tab, refreshTrips, refreshComplaints, refreshPricing, refreshPushHealth]);

  async function run(tripId: string, fn: () => Promise<unknown>, after: () => Promise<void>) {
    setBusyId(tripId);
    try {
      await fn();
      await after();
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'فشلت العملية');
    } finally {
      setBusyId('');
    }
  }

  return (
    <div>
      <div className="adm-page-header">
        <h1>تشغيل التكسي</h1>
      </div>

      <div style={{ display: 'flex', gap: 8, marginBottom: 16 }}>
        {(
          [
            ['trips', 'الرحلات'],
            ['complaints', 'الشكاوى'],
            ['pricing', 'التسعير'],
            ['push', 'مراقبة الإشعارات'],
          ] as const
        ).map(([key, label]) => (
          <button
            key={key}
            type="button"
            className={`adm-btn${tab === key ? ' adm-btn-primary' : ''}`}
            onClick={() => setTab(key)}
          >
            {label}
          </button>
        ))}
      </div>

      {error && <p className="adm-error">{error}</p>}

      {tab === 'trips' && (
        <>
          <div className="adm-card" style={{ marginBottom: 16, display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            <input className="adm-input" placeholder="هاتف" value={phone} onChange={(e) => setPhone(e.target.value)} dir="ltr" />
            <input className="adm-input" placeholder="معرف الرحلة" value={requestId} onChange={(e) => setRequestId(e.target.value)} dir="ltr" />
            <select className="adm-input" value={status} onChange={(e) => setStatus(e.target.value)}>
              <option value="">كل الحالات</option>
              <option value="pending">بانتظار</option>
              <option value="accepted">مقبولة</option>
              <option value="on_way">في الطريق</option>
              <option value="arrived">وصل</option>
              <option value="picked_up">في الرحلة</option>
              <option value="completed">مكتملة</option>
              <option value="cancelled">ملغاة</option>
            </select>
            <button type="button" className="adm-btn adm-btn-primary" onClick={() => void refreshTrips()}>
              بحث
            </button>
          </div>
          {loading ? (
            <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
          ) : (
            <div className="adm-card adm-table-wrap">
              <table className="adm-table">
                <thead>
                  <tr>
                    <th>الوقت</th>
                    <th>الرحلة</th>
                    <th>الزبون</th>
                    <th>الكابتن</th>
                    <th>المسار</th>
                    <th>الحالة</th>
                    <th>الأجرة</th>
                    <th>إجراءات</th>
                  </tr>
                </thead>
                <tbody>
                  {trips.map((t) => (
                    <tr key={t.id}>
                      <td dir="ltr">{formatAdminDateTime(t.createdAt || t.acceptedAt)}</td>
                      <td dir="ltr">{t.requestNumber || t.id.slice(0, 8)}</td>
                      <td dir="ltr">{t.customerPhone || '—'}</td>
                      <td>{t.driverName || t.driverPhone || '—'}</td>
                      <td style={{ maxWidth: 220 }}>
                        {t.pickupAddress} ← {t.dropoffAddress}
                      </td>
                      <td>{t.statusAr || t.statusKey}</td>
                      <td>{formatAdminMoney(t.fare)}</td>
                      <td>
                        <div style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
                          <button
                            type="button"
                            className="adm-btn"
                            disabled={busyId === t.id || t.statusKey === 'completed'}
                            onClick={() =>
                              void run(t.id, () => adminCompleteTaxiTrip(token, t.id), refreshTrips)
                            }
                          >
                            إكمال
                          </button>
                          <button
                            type="button"
                            className="adm-btn"
                            style={{ color: 'var(--adm-danger)' }}
                            disabled={busyId === t.id || t.statusKey === 'cancelled'}
                            onClick={() => {
                              const reason = window.prompt('سبب الإلغاء') || '';
                              if (!reason) return;
                              void run(
                                t.id,
                                () => adminCancelTaxiTrip(token, t.id, reason),
                                refreshTrips,
                              );
                            }}
                          >
                            إلغاء
                          </button>
                        </div>
                      </td>
                    </tr>
                  ))}
                  {trips.length === 0 && (
                    <tr>
                      <td colSpan={8} style={{ color: 'var(--adm-muted)' }}>
                        لا توجد رحلات
                      </td>
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          )}
        </>
      )}

      {tab === 'complaints' && (
        loading ? (
          <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
        ) : (
          <div className="adm-card adm-table-wrap">
            <table className="adm-table">
              <thead>
                <tr>
                  <th>الرحلة</th>
                  <th>التقييم</th>
                  <th>تعليق</th>
                  <th>إجراء</th>
                </tr>
              </thead>
              <tbody>
                {complaints.map((t) => (
                  <tr key={t.id}>
                    <td dir="ltr">{t.requestNumber || t.id.slice(0, 8)}</td>
                    <td>{t.driverRating ?? '—'}</td>
                    <td>{t.complaintNote || t.ratingComment || '—'}</td>
                    <td>
                      <button
                        type="button"
                        className="adm-btn adm-btn-primary"
                        disabled={busyId === t.id}
                        onClick={() => {
                          const note = window.prompt('ملاحظة الحل') || '';
                          void run(
                            t.id,
                            () => adminResolveTaxiComplaint(token, t.id, note),
                            refreshComplaints,
                          );
                        }}
                      >
                        حل الشكوى
                      </button>
                    </td>
                  </tr>
                ))}
                {complaints.length === 0 && (
                  <tr>
                    <td colSpan={4} style={{ color: 'var(--adm-muted)' }}>
                      لا توجد شكاوى
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        )
      )}

      {tab === 'pricing' && (
        <div className="adm-card">
          <p style={{ color: 'var(--adm-muted)' }}>تعديل JSON لتسعير التكسي ثم حفظ.</p>
          <textarea
            className="adm-input"
            style={{ width: '100%', minHeight: 280, fontFamily: 'monospace' }}
            value={pricingText}
            onChange={(e) => setPricingText(e.target.value)}
            dir="ltr"
          />
          <button
            type="button"
            className="adm-btn adm-btn-primary"
            style={{ marginTop: 12 }}
            onClick={() => {
              try {
                const parsed = JSON.parse(pricingText);
                void saveTaxiPricing(token, parsed)
                  .then(() => setError(''))
                  .catch((e: unknown) =>
                    setError(e instanceof Error ? e.message : 'تعذّر الحفظ'),
                  );
              } catch {
                setError('JSON غير صالح');
              }
            }}
          >
            حفظ التسعير
          </button>
        </div>
      )}

      {tab === 'push' && (
        <div className="adm-card">
          <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', marginBottom: 16 }}>
            <div className="adm-stat">
              <div className="adm-stat-label">متصل الآن</div>
              <div className="adm-stat-value">{pushHealth?.onlineCount ?? '—'}</div>
            </div>
            <div className="adm-stat" style={{ borderColor: 'var(--adm-danger, #c0392b)' }}>
              <div className="adm-stat-label">بدون توكن إشعارات</div>
              <div className="adm-stat-value" style={{ color: '#c0392b' }}>
                {pushHealth?.missingPushCount ?? '—'}
              </div>
            </div>
            <button type="button" className="adm-btn" onClick={() => void refreshPushHealth()}>
              تحديث
            </button>
          </div>
          <p style={{ color: 'var(--adm-muted)', marginBottom: 12 }}>
            الكباتن المتصلون بلا توكن FCM لن يستلموا طلبات الدفع فوراً — أصلح الجهاز أو أعد ربط الإشعارات.
          </p>
          <div className="adm-table-wrap">
            <table className="adm-table">
              <thead>
                <tr>
                  <th>الاسم</th>
                  <th>الهاتف</th>
                  <th>النوع</th>
                  <th>التوكنات</th>
                  <th>المنصات</th>
                  <th>آخر تحديث</th>
                  <th>الحالة</th>
                </tr>
              </thead>
              <tbody>
                {(pushHealth?.online ?? []).map((d) => (
                  <tr
                    key={d.phone}
                    style={
                      d.hasPushToken
                        ? undefined
                        : { background: 'rgba(192, 57, 43, 0.08)' }
                    }
                  >
                    <td>{d.name || '—'}</td>
                    <td dir="ltr">{d.phone}</td>
                    <td>{d.taxiType || '—'}</td>
                    <td>{d.tokenCount}</td>
                    <td dir="ltr">{d.platforms?.length ? d.platforms.join(', ') : '—'}</td>
                    <td>{d.updatedAt ? formatAdminDateTime(d.updatedAt) : '—'}</td>
                    <td style={{ color: d.hasPushToken ? 'var(--adm-ok, #27ae60)' : '#c0392b' }}>
                      {d.hasPushToken ? 'جاهز' : 'بدون إشعارات'}
                    </td>
                  </tr>
                ))}
                {(pushHealth?.online?.length ?? 0) === 0 && (
                  <tr>
                    <td colSpan={7} style={{ color: 'var(--adm-muted)' }}>
                      لا يوجد كباتن متصلون الآن
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        </div>
      )}
    </div>
  );
}
