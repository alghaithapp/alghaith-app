import React, { useCallback, useEffect, useState } from 'react';
import { Construction, LoaderCircle } from 'lucide-react';
import type { MaintenancePolicy, MaintenanceTargetPlatform } from '../../../admin-types';
import { loadMaintenancePolicy, saveMaintenancePolicy } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';

type Draft = {
  enabled: boolean;
  targetPlatform: MaintenanceTargetPlatform;
  messageAr: string;
  messageEn: string;
  allowAdminBypass: boolean;
};

const DEFAULT_DRAFT: Draft = {
  enabled: false,
  targetPlatform: 'all',
  messageAr:
    'التطبيق قيد الصيانة حالياً. نعمل على حل المشكلة ونعود قريباً. شكراً لصبركم.',
  messageEn: 'The app is under maintenance. We will be back soon.',
  allowAdminBypass: true,
};

const PLATFORM_OPTIONS: Array<{
  value: MaintenanceTargetPlatform;
  label: string;
  hint: string;
}> = [
  {
    value: 'all',
    label: 'آيفون وأندرويد معاً',
    hint: 'تظهر شاشة الصيانة على جميع أجهزة التطبيق.',
  },
  {
    value: 'android',
    label: 'أندرويد فقط',
    hint: 'مستخدمو آيفون يتابعون استخدام التطبيق بشكل طبيعي.',
  },
  {
    value: 'ios',
    label: 'آيفون فقط',
    hint: 'مستخدمو أندرويد يتابعون استخدام التطبيق بشكل طبيعي.',
  },
];

function normalizeTargetPlatform(value: unknown): MaintenanceTargetPlatform {
  const raw = String(value ?? 'all').trim().toLowerCase();
  if (raw === 'android' || raw === 'ios') return raw;
  return 'all';
}

export function MaintenancePage() {
  const token = useAdminToken();
  const [policy, setPolicy] = useState<MaintenancePolicy | null>(null);
  const [draft, setDraft] = useState<Draft | null>(null);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = await loadMaintenancePolicy(token);
      setPolicy(data);
      setDraft({
        enabled: Boolean(data.enabled),
        targetPlatform: normalizeTargetPlatform(data.targetPlatform),
        messageAr: data.messageAr || DEFAULT_DRAFT.messageAr,
        messageEn: data.messageEn || DEFAULT_DRAFT.messageEn,
        allowAdminBypass: data.allowAdminBypass !== false,
      });
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذر تحميل إعدادات الصيانة.');
      setDraft(DEFAULT_DRAFT);
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const onSave = async () => {
    if (!draft) return;
    setSaving(true);
    setError('');
    setSuccess('');
    try {
      const res = await saveMaintenancePolicy(token, {
        enabled: draft.enabled,
        targetPlatform: draft.targetPlatform,
        messageAr: draft.messageAr.trim(),
        messageEn: draft.messageEn.trim(),
        allowAdminBypass: draft.allowAdminBypass,
      });
      const saved = (res.policy ?? res) as MaintenancePolicy;
      setPolicy(saved);
      setDraft({
        enabled: Boolean(saved.enabled),
        targetPlatform: normalizeTargetPlatform(saved.targetPlatform),
        messageAr: saved.messageAr || draft.messageAr,
        messageEn: saved.messageEn || draft.messageEn,
        allowAdminBypass: saved.allowAdminBypass !== false,
      });

      const notify = res.notification as
        | { sent?: number; inAppCount?: number; error?: string; message?: string }
        | null
        | undefined;
      if (res.enabledChanged) {
        if (notify?.error) {
          setSuccess(
            draft.enabled
              ? 'تم تفعيل الصيانة، لكن فشل إرسال الإشعار للجميع.'
              : 'تم إيقاف الصيانة، لكن فشل إرسال إشعار العودة للخدمة.',
          );
          setError(String(notify.error));
        } else {
          const sent = Number(notify?.sent ?? 0);
          const inApp = Number(notify?.inAppCount ?? 0);
          setSuccess(
            draft.enabled
              ? `تم تفعيل وضع الصيانة وإرسال إشعار للمستخدمين (دفع: ${sent} / داخل التطبيق: ${inApp}).`
              : `تم إيقاف الصيانة وإرسال إشعار «عاد للخدمة» (دفع: ${sent} / داخل التطبيق: ${inApp}).`,
          );
        }
      } else {
        setSuccess('تم حفظ إعدادات الصيانة.');
      }
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل حفظ إعدادات الصيانة.');
    } finally {
      setSaving(false);
    }
  };

  return (
    <div style={{ maxWidth: 720 }}>
      <div className="adm-page-header">
        <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
          <div
            style={{
              width: 48,
              height: 48,
              borderRadius: 14,
              background: 'var(--adm-surface-2)',
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
            }}
          >
            <Construction size={24} />
          </div>
          <div>
            <h1 style={{ margin: 0 }}>وضع صيانة التطبيق</h1>
            <p style={{ margin: '4px 0 0', color: 'var(--adm-muted)', fontSize: '0.9rem' }}>
              عند التفعيل تظهر للمستخدمين شاشة صيانة ويُرسل إشعار للجميع. عند الإيقاف يُرسل إشعار بعودة الخدمة.
            </p>
          </div>
        </div>
      </div>

      {loading || !draft ? (
        <div className="adm-card" style={{ display: 'flex', gap: 10, alignItems: 'center' }}>
          <LoaderCircle className="spin" size={20} />
          <span>جاري التحميل...</span>
        </div>
      ) : (
        <div className="adm-card">
          {draft.enabled && (
            <p
              className="adm-badge adm-badge-warning"
              style={{ display: 'inline-block', marginBottom: 16 }}
            >
              الصيانة مفعّلة —{' '}
              {PLATFORM_OPTIONS.find((item) => item.value === draft.targetPlatform)?.label ??
                'جميع الأجهزة'}
            </p>
          )}

          <label className="adm-field" style={{ display: 'block', marginBottom: 16 }}>
            <span className="adm-stat-label">تفعيل وضع الصيانة</span>
            <div style={{ marginTop: 8, display: 'flex', alignItems: 'center', gap: 10 }}>
              <input
                type="checkbox"
                checked={draft.enabled}
                onChange={(e) => setDraft({ ...draft, enabled: e.target.checked })}
              />
              <span>{draft.enabled ? 'مفعّل' : 'متوقف'}</span>
            </div>
            <p style={{ margin: '6px 0 0', color: 'var(--adm-muted)', fontSize: '0.85rem' }}>
              عند الحفظ مع التفعيل تُحجب الأجهزة المختارة فوراً ويصل إشعار push للمنصة المحددة.
            </p>
          </label>

          {draft.enabled && (
            <fieldset
              className="adm-field"
              style={{
                display: 'block',
                marginBottom: 16,
                border: '1px solid var(--adm-border, #e5e7eb)',
                borderRadius: 12,
                padding: '12px 14px',
              }}
            >
              <legend className="adm-stat-label" style={{ padding: '0 6px' }}>
                المنصة المستهدفة
              </legend>
              <div style={{ display: 'grid', gap: 10, marginTop: 8 }}>
                {PLATFORM_OPTIONS.map((option) => (
                  <label
                    key={option.value}
                    style={{
                      display: 'flex',
                      gap: 10,
                      alignItems: 'flex-start',
                      cursor: 'pointer',
                    }}
                  >
                    <input
                      type="radio"
                      name="maintenance-target-platform"
                      checked={draft.targetPlatform === option.value}
                      onChange={() =>
                        setDraft({ ...draft, targetPlatform: option.value })
                      }
                      style={{ marginTop: 4 }}
                    />
                    <span>
                      <strong style={{ display: 'block', fontSize: '0.95rem' }}>
                        {option.label}
                      </strong>
                      <span style={{ color: 'var(--adm-muted)', fontSize: '0.85rem' }}>
                        {option.hint}
                      </span>
                    </span>
                  </label>
                ))}
              </div>
            </fieldset>
          )}

          <label className="adm-field" style={{ display: 'block', marginBottom: 16 }}>
            <span className="adm-stat-label">رسالة شاشة الصيانة (عربي)</span>
            <textarea
              className="adm-textarea"
              rows={4}
              value={draft.messageAr}
              onChange={(e) => setDraft({ ...draft, messageAr: e.target.value })}
              style={{ width: '100%', marginTop: 8 }}
            />
          </label>

          <label className="adm-field" style={{ display: 'block', marginBottom: 16 }}>
            <span className="adm-stat-label">الرسالة (إنجليزي — اختياري)</span>
            <textarea
              className="adm-textarea"
              rows={3}
              value={draft.messageEn}
              onChange={(e) => setDraft({ ...draft, messageEn: e.target.value })}
              style={{ width: '100%', marginTop: 8 }}
            />
          </label>

          <label className="adm-field" style={{ display: 'block', marginBottom: 16 }}>
            <span className="adm-stat-label">السماح للمشرفين بتجاوز الصيانة</span>
            <div style={{ marginTop: 8, display: 'flex', alignItems: 'center', gap: 10 }}>
              <input
                type="checkbox"
                checked={draft.allowAdminBypass}
                onChange={(e) =>
                  setDraft({ ...draft, allowAdminBypass: e.target.checked })
                }
              />
              <span>{draft.allowAdminBypass ? 'مسموح' : 'غير مسموح'}</span>
            </div>
            <p style={{ margin: '6px 0 0', color: 'var(--adm-muted)', fontSize: '0.85rem' }}>
              يفيدك لاختبار التطبيق بحساب مشرف أثناء الصيانة دون إيقاف الوضع للجميع.
            </p>
          </label>

          {policy?.updatedAt && (
            <p style={{ color: 'var(--adm-muted)', fontSize: '0.85rem', marginBottom: 16 }}>
              آخر تحديث: {new Date(policy.updatedAt).toLocaleString('en-GB', {
                timeZone: 'Asia/Baghdad',
                numberingSystem: 'latn',
              })}
            </p>
          )}

          {error && <p className="adm-error">{error}</p>}
          {success && (
            <p style={{ color: 'var(--adm-success, #15803d)', marginBottom: 12 }}>{success}</p>
          )}

          <button
            type="button"
            className={`adm-btn ${draft.enabled ? 'adm-btn-danger' : 'adm-btn-primary'}`}
            disabled={saving}
            onClick={() => void onSave()}
          >
            {saving
              ? 'جاري الحفظ والإشعار...'
              : draft.enabled
                ? 'تفعيل الصيانة وإشعار الجميع'
                : 'حفظ / إيقاف الصيانة وإشعار العودة'}
          </button>
        </div>
      )}
    </div>
  );
}
