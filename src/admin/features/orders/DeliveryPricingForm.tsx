import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { loadDeliveryConfig, saveDeliveryConfig } from '../../../admin-api';
import { AdminNumberInput } from '../../components/AdminNumberInput';
import { formatAdminMoney } from '../../utils/formatNumbers';

type Props = {
  token: string;
  canOperate: boolean;
};

type Draft = {
  firstFee: number;
  includedKm: number;
  extraKm: number;
  roundingStep: number;
  minFee: number;
  defaultFee: number;
  processingTimeoutMinutes: number;
};

const DEFAULT_DRAFT: Draft = {
  firstFee: 1000,
  includedKm: 1.5,
  extraKm: 250,
  roundingStep: 250,
  minFee: 1000,
  defaultFee: 3000,
  processingTimeoutMinutes: 30,
};

function asRecord(value: unknown): Record<string, unknown> {
  if (value && typeof value === 'object' && !Array.isArray(value)) {
    return value as Record<string, unknown>;
  }
  return {};
}

function num(value: unknown, fallback: number): number {
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function previewFee(distanceKm: number, draft: Draft): number {
  const first = draft.firstFee;
  const included = draft.includedKm;
  const extra = draft.extraKm;
  const step = draft.roundingStep > 0 ? draft.roundingStep : 250;
  const min = draft.minFee;
  let raw = distanceKm <= included ? first : first + (distanceKm - included) * extra;
  const rounded = Math.ceil(raw / step) * step;
  return rounded < min ? min : rounded;
}

export function DeliveryPricingForm({ token, canOperate }: Props) {
  const [draft, setDraft] = useState<Draft>(DEFAULT_DRAFT);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = asRecord(await loadDeliveryConfig(token));
      setDraft({
        firstFee: num(data.firstFee, DEFAULT_DRAFT.firstFee),
        includedKm: num(data.includedKm, DEFAULT_DRAFT.includedKm),
        extraKm: num(data.extraKm, DEFAULT_DRAFT.extraKm),
        roundingStep: num(data.roundingStep, DEFAULT_DRAFT.roundingStep),
        minFee: num(data.minFee, DEFAULT_DRAFT.minFee),
        defaultFee: num(data.defaultFee, DEFAULT_DRAFT.defaultFee),
        processingTimeoutMinutes: num(
          data.processingTimeoutMinutes,
          DEFAULT_DRAFT.processingTimeoutMinutes,
        ),
      });
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل تسعيرة التوصيل');
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const preview4km = useMemo(() => previewFee(4, draft), [draft]);
  const preview2km = useMemo(() => previewFee(2, draft), [draft]);

  async function onSave(e: React.FormEvent) {
    e.preventDefault();
    if (!canOperate) return;
    setSaving(true);
    setError('');
    setSuccess('');
    try {
      await saveDeliveryConfig(token, {
        firstFee: draft.firstFee,
        includedKm: draft.includedKm,
        extraKm: draft.extraKm,
        roundingStep: draft.roundingStep,
        minFee: draft.minFee,
        defaultFee: draft.defaultFee,
        processingTimeoutMinutes: draft.processingTimeoutMinutes,
      });
      setSuccess('تم حفظ تسعيرة التوصيل. التطبيق يقرأها عند فتحه/تحديث الإعدادات.');
      await refresh();
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذّر الحفظ');
    } finally {
      setSaving(false);
    }
  }

  function field(
    label: string,
    key: keyof Draft,
    opts?: { step?: number; min?: number },
  ) {
    return (
      <label className="adm-field" style={{ margin: 0 }}>
        <span className="adm-label">{label}</span>
        <AdminNumberInput
          step={opts?.step ?? 1}
          min={opts?.min ?? 0}
          value={draft[key]}
          disabled={!canOperate || loading || saving}
          onValueChange={(next) =>
            setDraft((prev) => ({
              ...prev,
              [key]: next,
            }))
          }
        />
      </label>
    );
  }

  return (
    <form className="adm-card" onSubmit={onSave} style={{ marginBottom: 16 }}>
      <h2 style={{ marginTop: 0, marginBottom: 8 }}>تسعيرة توصيل المندوب</h2>
      <p style={{ marginTop: 0, color: 'var(--adm-muted)', fontSize: 13 }}>
        مثل تسعير التكسي: تُحفظ في السيرفر وتصل للتطبيق بدون تحديث المتجر.
      </p>

      {error ? <p className="adm-error">{error}</p> : null}
      {success ? (
        <p style={{ color: 'var(--adm-success, #0a7a3e)' }}>{success}</p>
      ) : null}

      {loading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل…</p>
      ) : (
        <>
          <div className="adm-grid adm-grid-3" style={{ gap: 12, marginBottom: 12 }}>
            {field('أجرة أول مسافة (د.ع)', 'firstFee', { step: 50 })}
            {field('المسافة المشمولة (كم)', 'includedKm', { step: 0.1 })}
            {field('سعر كل كم إضافي (د.ع)', 'extraKm', { step: 50 })}
            {field('خطوة التقريب (د.ع)', 'roundingStep', { step: 50 })}
            {field('الحد الأدنى (د.ع)', 'minFee', { step: 50 })}
          </div>

          <div className="adm-grid adm-grid-3" style={{ gap: 12, marginBottom: 12 }}>
            <div className="adm-card">
              <div className="adm-stat-label">معاينة 2 كم</div>
              <div className="adm-stat-value">{formatAdminMoney(preview2km)}</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-label">معاينة 4 كم</div>
              <div className="adm-stat-value">{formatAdminMoney(preview4km)}</div>
            </div>
          </div>

          <button
            type="submit"
            className="adm-btn adm-btn-primary"
            disabled={!canOperate || saving}
          >
            {saving ? 'جارٍ الحفظ…' : 'حفظ تسعيرة التوصيل'}
          </button>
        </>
      )}
    </form>
  );
}
