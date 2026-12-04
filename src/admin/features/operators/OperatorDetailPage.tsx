import React, { useMemo, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  deleteAdminAccount,
  deleteDriverAccount,
  loadBlockedOperatorPhones,
  loadCouriers,
  loadDrivers,
  rejectCourierApplication,
  rejectDriverApplication,
  setOperatorPhoneBlocked,
  suspendAdminAccount,
  toggleCourierApproval,
  toggleDriverApproval,
} from '../../../admin-api';
import type { CourierSummary, DriverSummary } from '../../../admin-types';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { formatAdminDateTime } from '../../utils/formatNumbers';
import { googleMapsPinUrl, isValidMapCoord } from '../../utils/googleMaps';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import { OperatorDocumentsPanel } from './OperatorDocumentsPanel';
import {
  ApprovalStatusBadge,
  OperatorAvatar,
  taxiTypeLabel,
  type OperatorKind,
} from './operatorUtils';

type Props = {
  kind: OperatorKind;
};

export function OperatorDetailPage({ kind }: Props) {
  const { phone = '' } = useParams();
  const operatorPhone = decodeURIComponent(phone);
  const token = useAdminToken();
  const { hasPermission } = useAuth();
  const navigate = useNavigate();
  const qc = useQueryClient();
  const [rejectMessage, setRejectMessage] = useState('');
  const isDriver = kind === 'driver';
  const basePath = isDriver ? '/admin/drivers' : '/admin/couriers';
  const queryKey = isDriver ? 'drivers' : 'couriers';

  const { data = [], isLoading, error } = useQuery<DriverSummary[] | CourierSummary[]>({
    queryKey: [queryKey],
    queryFn: () => (isDriver ? loadDrivers(token) : loadCouriers(token)),
    refetchOnMount: 'always',
    refetchInterval: 15_000,
  });

  const row = useMemo(
    () => data.find((item) => item.phone === operatorPhone),
    [data, operatorPhone],
  );

  const invalidate = () => {
    qc.invalidateQueries({ queryKey: [queryKey] });
  };

  const approveMut = useMutation({
    mutationFn: (isApproved: boolean) =>
      isDriver
        ? toggleDriverApproval(token, operatorPhone, isApproved)
        : toggleCourierApproval(token, operatorPhone, isApproved),
    onSuccess: invalidate,
  });

  const rejectMut = useMutation({
    mutationFn: (message: string) =>
      isDriver
        ? rejectDriverApplication(token, operatorPhone, message)
        : rejectCourierApplication(token, operatorPhone, message),
    onSuccess: () => {
      setRejectMessage('');
      invalidate();
    },
  });

  const suspendMut = useMutation({
    mutationFn: (isSuspended: boolean) => suspendAdminAccount(token, operatorPhone, isSuspended),
    onSuccess: invalidate,
  });

  const { data: blockedPhones = [] } = useQuery({
    queryKey: ['blocked-operator-phones'],
    queryFn: () => loadBlockedOperatorPhones(token),
    enabled: hasPermission('canSuspend'),
  });
  const blockedEntry = useMemo(() => {
    const key = operatorPhone.replace(/\D/g, '').slice(-10);
    return blockedPhones.find((item) => item.phone.replace(/\D/g, '').slice(-10) === key);
  }, [blockedPhones, operatorPhone]);

  const blockMut = useMutation({
    mutationFn: ({ blocked, reason }: { blocked: boolean; reason?: string }) =>
      setOperatorPhoneBlocked(token, operatorPhone, blocked, reason),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['blocked-operator-phones'] }),
  });

  const deleteMut = useMutation({
    mutationFn: () =>
      isDriver
        ? deleteDriverAccount(token, operatorPhone)
        : deleteAdminAccount(token, operatorPhone),
    onSuccess: () => navigate(basePath),
  });

  if (isLoading) return <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>;
  if (error || !row) {
    return <p className="adm-error">{error instanceof Error ? error.message : 'غير موجود'}</p>;
  }

  const driver = row as DriverSummary;
  const courier = row as CourierSummary;
  const isApproved = row.isApproved || row.approvalStatus === 'approved';

  return (
    <div>
      <div className="adm-page-header">
        <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
          <OperatorAvatar row={row} />
          <div>
            <h1 style={{ margin: 0 }}>{row.name || operatorPhone}</h1>
            <div style={{ marginTop: 6 }}>
              <ApprovalStatusBadge row={row} />
            </div>
          </div>
        </div>
        <div className="adm-contact-actions">
          <WhatsAppButton
            phones={[row.contactPhone, row.phone]}
            role={isDriver ? 'driver' : 'courier'}
            displayName={row.name}
            size="md"
            label="تواصل واتساب"
          />
          <Link to={basePath} className="adm-btn adm-btn-secondary">
            رجوع
          </Link>
        </div>
      </div>

      <div className="adm-card" style={{ marginBottom: 16 }}>
        <h3 style={{ marginTop: 0 }}>المعلومات</h3>
        <div className="adm-grid adm-grid-2">
          <div>
            <span className="adm-stat-label">الهاتف</span>
            <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
              <span dir="ltr">{row.phone}</span>
              <WhatsAppButton
                phones={[row.phone]}
                role={isDriver ? 'driver' : 'courier'}
                displayName={row.name}
              />
            </div>
          </div>
          <div>
            <span className="adm-stat-label">هاتف التواصل</span>
            <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
              <span dir="ltr">{row.contactPhone || '—'}</span>
              {row.contactPhone ? (
                <WhatsAppButton
                  phones={[row.contactPhone]}
                  role={isDriver ? 'driver' : 'courier'}
                  displayName={row.name}
                />
              ) : null}
            </div>
          </div>
          {isDriver ? (
            <>
              <div>
                <span className="adm-stat-label">نوع التكسي</span>
                <div>{taxiTypeLabel(driver.taxiType)}</div>
              </div>
              <div>
                <span className="adm-stat-label">المركبة</span>
                <div>{driver.vehicle || '—'}</div>
              </div>
              <div>
                <span className="adm-stat-label">رقم اللوحة</span>
                <div>{driver.plate || '—'}</div>
              </div>
              <div>
                <span className="adm-stat-label">المنطقة</span>
                <div>{driver.area || '—'}</div>
              </div>
              <div>
                <span className="adm-stat-label">المختار</span>
                <div>{driver.mukhtarName || '—'}</div>
              </div>
              <div>
                <span className="adm-stat-label">الموقع الحالي</span>
                <div>
                  {isValidMapCoord(driver.lastLat, driver.lastLng) &&
                  driver.lastLat &&
                  driver.lastLng ? (
                    <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                      <a
                        className="adm-btn adm-btn-sm adm-btn-primary"
                        href={driver.mapsUrl || googleMapsPinUrl(driver.lastLat, driver.lastLng)}
                        target="_blank"
                        rel="noopener noreferrer"
                        style={{ textDecoration: 'none', width: 'fit-content' }}
                      >
                        فتح الموقع على الخريطة
                      </a>
                      {driver.locationUpdatedAt ? (
                        <span style={{ fontSize: 12, color: 'var(--adm-muted)' }}>
                          آخر تحديث: {formatAdminDateTime(driver.locationUpdatedAt)}
                        </span>
                      ) : null}
                    </div>
                  ) : (
                    <span style={{ color: 'var(--adm-muted)' }}>
                      لا موقع حديث — يظهر عندما يكون الكابتن متصلاً في تطبيق التكسي
                    </span>
                  )}
                </div>
              </div>
            </>
          ) : (
            <>
              <div>
                <span className="adm-stat-label">عنوان السكن</span>
                <div>{courier.homeAddress || '—'}</div>
              </div>
              <div>
                <span className="adm-stat-label">الموقع الحالي</span>
                <div>
                  {isValidMapCoord(courier.lastLat, courier.lastLng) &&
                  courier.lastLat &&
                  courier.lastLng ? (
                    <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                      <a
                        className="adm-btn adm-btn-sm adm-btn-primary"
                        href={courier.mapsUrl || googleMapsPinUrl(courier.lastLat, courier.lastLng)}
                        target="_blank"
                        rel="noopener noreferrer"
                        style={{ textDecoration: 'none', width: 'fit-content' }}
                      >
                        فتح الموقع على الخريطة
                      </a>
                      {courier.locationUpdatedAt ? (
                        <span style={{ fontSize: 12, color: 'var(--adm-muted)' }}>
                          آخر تحديث: {formatAdminDateTime(courier.locationUpdatedAt)}
                        </span>
                      ) : null}
                    </div>
                  ) : (
                    <span style={{ color: 'var(--adm-muted)' }}>لا موقع حديث — يظهر عندما يفتح المندوب تطبيق التوصيل</span>
                  )}
                </div>
              </div>
              <div>
                <span className="adm-stat-label">المختار</span>
                <div>{courier.mukhtarName || '—'}</div>
              </div>
              <div>
                <span className="adm-stat-label">متوسط التقييم</span>
                <div>
                  {courier.rating
                    ? `${courier.rating.toFixed(1)} (${courier.ratingCount ?? 0} تقييم)`
                    : '—'}
                </div>
              </div>
            </>
          )}
          <div>
            <span className="adm-stat-label">متاح للعمل</span>
            <div>{row.available ? 'نعم' : 'لا'}</div>
          </div>
        </div>
        {row.rejectionMessageAr ? (
          <div className="adm-alert adm-alert-error" style={{ marginTop: 16 }}>
            <strong>سبب الرفض:</strong> {row.rejectionMessageAr}
          </div>
        ) : null}
      </div>

      <div className="adm-card" style={{ marginBottom: 16 }}>
        <h3 style={{ marginTop: 0 }}>الصور والمستندات</h3>
        <OperatorDocumentsPanel
          kind={kind}
          row={row}
          canEdit={hasPermission('canApprove')}
        />
      </div>

      {(hasPermission('canApprove') || hasPermission('canSuspend')) && (
        <div className="adm-card">
          <h3 style={{ marginTop: 0 }}>الإجراءات</h3>
          {isDriver && row.isSuspended ? (
            <div className="adm-alert adm-alert-error" style={{ marginBottom: 12 }}>
              هذا الكابتن موقوف: لن تصله طلبات تكسي ولا إشعارات طلبات حتى يُرفع الإيقاف.
            </div>
          ) : null}
          {blockedEntry ? (
            <div className="adm-alert adm-alert-error" style={{ marginBottom: 12 }}>
              هذا الرقم محظور: لا يستطيع تقديم طلب جديد كسائق تكسي أو مندوب
              {blockedEntry.reason ? ` — السبب: ${blockedEntry.reason}` : ''}
              {blockedEntry.blockedAt ? ` (${formatAdminDateTime(blockedEntry.blockedAt)})` : ''}.
            </div>
          ) : null}
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
            {hasPermission('canApprove') &&
              (!isApproved ? (
                <button
                  type="button"
                  className="adm-btn adm-btn-primary"
                  disabled={approveMut.isPending}
                  onClick={() => approveMut.mutate(true)}
                >
                  موافقة
                </button>
              ) : (
                <button
                  type="button"
                  className="adm-btn adm-btn-secondary"
                  disabled={approveMut.isPending}
                  onClick={() => approveMut.mutate(false)}
                >
                  إلغاء الموافقة
                </button>
              ))}
            {hasPermission('canSuspend') && (
              <button
                type="button"
                className={row.isSuspended ? 'adm-btn adm-btn-primary' : 'adm-btn adm-btn-danger'}
                disabled={suspendMut.isPending}
                onClick={() => {
                  const next = !row.isSuspended;
                  const ok = window.confirm(
                    next
                      ? isDriver
                        ? 'تعليق حساب الكابتن؟ لن تصله طلبات ولا إشعارات رحلات حتى ترفع التعليق.'
                        : 'إيقاف هذا الحساب؟'
                      : isDriver
                        ? 'رفع تعليق الكابتن وإعادة إمكانية استقبال الطلبات؟'
                        : 'إلغاء إيقاف الحساب؟',
                  );
                  if (!ok) return;
                  suspendMut.mutate(next);
                }}
              >
                {row.isSuspended
                  ? isDriver
                    ? 'رفع تعليق الكابتن'
                    : 'إلغاء الإيقاف'
                  : isDriver
                    ? 'تعليق الكابتن'
                    : 'إيقاف الحساب'}
              </button>
            )}
            {hasPermission('canSuspend') && (
              <button
                type="button"
                className={blockedEntry ? 'adm-btn adm-btn-secondary' : 'adm-btn adm-btn-danger'}
                disabled={blockMut.isPending}
                onClick={() => {
                  if (blockedEntry) {
                    if (!window.confirm('رفع حظر هذا الرقم والسماح له بالتسجيل من جديد؟')) return;
                    blockMut.mutate({ blocked: false });
                    return;
                  }
                  const reason = window.prompt(
                    'حظر هذا الرقم من تقديم أي طلب جديد كسائق تكسي أو مندوب؟\nاكتب السبب (اختياري):',
                    'تسجيل متكرر',
                  );
                  if (reason === null) return;
                  blockMut.mutate({ blocked: true, reason });
                }}
              >
                {blockedEntry ? 'رفع حظر الرقم' : 'حظر الرقم من التسجيل'}
              </button>
            )}
          </div>
          {hasPermission('canApprove') && !isApproved && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8, maxWidth: 420 }}>
            <input
              className="adm-input"
              placeholder="رسالة الرفض (اختياري)"
              value={rejectMessage}
              onChange={(e) => setRejectMessage(e.target.value)}
            />
            <button
              type="button"
              className="adm-btn adm-btn-danger"
              disabled={rejectMut.isPending}
              onClick={() =>
                rejectMut.mutate(
                  rejectMessage.trim() ||
                    (isDriver
                      ? 'يرجى مراجعة بيانات السائق وإعادة التقديم.'
                      : 'يرجى مراجعة بيانات المندوب وإعادة التقديم.'),
                )
              }
            >
              رفض الطلب
            </button>
          </div>
          )}
        </div>
      )}

      {hasPermission('canDelete') && (
        <div className="adm-card" style={{ marginTop: 16, borderColor: 'var(--adm-danger)' }}>
          <h3 style={{ marginTop: 0, color: 'var(--adm-danger)' }}>منطقة خطرة</h3>
          <p style={{ color: 'var(--adm-muted)', marginTop: 0 }}>
            حذف الحساب نهائياً مع ملف {isDriver ? 'السائق' : 'المندوب'}.
          </p>
          <button
            type="button"
            className="adm-btn adm-btn-danger"
            disabled={deleteMut.isPending}
            onClick={() => {
              if (
                window.confirm(
                  `هل أنت متأكد من حذف ${row.name || operatorPhone} نهائياً؟`,
                )
              ) {
                deleteMut.mutate();
              }
            }}
          >
            حذف الحساب
          </button>
        </div>
      )}
    </div>
  );
}
