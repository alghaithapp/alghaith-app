import React, { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  loadAuthPhoneVerifications,
  loadGlobalStorePhoneVerifications,
  loadUnverifiedGlobalStores,
  markAuthPhoneVerificationSent,
  markGlobalStorePhoneVerificationSent,
  verifyGlobalStorePhone,
} from '../../../admin-api';
import type {
  AuthPhoneVerificationRequest,
  GlobalStorePhoneVerificationRequest,
  UnverifiedGlobalStore,
} from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';

/**
 * طلبات توثيق أرقام متاجر التسوق من الخارج.
 * الكود لا يرسل عبر OTPIQ؛ يعرض هنا ليرسله الأدمن لصاحب المتجر يدوياً.
 */
export function GlobalStorePhoneVerificationsPage() {
  const token = useAdminToken();
  const queryClient = useQueryClient();
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const { data = [], isLoading } = useQuery({
    queryKey: ['global-store-phone-verifications'],
    queryFn: () => loadGlobalStorePhoneVerifications(token),
    refetchOnMount: 'always',
  });

  const { data: unverifiedStores = [], isLoading: storesLoading } = useQuery({
    queryKey: ['unverified-global-stores'],
    queryFn: () => loadUnverifiedGlobalStores(token),
    refetchOnMount: 'always',
  });

  const verifyMutation = useMutation({
    mutationFn: (storeId: string) => verifyGlobalStorePhone(token, storeId),
    onSuccess: () => {
      setError(null);
      setNotice('تم توثيق المتجر — ظاهر الآن للزبائن ويستطيع صاحبه إضافة المنتجات.');
      queryClient.invalidateQueries({ queryKey: ['unverified-global-stores'] });
      queryClient.invalidateQueries({ queryKey: ['global-store-phone-verifications'] });
    },
    onError: (mutationError) => {
      setNotice(null);
      setError(mutationError instanceof Error ? mutationError.message : 'تعذّر توثيق المتجر.');
    },
  });

  const sentMutation = useMutation({
    mutationFn: (requestId: string) => markGlobalStorePhoneVerificationSent(token, requestId),
    onSuccess: () => {
      setError(null);
      setNotice('تم تسجيل إرسال الرمز. سيبقى الطلب معروضاً حتى يدخله صاحب المتجر.');
      queryClient.invalidateQueries({ queryKey: ['global-store-phone-verifications'] });
    },
    onError: (mutationError) => {
      setNotice(null);
      setError(mutationError instanceof Error ? mutationError.message : 'تعذّر تسجيل الإرسال.');
    },
  });

  const { data: authData = [], isLoading: authLoading } = useQuery({
    queryKey: ['auth-phone-verifications'],
    queryFn: () => loadAuthPhoneVerifications(token),
    refetchOnMount: 'always',
  });

  const authSentMutation = useMutation({
    mutationFn: (requestId: string) => markAuthPhoneVerificationSent(token, requestId),
    onSuccess: () => {
      setError(null);
      setNotice('تم تسجيل إرسال كود الدخول. سيبقى الطلب معروضاً حتى يدخله المستخدم.');
      queryClient.invalidateQueries({ queryKey: ['auth-phone-verifications'] });
    },
    onError: (mutationError) => {
      setNotice(null);
      setError(mutationError instanceof Error ? mutationError.message : 'تعذّر تسجيل الإرسال.');
    },
  });

  async function copyValue(value: string, label: string) {
    try {
      await navigator.clipboard.writeText(value);
      setError(null);
      setNotice(`تم نسخ ${label}.`);
    } catch {
      setNotice(null);
      setError('تعذّر النسخ. انسخ القيمة يدوياً.');
    }
  }

  return (
    <div>
      <div className="adm-page-header">
        <h2 style={{ margin: 0 }}>توثيق أرقام المتاجر وأكواد الدخول اليدوية</h2>
        <span className="adm-badge adm-badge-warning">{data.length + authData.length + unverifiedStores.length} طلب</span>
      </div>

      <div className="adm-card" style={{ marginBottom: 16 }}>
        <p className="adm-item-card-desc" style={{ margin: 0 }}>
          المتاجر المسجلة حديثاً تظهر أدناه — اضغط «توثيق مباشر» لتفعيلها فوراً بدون تبادل كود مع صاحبها.
          أسفلها طلبات الأكواد وأكواد الدخول اليدوية للأرقام التي تبدأ بـ 09.
        </p>
      </div>

      <div className="adm-section-title" style={{ margin: '0 0 12px' }}>
        متاجر بانتظار التوثيق ({unverifiedStores.length})
      </div>
      {storesLoading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : unverifiedStores.length === 0 ? (
        <div className="adm-card" style={{ marginBottom: 16 }}>
          <p style={{ margin: 0, color: 'var(--adm-muted)' }}>كل المتاجر موثّقة — لا يوجد شيء بانتظارك.</p>
        </div>
      ) : (
        <div className="adm-stack-list" style={{ marginBottom: 16 }}>
          {unverifiedStores.map((store) => (
            <UnverifiedStoreCard
              key={store.id}
              store={store}
              busy={verifyMutation.isPending}
              onVerify={() => verifyMutation.mutate(store.id)}
            />
          ))}
        </div>
      )}

      <div className="adm-section-title" style={{ margin: '28px 0 12px' }}>
        طلبات أكواد التوثيق
      </div>

      {notice ? <div className="adm-alert adm-alert-success" style={{ marginBottom: 16 }}>{notice}</div> : null}
      {error ? <div className="adm-alert adm-alert-error" style={{ marginBottom: 16 }}>{error}</div> : null}

      {isLoading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : data.length === 0 ? (
        <div className="adm-card">
          <p style={{ margin: 0, color: 'var(--adm-muted)' }}>لا توجد طلبات توثيق أرقام حالياً.</p>
        </div>
      ) : (
        <div className="adm-stack-list">
          {data.map((item) => (
            <VerificationCard
              key={item.id}
              item={item}
              busy={sentMutation.isPending}
              onCopyPhone={() => copyValue(item.phone, 'رقم المتجر')}
              onCopyCode={() => copyValue(item.code, 'رمز التحقق')}
              onMarkSent={() => sentMutation.mutate(item.id)}
            />
          ))}
        </div>
      )}

      <div className="adm-section-title" style={{ margin: '28px 0 12px' }}>
        أكواد الدخول اليدوية للأرقام التي تبدأ بـ 09
      </div>
      {authLoading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري تحميل أكواد الدخول...</p>
      ) : authData.length === 0 ? (
        <div className="adm-card">
          <p style={{ margin: 0, color: 'var(--adm-muted)' }}>لا توجد أكواد دخول يدوية حالياً.</p>
        </div>
      ) : (
        <div className="adm-stack-list">
          {authData.map((item) => (
            <AuthCodeCard
              key={item.id}
              item={item}
              busy={authSentMutation.isPending}
              onCopyPhone={() => copyValue(item.phoneDisplay, 'رقم المستخدم')}
              onCopyCode={() => copyValue(item.code, 'كود الدخول')}
              onMarkSent={() => authSentMutation.mutate(item.id)}
            />
          ))}
        </div>
      )}
    </div>
  );
}

function UnverifiedStoreCard({
  store,
  busy,
  onVerify,
}: {
  store: UnverifiedGlobalStore;
  busy: boolean;
  onVerify: () => void;
}) {
  return (
    <article className="adm-item-card">
      <div className="adm-item-card-head">
        <div className="adm-item-card-body">
          <h3 className="adm-item-card-title">{store.storeName || 'متجر بدون اسم'}</h3>
          <p className="adm-item-card-desc" dir="ltr" style={{ fontSize: 18, fontWeight: 800 }}>
            {store.whatsapp || store.phone || store.ownerPhone}
          </p>
          <p className="adm-item-card-desc" dir="ltr">
            المالك: {store.ownerPhone}
          </p>
        </div>
        <div style={{ textAlign: 'left' }}>
          <div className="adm-badge adm-badge-warning">بانتظار التوثيق</div>
        </div>
      </div>

      <div className="adm-item-card-meta">
        <span>سُجّل: {new Date(store.createdAt).toLocaleString('ar')}</span>
      </div>

      <div className="adm-contact-actions" style={{ marginTop: 12 }}>
        <button
          className="adm-btn adm-btn-primary"
          type="button"
          disabled={busy}
          onClick={onVerify}
        >
          توثيق مباشر
        </button>
      </div>
    </article>
  );
}

function VerificationCard({
  item,
  busy,
  onCopyPhone,
  onCopyCode,
  onMarkSent,
}: {
  item: GlobalStorePhoneVerificationRequest;
  busy: boolean;
  onCopyPhone: () => void;
  onCopyCode: () => void;
  onMarkSent: () => void;
}) {
  const expiresAt = new Date(item.expiresAt);
  const expired = Number.isFinite(expiresAt.getTime()) && expiresAt.getTime() <= Date.now();

  return (
    <article className="adm-item-card">
      <div className="adm-item-card-head">
        <div className="adm-item-card-body">
          <h3 className="adm-item-card-title">{item.storeName || 'متجر بدون اسم'}</h3>
          <p className="adm-item-card-desc" dir="ltr" style={{ fontSize: 18, fontWeight: 800 }}>
            {item.phone}
          </p>
        </div>
        <div style={{ textAlign: 'left' }}>
          <div className="adm-badge adm-badge-warning" dir="ltr" style={{ fontSize: 22, letterSpacing: 3 }}>
            {item.code}
          </div>
          <div style={{ fontSize: 11, color: 'var(--adm-muted)', marginTop: 4 }}>
            المحاولات: {item.attempts}/{item.maxAttempts}
          </div>
        </div>
      </div>

      <div className="adm-item-card-meta">
        <span>الحالة: {expired ? 'منتهي' : 'بانتظار الإدخال'}</span>
        <span>ينتهي: {new Date(item.expiresAt).toLocaleString('ar')}</span>
        {item.sentAt ? <span>تم تسجيل الإرسال: {new Date(item.sentAt).toLocaleString('ar')}</span> : null}
      </div>

      <div className="adm-contact-actions" style={{ marginTop: 12 }}>
        <button className="adm-btn adm-btn-secondary" type="button" onClick={onCopyPhone}>
          نسخ الرقم
        </button>
        <button className="adm-btn adm-btn-secondary" type="button" onClick={onCopyCode}>
          نسخ الرمز
        </button>
        <button className="adm-btn adm-btn-primary" type="button" disabled={busy || expired} onClick={onMarkSent}>
          تسجيل أنني أرسلت الرمز
        </button>
      </div>
    </article>
  );
}

function AuthCodeCard({
  item,
  busy,
  onCopyPhone,
  onCopyCode,
  onMarkSent,
}: {
  item: AuthPhoneVerificationRequest;
  busy: boolean;
  onCopyPhone: () => void;
  onCopyCode: () => void;
  onMarkSent: () => void;
}) {
  const expiresAt = new Date(item.expiresAt);
  const expired = Number.isFinite(expiresAt.getTime()) && expiresAt.getTime() <= Date.now();

  return (
    <article className="adm-item-card">
      <div className="adm-item-card-head">
        <div className="adm-item-card-body">
          <h3 className="adm-item-card-title">كود دخول يدوي</h3>
          <p className="adm-item-card-desc" dir="ltr" style={{ fontSize: 18, fontWeight: 800 }}>
            {item.phoneDisplay}
          </p>
          <p className="adm-item-card-desc">القناة المختارة: {item.channel === 'whatsapp' ? 'واتساب' : 'SMS'}</p>
        </div>
        <div style={{ textAlign: 'left' }}>
          <div className="adm-badge adm-badge-warning" dir="ltr" style={{ fontSize: 22, letterSpacing: 3 }}>
            {item.code}
          </div>
          <div style={{ fontSize: 11, color: 'var(--adm-muted)', marginTop: 4 }}>
            المحاولات: {item.attempts}/{item.maxAttempts}
          </div>
        </div>
      </div>

      <div className="adm-item-card-meta">
        <span>الحالة: {expired ? 'منتهي' : 'بانتظار الإدخال'}</span>
        <span>ينتهي: {new Date(item.expiresAt).toLocaleString('ar')}</span>
        {item.sentAt ? <span>تم تسجيل الإرسال: {new Date(item.sentAt).toLocaleString('ar')}</span> : null}
      </div>

      <div className="adm-contact-actions" style={{ marginTop: 12 }}>
        <button className="adm-btn adm-btn-secondary" type="button" onClick={onCopyPhone}>
          نسخ الرقم
        </button>
        <button className="adm-btn adm-btn-secondary" type="button" onClick={onCopyCode}>
          نسخ الكود
        </button>
        <button className="adm-btn adm-btn-primary" type="button" disabled={busy || expired} onClick={onMarkSent}>
          تسجيل أنني أرسلت الكود
        </button>
      </div>
    </article>
  );
}
