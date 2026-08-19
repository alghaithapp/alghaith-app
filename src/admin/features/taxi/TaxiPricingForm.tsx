import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { loadTaxiPricing, saveTaxiPricing } from '../../../admin-api';
import type { TaxiPricingConfig, TaxiTypePricing } from '../../../admin-types';
import { formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';

type Props = {
  token: string;
  canOperate: boolean;
};

type Draft = {
  kmRate: number;
  returnPercent: number;
  minKm: number;
  minOneWay: number;
  minRound: number;
  roundingStep: number;
  economicBase: number;
  economicIncludedKm: number;
  economicExtraKm: number;
  longDistanceThresholdKm: number;
  longDistanceExtraKm: number;
  tuktukBase: number;
  tuktukExtraKm: number;
  tuktukMin: number;
  wazzBase: number;
  wazzExtraKm: number;
  wazzMin: number;
  includedKm: number;
};

const DEFAULT_DRAFT: Draft = {
  kmRate: 300,
  returnPercent: 60,
  minKm: 50,
  minOneWay: 28000,
  minRound: 45000,
  roundingStep: 250,
  economicBase: 2000,
  economicIncludedKm: 1.5,
  economicExtraKm: 500,
  longDistanceThresholdKm: 15,
  longDistanceExtraKm: 400,
  tuktukBase: 1000,
  tuktukExtraKm: 250,
  tuktukMin: 1000,
  wazzBase: 1500,
  wazzExtraKm: 300,
  wazzMin: 1500,
  includedKm: 2,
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

function typePricing(value: unknown, fallback: TaxiTypePricing): TaxiTypePricing {
  const row = asRecord(value);
  return {
    base: num(row.base, fallback.base),
    extraKm: num(row.extraKm, fallback.extraKm),
    min: num(row.min, fallback.min),
    includedKm: num(row.includedKm, fallback.includedKm ?? 0) || fallback.includedKm,
  };
}

function roundStep(raw: number, step: number): number {
  const safeStep = step > 0 ? step : 250;
  const safe = Math.max(0, Math.round(raw || 0));
  if (safe <= 0) return safeStep;
  return Math.round(safe / safeStep) * safeStep;
}

function draftFromConfig(raw: Record<string, unknown>): Draft {
  const economic = typePricing(raw.economic, {
    base: 2000,
    extraKm: 500,
    min: 2000,
    includedKm: 1.5,
  });
  const tuktuk = typePricing(raw.tuktuk, { base: 1000, extraKm: 250, min: 1000 });
  const wazz = typePricing(raw.wazz, { base: 1500, extraKm: 300, min: 1500 });
  const returnRate = num(raw.interGovernorateReturnRate, 0.6);
  const returnPercent = returnRate > 2 ? returnRate : Math.round(returnRate * 1000) / 10;
  return {
    kmRate: num(raw.interGovernorateKmRate, 300),
    returnPercent,
    minKm: num(raw.interGovernorateMinKm, 50),
    minOneWay: num(raw.interGovernorateMinOneWayFare, 28000),
    minRound: num(raw.interGovernorateMinRoundTripFare, 45000),
    roundingStep: num(raw.roundingStep, 250),
    economicBase: economic.base,
    economicIncludedKm: economic.includedKm ?? 1.5,
    economicExtraKm: economic.extraKm,
    longDistanceThresholdKm: num(raw.longDistanceThresholdKm, 15),
    longDistanceExtraKm: num(raw.longDistanceExtraKm, 400),
    tuktukBase: tuktuk.base,
    tuktukExtraKm: tuktuk.extraKm,
    tuktukMin: tuktuk.min,
    wazzBase: wazz.base,
    wazzExtraKm: wazz.extraKm,
    wazzMin: wazz.min,
    includedKm: num(raw.includedKm, 2),
  };
}

function previewFares(distanceKm: number, draft: Draft) {
  const km = Number(distanceKm);
  if (!Number.isFinite(km) || km <= 0) return null;
  const oneRaw = Math.round(km * draft.kmRate);
  const oneWay = roundStep(Math.max(oneRaw, draft.minOneWay), draft.roundingStep);
  const roundRaw = Math.round(oneWay * (1 + draft.returnPercent / 100));
  const roundTrip = roundStep(Math.max(roundRaw, draft.minRound), draft.roundingStep);
  const usesGovernorate = km > draft.minKm;
  return { oneWay, roundTrip, usesGovernorate };
}

function Field({
  label,
  hint,
  value,
  onChange,
  disabled,
  step = '1',
}: {
  label: string;
  hint?: string;
  value: number;
  onChange: (next: number) => void;
  disabled?: boolean;
  step?: string;
}) {
  return (
    <label className="adm-field" style={{ marginBottom: 0 }}>
      <span className="adm-label">{label}</span>
      <input
        className="adm-input"
        type="number"
        dir="ltr"
        step={step}
        min={0}
        value={Number.isFinite(value) ? value : 0}
        disabled={disabled}
        onChange={(e) => onChange(Number(e.target.value))}
      />
      {hint ? (
        <span style={{ display: 'block', marginTop: 6, fontSize: 12, color: 'var(--adm-muted)' }}>
          {hint}
        </span>
      ) : null}
    </label>
  );
}

export function TaxiPricingForm({ token, canOperate }: Props) {
  const [loaded, setLoaded] = useState<Record<string, unknown>>({});
  const [draft, setDraft] = useState<Draft>(DEFAULT_DRAFT);
  const [previewKm, setPreviewKm] = useState(63);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = asRecord(await loadTaxiPricing(token));
      setLoaded(data);
      setDraft(draftFromConfig(data));
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل التسعير');
      setDraft(DEFAULT_DRAFT);
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const preview = useMemo(() => previewFares(previewKm, draft), [previewKm, draft]);

  const patch = (partial: Partial<Draft>) => {
    setSuccess('');
    setDraft((current) => ({ ...current, ...partial }));
  };

  const onSave = async () => {
    if (!canOperate) return;
    if (draft.kmRate <= 0) {
      setError('سعر الكيلومتر يجب أن يكون أكبر من صفر.');
      return;
    }
    if (draft.returnPercent < 0 || draft.returnPercent > 200) {
      setError('نسبة العودة يجب أن تكون بين 0 و 200.');
      return;
    }
    setSaving(true);
    setError('');
    setSuccess('');
    try {
      const economic = asRecord(loaded.economic);
      const tuktuk = asRecord(loaded.tuktuk);
      const wazz = asRecord(loaded.wazz);
      const payload: TaxiPricingConfig & Record<string, unknown> = {
        ...loaded,
        tuktuk: {
          ...tuktuk,
          base: draft.tuktukBase,
          extraKm: draft.tuktukExtraKm,
          min: draft.tuktukMin,
        },
        wazz: {
          ...wazz,
          base: draft.wazzBase,
          extraKm: draft.wazzExtraKm,
          min: draft.wazzMin,
        },
        economic: {
          ...economic,
          base: draft.economicBase,
          extraKm: draft.economicExtraKm,
          min: draft.economicBase,
          includedKm: draft.economicIncludedKm,
        },
        includedKm: draft.includedKm,
        longDistanceThresholdKm: draft.longDistanceThresholdKm,
        longDistanceExtraKm: draft.longDistanceExtraKm,
        roundingStep: draft.roundingStep,
        interGovernorateKmRate: draft.kmRate,
        interGovernorateMinKm: draft.minKm,
        interGovernorateReturnRate: draft.returnPercent / 100,
        interGovernorateMinOneWayFare: draft.minOneWay,
        interGovernorateMinRoundTripFare: draft.minRound,
      };
      await saveTaxiPricing(token, payload);
      setLoaded(payload);
      setSuccess('تم حفظ تسعيرة التكسي. التغيير يطبَّق على الطلبات الجديدة فوراً.');
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر حفظ التسعير');
    } finally {
      setSaving(false);
    }
  };

  if (loading) {
    return <div className="adm-card">جاري تحميل التسعير…</div>;
  }

  return (
    <div style={{ display: 'grid', gap: 16 }}>
      {error ? (
        <div className="adm-card" style={{ color: 'var(--adm-danger)' }}>
          {error}
        </div>
      ) : null}
      {success ? (
        <div className="adm-card" style={{ color: 'var(--adm-success, #0a7a3e)' }}>
          {success}
        </div>
      ) : null}

      <div className="adm-card">
        <h2 style={{ margin: '0 0 8px', fontSize: '1.1rem' }}>تسعيرة المحافظات</h2>
        <p style={{ color: 'var(--adm-muted)', marginTop: 0 }}>
          تنطبق على كل العراق عندما تختلف محافظة الانطلاق عن الوصول (أو عندما تتجاوز المسافة الحد
          الأدنى). ليست مرتبطة بمحافظة واحدة.
        </p>
        <div className="adm-grid adm-grid-2" style={{ gap: 16 }}>
          <Field
            label="سعر الكيلومتر (د.ع)"
            hint="مثال: 300 يعني 300 دينار لكل كم ذهاب"
            value={draft.kmRate}
            disabled={!canOperate}
            onChange={(kmRate) => patch({ kmRate })}
          />
          <Field
            label="العودة نسبة من سعر الذهاب (%)"
            hint="60 تعني أن الذهاب والعودة = الذهاب + 60٪ منه"
            value={draft.returnPercent}
            step="1"
            disabled={!canOperate}
            onChange={(returnPercent) => patch({ returnPercent })}
          />
          <Field
            label="أقل أجرة ذهاب (د.ع)"
            hint="حتى لو كان حاصل الكم أقل، لا ينزل السعر عن هذا"
            value={draft.minOneWay}
            disabled={!canOperate}
            onChange={(minOneWay) => patch({ minOneWay })}
          />
          <Field
            label="أقل أجرة ذهاب وعودة (د.ع)"
            value={draft.minRound}
            disabled={!canOperate}
            onChange={(minRound) => patch({ minRound })}
          />
          <Field
            label="تبدأ تسعيرة المحافظات بعد (كم)"
            hint="أقل من هذا تبقى تسعيرة المدينة حتى لو اختلفت المحافظة"
            value={draft.minKm}
            disabled={!canOperate}
            onChange={(minKm) => patch({ minKm })}
          />
        </div>
      </div>

      <div className="adm-card">
        <h2 style={{ margin: '0 0 8px', fontSize: '1.1rem' }}>معاينة السعر</h2>
        <p style={{ color: 'var(--adm-muted)', marginTop: 0 }}>
          أدخل المسافة لترى الأجرة حسب القيم أعلاه قبل الحفظ.
        </p>
        <div className="adm-grid adm-grid-3" style={{ gap: 16, alignItems: 'end' }}>
          <Field
            label="مسافة الذهاب (كم)"
            value={previewKm}
            step="0.1"
            onChange={setPreviewKm}
          />
          <div>
            <div className="adm-stat-label">ذهاب فقط</div>
            <div className="adm-stat-value">
              {preview ? formatAdminMoney(preview.oneWay) : '—'}
            </div>
          </div>
          <div>
            <div className="adm-stat-label">ذهاب وعودة</div>
            <div className="adm-stat-value">
              {preview ? formatAdminMoney(preview.roundTrip) : '—'}
            </div>
          </div>
        </div>
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginTop: 12 }}>
          {[
            { km: 63, label: '63 كم · واسط/بغداد' },
            { km: 93.5, label: '93.5 كم · واسط/كربلاء' },
            { km: 150, label: '150 كم' },
          ].map((item) => (
            <button
              key={item.km}
              type="button"
              className="adm-btn"
              onClick={() => setPreviewKm(item.km)}
            >
              {item.label}
            </button>
          ))}
        </div>
        {preview && !preview.usesGovernorate ? (
          <p style={{ color: 'var(--adm-danger)', marginBottom: 0, marginTop: 12 }}>
            هذه المسافة أقل من {formatAdminNumber(draft.minKm)} كم، فالتطبيق سيستخدم تسعيرة المدينة
            لا تسعيرة المحافظات.
          </p>
        ) : null}
      </div>

      <div className="adm-card">
        <h2 style={{ margin: '0 0 8px', fontSize: '1.1rem' }}>تسعيرة المدينة (نفس المحافظة)</h2>
        <p style={{ color: 'var(--adm-muted)', marginTop: 0 }}>
          للرحلات داخل المحافظة أو الأقصر من حد المحافظات. التكسي الاقتصادي هو النوع الفعّال حالياً.
        </p>
        <div className="adm-grid adm-grid-2" style={{ gap: 16 }}>
          <Field
            label="افتتاحية الاقتصادي (د.ع)"
            value={draft.economicBase}
            disabled={!canOperate}
            onChange={(economicBase) => patch({ economicBase })}
          />
          <Field
            label="الكيلومترات المشمولة في الافتتاحية"
            value={draft.economicIncludedKm}
            step="0.1"
            disabled={!canOperate}
            onChange={(economicIncludedKm) => patch({ economicIncludedKm })}
          />
          <Field
            label="سعر الكم حتى 15 كم (د.ع)"
            value={draft.economicExtraKm}
            disabled={!canOperate}
            onChange={(economicExtraKm) => patch({ economicExtraKm })}
          />
          <Field
            label="سعر الكم بعد 15 كم (د.ع)"
            value={draft.longDistanceExtraKm}
            disabled={!canOperate}
            onChange={(longDistanceExtraKm) => patch({ longDistanceExtraKm })}
          />
        </div>
      </div>

      {canOperate ? (
        <div>
          <button
            type="button"
            className="adm-btn adm-btn-primary"
            disabled={saving}
            onClick={() => void onSave()}
          >
            {saving ? 'جاري الحفظ…' : 'حفظ التسعير'}
          </button>
        </div>
      ) : (
        <p style={{ color: 'var(--adm-muted)' }}>عرض فقط — لا يمكن حفظ التسعير بهذا الدور.</p>
      )}
    </div>
  );
}
