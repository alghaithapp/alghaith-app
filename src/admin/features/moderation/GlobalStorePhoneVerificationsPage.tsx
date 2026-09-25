import React, { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  loadGlobalStorePhoneVerifications,
  markGlobalStorePhoneVerificationSent,
} from '../../../admin-api';
import type { GlobalStorePhoneVerificationRequest } from '../../../admin-types';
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
        <h2 style={{ margin: 0 }}>توثيق أرقام متاجر التسوق من الخارج</h2>
        <span className="adm-badge adm-badge-warning">{data.length} طلب</span>
      </div>

      <div className="adm-card" style={{ marginBottom: 16 }}>
        <p className="adm-item-card-desc" style={{ margin: 0 }}>
          أرسل الرمز لصاحب المتجر عبر واتساب أو الاتصال. لا يوجد إرسال تلقائي عبر OTPIQ.
          الرمز صالح لمدة محدودة، ويُستخدم مرة واحدة فقط.
        </p>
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
    </div>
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
