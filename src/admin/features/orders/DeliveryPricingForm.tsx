import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { loadDeliveryConfig, saveDeliveryConfig } from '../../../admin-api';
import { AdminNumberInput } from '../../components/AdminNumberInput';
import { formatAdminMoney } from '../../utils/formatNumbers';

type Props = {
  token: string;
  canOperate: boolean;
};

type Draft = {
  minPerKm: number;
  maxPerKm: number;
  defaultRatePerKm: number;
  minFee: number;
  fastDeliverySurcharge: number;
  processingTimeoutMinutes: number;
  defaultFee: number;
};

const DEFAULT_DRAFT: Draft = {
  minPerKm: 500,
  maxPerKm: 1500,
  defaultRatePerKm: 700,
  minFee: 1000,
  fastDeliverySurcharge: 2000,
  processingTimeoutMinutes: 30,
  defaultFee: 3000,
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

function previewFee(distanceKm: number, ratePerKm: number, minFee: number): number {
  const raw = Math.ceil(distanceKm * ratePerKm);
  return raw < minFee ? minFee : raw;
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
        minPerKm: num(data.minPerKm, DEFAULT_DRAFT.minPerKm),
        maxPerKm: num(data.maxPerKm, DEFAULT_DRAFT.maxPerKm),
        defaultRatePerKm: num(data.defaultRatePerKm, DEFAULT_DRAFT.defaultRatePerKm),
        minFee: num(data.minFee, DEFAULT_DRAFT.minFee),
        fastDeliverySurcharge: num(
          data.fastDeliverySurcharge,
          DEFAULT_DRAFT.fastDeliverySurcharge,
        ),
        processingTimeoutMinutes: num(
          data.processingTimeoutMinutes,
          DEFAULT_DRAFT.processingTimeoutMinutes,
        ),
        defaultFee: num(data.defaultFee, DEFAULT_DRAFT.defaultFee),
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

  const preview2km = useMemo(
    () => previewFee(2, draft.defaultRatePerKm, draft.minFee),
    [draft],
  );
  const preview4km = useMemo(
    () => previewFee(4, draft.defaultRatePerKm, draft.minFee),
    [draft],
  );

  async function onSave(e: React.FormEvent) {
    e.preventDefault();
    if (!canOperate) return;
    if (draft.minPerKm > draft.maxPerKm) {
      setError('الحد الأدنى لكل كم يجب أن يكون أقل من أو يساوي الحد الأعلى');
      return;
    }
    if (
      draft.defaultRatePerKm < draft.minPerKm ||
      draft.defaultRatePerKm > draft.maxPerKm
    ) {
      setError('السعر الافتراضي لكل كم يجب أن يكون ضمن النطاق');
      return;
    }
    setSaving(true);
    setError('');
    setSuccess('');
    try {
      await saveDeliveryConfig(token, {
        minPerKm: draft.minPerKm,
        maxPerKm: draft.maxPerKm,
        defaultRatePerKm: draft.defaultRatePerKm,
        minFee: draft.minFee,
        fastDeliverySurcharge: draft.fastDeliverySurcharge,
        processingTimeoutMinutes: draft.processingTimeoutMinutes,
        defaultFee: draft.defaultFee,
      });
      setSuccess(
        'تم حفظ تسعيرة التوصيل. المتاجر/المطاعم تستخدم سعر الكيلومتر ضمن النطاق. بازار الغيث يبقى على النظام الحالي.',
      );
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
        الأجرة = الأعلى بين (الحد الأدنى، المسافة × سعر التاجر لكل كم). بازار
        ومطاعم الغيث لا تستخدم هذه المعادلة (أجرة واحدة للمجموعة كما هي).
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
            {field('أدنى سعر لكل كم (د.ع)', 'minPerKm', { step: 50 })}
            {field('أعلى سعر لكل كم (د.ع)', 'maxPerKm', { step: 50 })}
            {field('السعر الافتراضي لكل كم (د.ع)', 'defaultRatePerKm', {
              step: 50,
            })}
            {field('الحد الأدنى للطلب (د.ع)', 'minFee', { step: 50 })}
            {field('رسوم التوصيل السريع (د.ع)', 'fastDeliverySurcharge', {
              step: 50,
            })}
          </div>

          <div className="adm-grid adm-grid-3" style={{ gap: 12, marginBottom: 12 }}>
            <div className="adm-card">
              <div className="adm-stat-label">معاينة 2 كم (بالافتراضي)</div>
              <div className="adm-stat-value">{formatAdminMoney(preview2km)}</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-label">معاينة 4 كم (بالافتراضي)</div>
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
