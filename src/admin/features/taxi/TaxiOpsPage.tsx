import React, { useCallback, useEffect, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import {
  adminCancelTaxiTrip,
  adminCompleteTaxiTrip,
  loadAdminTaxiTripsFiltered,
  loadTaxiComplaints,
  loadTaxiDriversPushHealth,
  loadTaxiPricing,
  resolveTaxiComplaint,
  saveTaxiPricing,
} from '../../../admin-api';
import type { AdminTaxiComplaint, AdminTaxiTrip } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { formatAdminDateTime, formatAdminMoney } from '../../utils/formatNumbers';

const TRIGGER_LABELS: Record<string, string> = {
  create: 'طلب جديد',
  transfer: 'تحويل الرحلة',
  reject_rematch: 'بحث بديل بعد الرفض',
};

const TIER_LABELS: Record<string, string> = {
  nearby: 'قريب',
  active_online: 'متصل الآن',
  fallback_type: 'نوع بديل',
};

const DELIVERY_LABELS: Record<string, string> = {
  attempted: 'تم الإرسال',
  no_token: 'بدون توكن',
};

function phoneDigits(value?: string | null) {
  return String(value || '').replace(/\D/g, '').slice(-10);
}

function phonesMatch(a?: string | null, b?: string | null) {
  const left = phoneDigits(a);
  const right = phoneDigits(b);
  return Boolean(left && right && left === right);
}

function whatsappHref(phone?: string | null, requestNumber?: string) {
  const digits = String(phone || '').replace(/\D/g, '');
  if (!digits) return null;
  const number = digits.startsWith('964') ? digits : `964${digits.slice(-10)}`;
  const message = requestNumber
    ? encodeURIComponent(`السلام عليكم، بخصوص طلب التكسي ${requestNumber}`)
    : '';
  return `https://wa.me/${number}${message ? `?text=${message}` : ''}`;
}

function WhatsAppButton({
  phone,
  requestNumber,
  label,
}: {
  phone?: string | null;
  requestNumber?: string;
  label: string;
}) {
  const href = whatsappHref(phone, requestNumber);
  if (!href) return null;
  return (
    <a
      href={href}
      target="_blank"
      rel="noreferrer"
      title={label}
      style={{
        display: 'inline-flex',
        alignItems: 'center',
        gap: 4,
        marginInlineStart: 6,
        padding: '2px 8px',
        borderRadius: 6,
        fontSize: 11,
        fontWeight: 700,
        color: '#fff',
        background: '#25D366',
        textDecoration: 'none',
        whiteSpace: 'nowrap',
      }}
    >
      <svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor" aria-hidden>
        <path d="M17.472 14.382c-.297-.149-1.758-.867-2.03-.967-.273-.099-.471-.148-.67.15-.197.297-.767.966-.94 1.164-.173.199-.347.223-.644.075-.297-.15-1.255-.463-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.297-.347.446-.52.149-.174.198-.298.297-.497.1-.198.05-.371-.025-.52-.075-.149-.669-1.612-.916-2.207-.242-.579-.487-.5-.669-.51-.173-.008-.371-.01-.57-.01-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.096 3.2 5.077 4.487.709.306 1.262.489 1.694.625.712.227 1.36.195 1.871.118.571-.085 1.758-.719 2.006-1.413.248-.694.248-1.289.173-1.413-.074-.124-.272-.198-.57-.347m-5.421 7.403h-.004a9.87 9.87 0 01-5.031-1.378l-.361-.214-3.741.982.998-3.648-.235-.374a9.86 9.86 0 01-1.51-5.26c.001-5.45 4.436-9.884 9.888-9.884 2.64 0 5.122 1.03 6.988 2.898a9.825 9.825 0 012.893 6.994c-.003 5.45-4.437 9.884-9.885 9.884m8.413-18.297A11.815 11.815 0 0012.05 0C5.495 0 .16 5.335.157 11.892c0 2.096.547 4.142 1.588 5.945L.057 24l6.305-1.654a11.882 11.882 0 005.683 1.448h.005c6.554 0 11.89-5.335 11.893-11.893a11.821 11.821 0 00-3.48-8.413z" />
      </svg>
      {label}
    </a>
  );
}

export function TaxiOpsPage() {
  const token = useAdminToken();
  const [params] = useSearchParams();
  const [tab, setTab] = useState<'trips' | 'complaints' | 'pricing' | 'push'>('trips');
  const [trips, setTrips] = useState<AdminTaxiTrip[]>([]);
  const [complaints, setComplaints] = useState<AdminTaxiComplaint[]>([]);
  const [complaintsPage, setComplaintsPage] = useState(1);
  const [complaintsTotal, setComplaintsTotal] = useState(0);
  const [status, setStatus] = useState('');
  const [phone, setPhone] = useState(params.get('phone') || '');
  const [requestId, setRequestId] = useState(params.get('id') || '');
  const [pricingText, setPricingText] = useState('{}');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [busyId, setBusyId] = useState('');
  const [expandedTripId, setExpandedTripId] = useState('');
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
      const result = await loadTaxiComplaints(token, complaintsPage, 25);
      setComplaints(result.items);
      setComplaintsTotal(result.total);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل الشكاوى');
    } finally {
      setLoading(false);
    }
  }, [token, complaintsPage]);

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
                    <th>النوع</th>
                    <th>الزبون</th>
                    <th>الكابتن</th>
                    <th>المسار</th>
                    <th>الحالة</th>
                    <th>الأجرة</th>
                    <th>الإشعارات</th>
                    <th>إجراءات</th>
                  </tr>
                </thead>
                <tbody>
                  {trips.map((t) => {
                    const audit = Array.isArray(t.driverPushAudit) ? t.driverPushAudit : [];
                    const targetTotal = audit.reduce((sum, wave) => sum + Number(wave.targetCount || 0), 0);
                    const expanded = expandedTripId === t.id;
                    return (
                      <React.Fragment key={t.id}>
                        <tr>
                          <td dir="ltr">{formatAdminDateTime(t.createdAt || t.acceptedAt)}</td>
                          <td dir="ltr">{t.requestNumber || t.id.slice(0, 8)}</td>
                          <td>
                            {t.taxiType === 'wazz'
                              ? '🚙 واز'
                              : t.taxiType === 'tuktuk'
                                ? '🛺 تكتك'
                                : '🚗 اقتصادي'}
                          </td>
                          <td dir="ltr">
                            {t.customerPhone || '—'}
                            <WhatsAppButton
                              phone={t.customerPhone}
                              requestNumber={t.requestNumber}
                              label="مراسلة الزبون"
                            />
                          </td>
                          <td>
                            {t.driverName || t.driverPhone || '—'}
                            <WhatsAppButton
                              phone={t.driverPhone}
                              requestNumber={t.requestNumber}
                              label="مراسلة الكابتن"
                            />
                          </td>
                          <td style={{ maxWidth: 220 }}>
                            {t.pickupAddress} ← {t.dropoffAddress}
                          </td>
                          <td>
                            {t.statusAr || t.statusKey}
                            {t.statusKey === 'cancelled' && t.cancelledBy && (
                              <div style={{ fontSize: 11, color: 'var(--adm-danger)', marginTop: 2 }}>
                                {t.cancelledBy === 'driver'
                                  ? 'ألغاها الكابتن'
                                  : t.cancelledBy === 'customer'
                                    ? 'ألغاها الزبون'
                                    : t.cancelledBy === 'admin'
                                      ? 'ألغتها الإدارة'
                                      : 'إلغاء تلقائي'}
                                {t.cancellationReason ? ` — ${t.cancellationReason}` : ''}
                              </div>
                            )}
                          </td>
                          <td>{formatAdminMoney(t.fare)}</td>
                          <td>
                            {audit.length > 0 ? (
                              <button
                                type="button"
                                className="adm-btn"
                                onClick={() => setExpandedTripId(expanded ? '' : t.id)}
                              >
                                {audit.length} موجة · {targetTotal} كابتن {expanded ? '▲' : '▼'}
                              </button>
                            ) : (
                              <span style={{ color: 'var(--adm-muted)' }}>لا يوجد سجل إشعارات</span>
                            )}
                          </td>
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
                        {expanded && (
                          <tr>
                            <td colSpan={10} style={{ background: 'rgba(0,0,0,0.02)' }}>
                              {audit.map((wave) => (
                                <div key={wave.id} style={{ marginBottom: 12 }}>
                                  <div style={{ fontWeight: 600, marginBottom: 4 }}>
                                    {TRIGGER_LABELS[wave.trigger] || wave.trigger}
                                    {' — '}
                                    {formatAdminDateTime(wave.at)}
                                    {' · نجح: '}
                                    {wave.fcmSent}
                                    {' · فشل: '}
                                    {wave.fcmFailed}
                                  </div>
                                  <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                                    {(wave.targets || []).map((target) => {
                                      const isAccepter = phonesMatch(t.driverPhone, target.phone);
                                      return (
                                        <span
                                          key={`${wave.id}-${target.phone}`}
                                          dir="ltr"
                                          style={{
                                            padding: '2px 8px',
                                            borderRadius: 6,
                                            fontSize: 12,
                                            background: isAccepter
                                              ? 'rgba(39,174,96,0.15)'
                                              : 'rgba(0,0,0,0.05)',
                                            border: isAccepter
                                              ? '1px solid #27ae60'
                                              : '1px solid transparent',
                                          }}
                                        >
                                          {isAccepter ? '✅ ' : ''}
                                          {target.phone}
                                          {' · '}
                                          {TIER_LABELS[target.tier] || target.tier}
                                          {' · '}
                                          {DELIVERY_LABELS[target.deliveryStatus] ||
                                            target.deliveryStatus}
                                        </span>
                                      );
                                    })}
                                  </div>
                                </div>
                              ))}
                            </td>
                          </tr>
                        )}
                      </React.Fragment>
                    );
                  })}
                  {trips.length === 0 && (
                    <tr>
                      <td colSpan={10} style={{ color: 'var(--adm-muted)' }}>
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
            <div style={{ display: 'flex', gap: 8, alignItems: 'center', marginBottom: 12 }}>
              <span style={{ color: 'var(--adm-muted)', fontSize: 13 }}>
                إجمالي الشكاوى: {complaintsTotal}
              </span>
              <button type="button" className="adm-btn" onClick={() => void refreshComplaints()}>
                تحديث
              </button>
            </div>
            <table className="adm-table">
              <thead>
                <tr>
                  <th>الرقم المرجعي</th>
                  <th>الحالة</th>
                  <th>الزبون</th>
                  <th>الكابتن</th>
                  <th>التقييم</th>
                  <th>الشكوى</th>
                  <th>الوقت</th>
                  <th>إجراء</th>
                </tr>
              </thead>
              <tbody>
                {complaints.map((c) => (
                  <tr key={c.id}>
                    <td dir="ltr">{c.refNo || c.id.slice(0, 8)}</td>
                    <td>
                      <span
                        style={{
                          color: c.status === 'open' ? '#c0392b' : 'var(--adm-ok, #27ae60)',
                          fontWeight: 700,
                        }}
                      >
                        {c.status === 'open' ? 'مفتوحة' : 'محلولة'}
                      </span>
                      {c.status === 'resolved' && c.resolutionNote && (
                        <div style={{ fontSize: 11, color: 'var(--adm-muted)' }}>
                          {c.resolutionNote}
                        </div>
                      )}
                    </td>
                    <td dir="ltr">{c.customerPhone || '—'}</td>
                    <td dir="ltr">{c.driverPhone || '—'}</td>
                    <td>{c.rating || '—'}</td>
                    <td style={{ maxWidth: 260 }}>{c.note || '—'}</td>
                    <td>{c.createdAt ? formatAdminDateTime(c.createdAt) : '—'}</td>
                    <td>
                      {c.status === 'open' && (
                        <button
                          type="button"
                          className="adm-btn adm-btn-primary"
                          disabled={busyId === c.id}
                          onClick={() => {
                            const note = window.prompt('ملاحظة الحل') || '';
                            void run(
                              c.id,
                              () => resolveTaxiComplaint(token, c.id, note),
                              refreshComplaints,
                            );
                          }}
                        >
                          حل الشكوى
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
                {complaints.length === 0 && (
                  <tr>
                    <td colSpan={8} style={{ color: 'var(--adm-muted)' }}>
                      لا توجد شكاوى
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
            {complaintsTotal > 25 && (
              <div style={{ display: 'flex', gap: 8, justifyContent: 'center', marginTop: 12 }}>
                <button
                  type="button"
                  className="adm-btn"
                  disabled={complaintsPage <= 1}
                  onClick={() => setComplaintsPage((p) => Math.max(1, p - 1))}
                >
                  السابق
                </button>
                <span style={{ color: 'var(--adm-muted)' }}>صفحة {complaintsPage}</span>
                <button
                  type="button"
                  className="adm-btn"
                  disabled={complaintsPage * 25 >= complaintsTotal}
                  onClick={() => setComplaintsPage((p) => p + 1)}
                >
                  التالي
                </button>
              </div>
            )}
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
