import React, { useCallback, useEffect, useState } from 'react';
import { estimateTaxiFare, loadTaxiPricing, saveTaxiPricing } from '../../../admin-api';
import type { TaxiPricingConfig, TaxiTypePricing } from '../../../admin-types';
import { AdminNumberInput } from '../../components/AdminNumberInput';
import { formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';

type Props = {
  token: string;
  canOperate: boolean;
};

type Draft = {
  kmRate: number;
  returnPercent: number;
  localReturnPercent: number;
  minKm: number;
  minOneWay: number;
  minRound: number;
  roundingStep: number;
  economicBase: number;
  economicIncludedKm: number;
  economicExtraKm: number;
  longDistanceThresholdKm: number;
  longDistanceExtraKm: number;
  starx11MarkupPercent: number;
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
  localReturnPercent: 70,
  minKm: 15,
    minOneWay: 0,
    minRound: 0,
  roundingStep: 250,
  economicBase: 2000,
  economicIncludedKm: 1.5,
  economicExtraKm: 500,
  longDistanceThresholdKm: 15,
  longDistanceExtraKm: 400,
  starx11MarkupPercent: 50,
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
  const localReturnRate = num(raw.localRoundTripReturnRate, 0.7);
  const localReturnPercent =
    localReturnRate > 2 ? localReturnRate : Math.round(localReturnRate * 1000) / 10;
  return {
    kmRate: num(raw.interGovernorateKmRate, 300),
    returnPercent,
    localReturnPercent,
    minKm: num(raw.flatKmRateMinKm, 15),
    minOneWay: num(raw.interGovernorateMinOneWayFare, 0),
    minRound: num(raw.interGovernorateMinRoundTripFare, 0),
    roundingStep: num(raw.roundingStep, 250),
    economicBase: economic.base,
    economicIncludedKm: economic.includedKm ?? 1.5,
    economicExtraKm: economic.extraKm,
    longDistanceThresholdKm: num(raw.longDistanceThresholdKm, 15),
    longDistanceExtraKm: num(raw.longDistanceExtraKm, 400),
    starx11MarkupPercent: num(raw.starx11MarkupPercent, 50),
    tuktukBase: tuktuk.base,
    tuktukExtraKm: tuktuk.extraKm,
    tuktukMin: tuktuk.min,
    wazzBase: wazz.base,
    wazzExtraKm: wazz.extraKm,
    wazzMin: wazz.min,
    includedKm: num(raw.includedKm, 2),
  };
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
      <AdminNumberInput
        step={step}
        min={0}
        value={Number.isFinite(value) ? value : 0}
        disabled={disabled}
        onValueChange={onChange}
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
  const [previewKm, setPreviewKm] = useState(35);
  const [previewOneWay, setPreviewOneWay] = useState<number | null>(null);
  const [previewRoundTrip, setPreviewRoundTrip] = useState<number | null>(null);
  const [previewInterGov, setPreviewInterGov] = useState(false);
  const [previewLoading, setPreviewLoading] = useState(false);
  const [previewTick, setPreviewTick] = useState(0);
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

  // المعاينة من الباكند فقط (الأسعار المحفوظة) — لا حساب محلي.
  useEffect(() => {
    let cancelled = false;
    const km = Number(previewKm);
    if (!Number.isFinite(km) || km <= 0 || !token) {
      setPreviewOneWay(null);
      setPreviewRoundTrip(null);
      return;
    }
    setPreviewLoading(true);
    const timer = window.setTimeout(() => {
      void (async () => {
        try {
          const [one, round] = await Promise.all([
            estimateTaxiFare(token, { distanceKm: km, tripType: 'one_way' }),
            estimateTaxiFare(token, { distanceKm: km, tripType: 'round_trip' }),
          ]);
          if (cancelled) return;
          setPreviewOneWay(one.fare);
          setPreviewRoundTrip(round.fare);
          setPreviewInterGov(Boolean(one.interGovernorate || round.interGovernorate));
        } catch {
          if (cancelled) return;
          setPreviewOneWay(null);
          setPreviewRoundTrip(null);
        } finally {
          if (!cancelled) setPreviewLoading(false);
        }
      })();
    }, 350);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [previewKm, token, previewTick]);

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
      setError('نسبة العودة للمسافات الطويلة يجب أن تكون بين 0 و 200.');
      return;
    }
    if (draft.localReturnPercent < 0 || draft.localReturnPercent > 200) {
      setError('نسبة العودة للرحلات القصيرة يجب أن تكون بين 0 و 200.');
      return;
    }
    if (draft.starx11MarkupPercent < 0 || draft.starx11MarkupPercent > 500) {
      setError('نسبة زيادة ستاركس يجب أن تكون بين 0 و 500.');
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
        starx11MarkupPercent: draft.starx11MarkupPercent,
        includedKm: draft.includedKm,
        longDistanceThresholdKm: draft.longDistanceThresholdKm,
        longDistanceExtraKm: draft.longDistanceExtraKm,
        roundingStep: draft.roundingStep,
        interGovernorateKmRate: draft.kmRate,
        flatKmRateMinKm: draft.minKm,
        interGovernorateMinKm: draft.minKm,
        interGovernorateReturnRate: draft.returnPercent / 100,
        localRoundTripReturnRate: draft.localReturnPercent / 100,
        interGovernorateMinOneWayFare: 0,
        interGovernorateMinRoundTripFare: 0,
      };
      await saveTaxiPricing(token, payload);
      setLoaded(payload);
      setSuccess('تم حفظ تسعيرة التكسي. التغيير يطبَّق على الطلبات الجديدة فوراً.');
      setPreviewTick((n) => n + 1);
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
        <h2 style={{ margin: '0 0 8px', fontSize: '1.1rem' }}>تسعيرة المسافات الطويلة</h2>
        <p style={{ color: 'var(--adm-muted)', marginTop: 0 }}>
          أي رحلة أطول من الحد أدناه تُحسب 300 دينار من أول كيلومتر، داخل المحافظة أو بينها.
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
            label="العودة نسبة من سعر الذهاب — فوق الحد (%)"
            hint="للمسافات الطويلة فوق الحد. 60 تعني الذهاب + 60٪ عودة"
            value={draft.returnPercent}
            step="1"
            disabled={!canOperate}
            onChange={(returnPercent) => patch({ returnPercent })}
          />
          <Field
            label="العودة نسبة من سعر الذهاب — داخل المدينة (%)"
            hint="لرحلات ≤ الحد أعلاه. 70 تعني الذهاب + 70٪ عودة"
            value={draft.localReturnPercent}
            step="1"
            disabled={!canOperate}
            onChange={(localReturnPercent) => patch({ localReturnPercent })}
          />
          <Field
            label="تبدأ تسعيرة الكم الثابت بعد (كم)"
            hint="فوق هذا الرقم يُحسب كل كم من الأول على سعر الكيلومتر أعلاه"
            value={draft.minKm}
            disabled={!canOperate}
            onChange={(minKm) => patch({ minKm })}
          />
        </div>
      </div>

      <div className="adm-card">
        <h2 style={{ margin: '0 0 8px', fontSize: '1.1rem' }}>معاينة السعر</h2>
        <p style={{ color: 'var(--adm-muted)', marginTop: 0 }}>
          المعاينة من السيرفر فقط (الأسعار المحفوظة). احفظ التعديلات ثم راجع النتيجة.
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
              {previewLoading
                ? '…'
                : previewOneWay != null
                  ? formatAdminMoney(previewOneWay)
                  : '—'}
            </div>
          </div>
          <div>
            <div className="adm-stat-label">ذهاب وعودة</div>
            <div className="adm-stat-value">
              {previewLoading
                ? '…'
                : previewRoundTrip != null
                  ? formatAdminMoney(previewRoundTrip)
                  : '—'}
            </div>
          </div>
        </div>
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginTop: 12 }}>
          {[
            { km: 15, label: '15 كم · يومية' },
            { km: 35, label: '35 كم · كم ثابت' },
            { km: 63, label: '63 كم' },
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
        {!previewLoading && previewOneWay != null ? (
          <p style={{ color: 'var(--adm-muted)', marginBottom: 0, marginTop: 12 }}>
            {previewInterGov
              ? `تسعيرة المسافات الطويلة (فوق ${formatAdminNumber(draft.minKm)} كم).`
              : `تسعيرة المدينة (حتى ${formatAdminNumber(draft.minKm)} كم).`}
          </p>
        ) : null}
      </div>

      <div className="adm-card">
        <h2 style={{ margin: '0 0 8px', fontSize: '1.1rem' }}>تسعيرة المدينة (حتى 15 كم)</h2>
        <p style={{ color: 'var(--adm-muted)', marginTop: 0 }}>
          للرحلات حتى حد المسافة الطويلة. التكسي الاقتصادي هو النوع الأساسي.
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

      <div className="adm-card">
        <h2 style={{ margin: '0 0 8px', fontSize: '1.1rem' }}>سيارة 11 راكب ستاركس</h2>
        <p style={{ color: 'var(--adm-muted)', marginTop: 0 }}>
          تسعير منفصل عن التكسي الاقتصادي ومندوب التوصيل. الأجرة = أجرة الاقتصادي × (1 + النسبة٪)،
          ويُحفظ التغيير في الإعدادات فوراً دون تحديث التطبيق.
        </p>
        <div className="adm-grid adm-grid-2" style={{ gap: 16 }}>
          <Field
            label="نسبة الزيادة عن أجرة الاقتصادي (%)"
            hint="مثال: 50 تعني أجرة ستاركس = أجرة الاقتصادي + 50٪"
            value={draft.starx11MarkupPercent}
            disabled={!canOperate}
            onChange={(starx11MarkupPercent) => patch({ starx11MarkupPercent })}
          />
          <div>
            <div className="adm-stat-label">معاينة ذهاب (حسب المسافة أعلاه)</div>
            <div className="adm-stat-value">
              {preview ? formatAdminMoney(preview.starxOneWay) : '—'}
            </div>
            <div className="adm-stat-label" style={{ marginTop: 8 }}>
              معاينة ذهاب وعودة
            </div>
            <div className="adm-stat-value" style={{ fontSize: '1.25rem' }}>
              {preview ? formatAdminMoney(preview.starxRoundTrip) : '—'}
            </div>
          </div>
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
