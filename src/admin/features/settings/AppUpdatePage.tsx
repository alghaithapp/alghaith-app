import React, { useCallback, useEffect, useState } from 'react';
import { LoaderCircle, Smartphone } from 'lucide-react';
import type { AppUpdatePolicy, LiveStoreVersionInfo } from '../../../admin-types';
import {
  loadAppUpdatePolicy,
  loadLiveStoreVersions,
  publishAppUpdateFromStore,
  saveAppUpdatePolicy,
} from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';

type Draft = {
  forceUpdateEnabled: boolean;
  minBuildNumber: string;
  minVersionName: string;
  publishedLatestBuildNumber: string;
  publishedLatestVersionName: string;
  messageAr: string;
  optionalUpdateMessageAr: string;
  androidStoreUrl: string;
  iosStoreUrl: string;
};

function toDraft(policy: AppUpdatePolicy): Draft {
  return {
    forceUpdateEnabled: policy.forceUpdateEnabled === true,
    minBuildNumber: String(policy.minBuildNumber ?? 1),
    minVersionName: policy.minVersionName || '',
    publishedLatestBuildNumber: String(policy.publishedLatestBuildNumber ?? policy.latestBuildNumber ?? 0),
    publishedLatestVersionName:
      policy.publishedLatestVersionName || policy.latestVersionName || '',
    messageAr: policy.messageAr || '',
    optionalUpdateMessageAr:
      policy.optionalUpdateMessageAr ||
      'يتوفر تحديث جديد للتطبيق في المتجر. ننصح بالتحديث للحصول على آخر التحسينات.',
    androidStoreUrl: policy.androidStoreUrl || '',
    iosStoreUrl: policy.iosStoreUrl || '',
  };
}

export function AppUpdatePage() {
  const token = useAdminToken();
  const [draft, setDraft] = useState<Draft | null>(null);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [checkingStore, setCheckingStore] = useState(false);
  const [publishing, setPublishing] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');
  const [liveStore, setLiveStore] = useState<{
    ios: LiveStoreVersionInfo | null;
    android: LiveStoreVersionInfo | null;
  } | null>(null);

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const policy = await loadAppUpdatePolicy(token);
      setDraft(toDraft(policy));
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذر تحميل إعدادات التحديث.');
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const onCheckStore = async () => {
    setCheckingStore(true);
    setError('');
    try {
      const store = await loadLiveStoreVersions(token);
      setLiveStore(store);
      setSuccess('تمت قراءة الإصدار الحالي من المتجر.');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذر قراءة المتجر.');
    } finally {
      setCheckingStore(false);
    }
  };

  const onPublishFromStore = async (platform: 'android' | 'ios') => {
    const buildNumber = Number(draft?.publishedLatestBuildNumber || 0);
    if (!window.confirm('سيتم اعتماد إصدار المتجر للمستخدمين. تأكد أن التحديث مُتاح بعد موافقة المتجر. متابعة؟')) {
      return;
    }
    setPublishing(true);
    setError('');
    setSuccess('');
    try {
      const result = await publishAppUpdateFromStore(token, {
        platform,
        buildNumber: buildNumber > 0 ? buildNumber : undefined,
      });
      setDraft(toDraft(result.policy));
      setSuccess(`تم اعتماد الإصدار ${result.store.version} من ${platform === 'android' ? 'Google Play' : 'App Store'}.`);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذر اعتماد إصدار المتجر.');
    } finally {
      setPublishing(false);
    }
  };

  const onSave = async () => {
    if (!draft) return;
    setSaving(true);
    setError('');
    setSuccess('');
    try {
      const res = await saveAppUpdatePolicy(token, {
        forceUpdateEnabled: draft.forceUpdateEnabled,
        minBuildNumber: Number(draft.minBuildNumber || 1),
        minVersionName: draft.minVersionName.trim(),
        publishedLatestBuildNumber: Number(draft.publishedLatestBuildNumber || 0),
        publishedLatestVersionName: draft.publishedLatestVersionName.trim(),
        messageAr: draft.messageAr.trim(),
        optionalUpdateMessageAr: draft.optionalUpdateMessageAr.trim(),
        androidStoreUrl: draft.androidStoreUrl.trim(),
        iosStoreUrl: draft.iosStoreUrl.trim(),
      });
      setDraft(toDraft(res.policy));
      setSuccess('تم حفظ إعدادات التحديث.');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل حفظ الإعدادات.');
    } finally {
      setSaving(false);
    }
  };

  return (
    <div style={{ maxWidth: 760 }}>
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
            <Smartphone size={24} />
          </div>
          <div>
            <h1 style={{ margin: 0 }}>تحديث التطبيق</h1>
            <p style={{ margin: '4px 0 0', color: 'var(--adm-muted)', fontSize: '0.9rem' }}>
              التحديث الاختياري يُكتشف تلقائياً من المتجر بعد موافقة Google/Apple — لا يظهر للمستخدمين
              قبل نشر الإصدار.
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
        <>
          <div className="adm-card" style={{ marginBottom: 16 }}>
            <h3 style={{ marginTop: 0 }}>الإصدار في المتجر الآن</h3>
            <p style={{ color: 'var(--adm-muted)', fontSize: 13, marginTop: 0 }}>
              اقرأ الإصدار الفعلي المنشور. طالما التحديث «قيد المراجعة» لن يتغير هذا الرقم ولن يرى
              المستخدمون نافذة التحديث.
            </p>
            <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
              <button
                type="button"
                className="adm-btn adm-btn-primary"
                disabled={checkingStore}
                onClick={() => void onCheckStore()}
              >
                {checkingStore ? 'جاري القراءة...' : 'قراءة الإصدار من المتجر'}
              </button>
              <button
                type="button"
                className="adm-btn"
                disabled={publishing}
                onClick={() => void onPublishFromStore('android')}
              >
                اعتماد إصدار Google Play
              </button>
              <button
                type="button"
                className="adm-btn"
                disabled={publishing}
                onClick={() => void onPublishFromStore('ios')}
              >
                اعتماد إصدار App Store
              </button>
            </div>
            {liveStore ? (
              <div style={{ display: 'grid', gap: 8, fontSize: 14 }}>
                <div>
                  <strong>Android:</strong>{' '}
                  {liveStore.android?.version || '—'}{' '}
                  <span style={{ color: 'var(--adm-muted)' }}>
                    ({liveStore.android?.source || 'غير متاح'})
                  </span>
                </div>
                <div>
                  <strong>iOS:</strong> {liveStore.ios?.version || '—'}{' '}
                  <span style={{ color: 'var(--adm-muted)' }}>
                    ({liveStore.ios?.source || 'غير متاح'})
                  </span>
                </div>
              </div>
            ) : null}
          </div>

          <div className="adm-card" style={{ marginBottom: 16 }}>
            <h3 style={{ marginTop: 0 }}>تحديث اختياري (نافذة «يتوفر تحديث»)</h3>
            <label className="adm-field" style={{ display: 'block', marginBottom: 12 }}>
              <span className="adm-stat-label">رسالة التحديث الاختياري</span>
              <textarea
                className="adm-textarea"
                rows={3}
                value={draft.optionalUpdateMessageAr}
                onChange={(e) => setDraft({ ...draft, optionalUpdateMessageAr: e.target.value })}
                style={{ width: '100%', marginTop: 8 }}
              />
            </label>
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
              <label className="adm-field">
                <span className="adm-stat-label">إصدار منشور (اسم)</span>
                <input
                  className="adm-input"
                  value={draft.publishedLatestVersionName}
                  onChange={(e) =>
                    setDraft({ ...draft, publishedLatestVersionName: e.target.value })
                  }
                />
              </label>
              <label className="adm-field">
                <span className="adm-stat-label">رقم البناء المنشور</span>
                <input
                  className="adm-input"
                  inputMode="numeric"
                  value={draft.publishedLatestBuildNumber}
                  onChange={(e) =>
                    setDraft({ ...draft, publishedLatestBuildNumber: e.target.value })
                  }
                />
              </label>
            </div>
            <p style={{ color: 'var(--adm-muted)', fontSize: 12, marginBottom: 0 }}>
              احتياطاً إذا فشل قراءة المتجر من الهاتف. الأفضل: «اعتماد إصدار المتجر» بعد الموافقة.
            </p>
          </div>

          <div className="adm-card">
            <h3 style={{ marginTop: 0 }}>تحديث إجباري (حظر التطبيق)</h3>
            <label className="adm-field" style={{ display: 'block', marginBottom: 12 }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                <input
                  type="checkbox"
                  checked={draft.forceUpdateEnabled}
                  onChange={(e) =>
                    setDraft({ ...draft, forceUpdateEnabled: e.target.checked })
                  }
                />
                <span>تفعيل التحديث الإجباري</span>
              </div>
              <p style={{ color: 'var(--adm-muted)', fontSize: 12, margin: '6px 0 0' }}>
                فعّله فقط بعد أن يصبح الإصدار متاحاً في المتجر للجميع.
              </p>
            </label>
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12, marginBottom: 12 }}>
              <label className="adm-field">
                <span className="adm-stat-label">أقل رقم بناء مسموح</span>
                <input
                  className="adm-input"
                  inputMode="numeric"
                  value={draft.minBuildNumber}
                  onChange={(e) => setDraft({ ...draft, minBuildNumber: e.target.value })}
                />
              </label>
              <label className="adm-field">
                <span className="adm-stat-label">اسم الإصدار الأدنى</span>
                <input
                  className="adm-input"
                  value={draft.minVersionName}
                  onChange={(e) => setDraft({ ...draft, minVersionName: e.target.value })}
                />
              </label>
            </div>
            <label className="adm-field" style={{ display: 'block', marginBottom: 12 }}>
              <span className="adm-stat-label">رسالة التحديث الإجباري</span>
              <textarea
                className="adm-textarea"
                rows={3}
                value={draft.messageAr}
                onChange={(e) => setDraft({ ...draft, messageAr: e.target.value })}
                style={{ width: '100%', marginTop: 8 }}
              />
            </label>
            <label className="adm-field" style={{ display: 'block', marginBottom: 12 }}>
              <span className="adm-stat-label">رابط Google Play</span>
              <input
                className="adm-input"
                dir="ltr"
                value={draft.androidStoreUrl}
                onChange={(e) => setDraft({ ...draft, androidStoreUrl: e.target.value })}
                style={{ width: '100%', marginTop: 8 }}
              />
            </label>
            <label className="adm-field" style={{ display: 'block', marginBottom: 16 }}>
              <span className="adm-stat-label">رابط App Store</span>
              <input
                className="adm-input"
                dir="ltr"
                value={draft.iosStoreUrl}
                onChange={(e) => setDraft({ ...draft, iosStoreUrl: e.target.value })}
                style={{ width: '100%', marginTop: 8 }}
              />
            </label>

            {error ? <p className="adm-error">{error}</p> : null}
            {success ? (
              <p style={{ color: 'var(--adm-success, #15803d)', marginBottom: 12 }}>{success}</p>
            ) : null}

            <button
              type="button"
              className="adm-btn adm-btn-primary"
              disabled={saving}
              onClick={() => void onSave()}
            >
              {saving ? 'جاري الحفظ...' : 'حفظ الإعدادات'}
            </button>
          </div>
        </>
      )}
    </div>
  );
}
