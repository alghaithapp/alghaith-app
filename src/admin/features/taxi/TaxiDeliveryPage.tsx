import React, { useCallback, useEffect, useState } from 'react';
import { Car, Link2, Plus, Trash2 } from 'lucide-react';
import type { TaxiDeliveryConfig } from '../../../admin-types';
import {
  loadTaxiDeliveryConfig,
  saveTaxiDeliveryConfig,
  updateTaxiDeliveryFromMapsUrl,
} from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';

function parsePhoneLines(raw: string): string[] {
  return raw
    .split(/[\n,;]+/)
    .map((item) => item.trim())
    .filter(Boolean);
}

export function TaxiDeliveryPage() {
  const token = useAdminToken();
  const [config, setConfig] = useState<TaxiDeliveryConfig | null>(null);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [resolving, setResolving] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');
  const [mapsUrl, setMapsUrl] = useState('');
  const [destinationName, setDestinationName] = useState('');
  const [phoneDraft, setPhoneDraft] = useState('');
  const [bulkPhones, setBulkPhones] = useState('');

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = await loadTaxiDeliveryConfig(token);
      setConfig(data);
      setMapsUrl(data.mapsUrl || '');
      setDestinationName(data.destinationNameAr || '');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذر تحميل إعدادات تكسي البازار.');
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const persist = async (next: TaxiDeliveryConfig) => {
    setSaving(true);
    setError('');
    setSuccess('');
    try {
      const saved = await saveTaxiDeliveryConfig(token, next);
      setConfig(saved);
      setSuccess('تم حفظ إعدادات تكسي البازار.');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل الحفظ.');
    } finally {
      setSaving(false);
    }
  };

  const handleSaveDestination = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!config) return;
    await persist({
      ...config,
      destinationNameAr: destinationName.trim() || config.destinationNameAr,
      mapsUrl: mapsUrl.trim() || config.mapsUrl,
    });
  };

  const handleResolveMaps = async () => {
    const url = mapsUrl.trim();
    if (!url) {
      setError('الصق رابط Google Maps أولاً.');
      return;
    }
    setResolving(true);
    setError('');
    setSuccess('');
    try {
      const next = await updateTaxiDeliveryFromMapsUrl(token, {
        mapsUrl: url,
        name: destinationName.trim() || undefined,
      });
      setConfig(next);
      setMapsUrl(next.mapsUrl || url);
      setDestinationName(next.destinationNameAr || '');
      setSuccess('تم تحديث موقع البازار من الرابط.');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذر قراءة الرابط.');
    } finally {
      setResolving(false);
    }
  };

  const addPhones = async (phones: string[]) => {
    if (!config || phones.length === 0) return;
    const merged = [...(config.designatedDriverPhones || []), ...phones];
    await persist({ ...config, designatedDriverPhones: merged });
    setPhoneDraft('');
    setBulkPhones('');
  };

  const removePhone = async (phone: string) => {
    if (!config) return;
    if (!window.confirm(`إزالة ${phone} من قائمة سائقي تكسي البازار؟`)) return;
    await persist({
      ...config,
      designatedDriverPhones: (config.designatedDriverPhones || []).filter((p) => p !== phone),
    });
  };

  if (loading && !config) {
    return <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>;
  }

  return (
    <div style={{ maxWidth: 860 }}>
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
              color: 'var(--adm-brand)',
            }}
          >
            <Car size={22} />
          </div>
          <div>
            <h1 style={{ margin: 0 }}>تكسي البازار</h1>
            <p style={{ margin: '4px 0 0', color: 'var(--adm-muted)', fontSize: '0.9rem' }}>
              ذهاب بأجرة عادية + عودة مجانية بكود 3 أرقام. الإشعارات وزر «البازار» في تطبيق
              السائق يظهران فقط للأرقام المضافة أدناه.
            </p>
          </div>
        </div>
      </div>

      {error ? (
        <div className="adm-alert adm-alert-error" style={{ marginBottom: 16 }}>
          {error}
        </div>
      ) : null}
      {success ? (
        <div className="adm-alert adm-alert-success" style={{ marginBottom: 16 }}>
          {success}
        </div>
      ) : null}

      <form className="adm-card" onSubmit={handleSaveDestination} style={{ marginBottom: 20 }}>
        <h2 style={{ margin: '0 0 12px', fontSize: '1.05rem' }}>موقع الوجهة (البازار)</h2>
        <label className="adm-field">
          <span>اسم الوجهة</span>
          <input
            type="text"
            value={destinationName}
            onChange={(e) => setDestinationName(e.target.value)}
            placeholder="بازار ومطاعم الغيث"
          />
        </label>
        <label className="adm-field">
          <span>رابط Google Maps</span>
          <input
            type="url"
            dir="ltr"
            placeholder="https://maps.app.goo.gl/..."
            value={mapsUrl}
            onChange={(e) => setMapsUrl(e.target.value)}
          />
        </label>
        {config ? (
          <p style={{ color: 'var(--adm-muted)', fontSize: '0.85rem', marginTop: 0 }}>
            الإحداثيات الحالية:{' '}
            <span dir="ltr">
              {config.destinationLat.toFixed(6)}, {config.destinationLng.toFixed(6)}
            </span>
          </p>
        ) : null}
        <div style={{ display: 'flex', gap: 10, flexWrap: 'wrap' }}>
          <button type="button" className="adm-btn adm-btn-secondary" onClick={handleResolveMaps} disabled={resolving}>
            <Link2 size={16} />
            {resolving ? 'جاري القراءة...' : 'تحديث الموقع من الرابط'}
          </button>
          <button type="submit" className="adm-btn" disabled={saving}>
            {saving ? 'جاري الحفظ...' : 'حفظ الاسم/الرابط'}
          </button>
        </div>
      </form>

      <div className="adm-card" style={{ marginBottom: 20 }}>
        <h2 style={{ margin: '0 0 12px', fontSize: '1.05rem' }}>سائقو التكسي المخصّصون</h2>
        <p style={{ color: 'var(--adm-muted)', fontSize: '0.9rem', marginTop: 0 }}>
          فقط هذه الأرقام ترى زر «البازار» في تطبيق الكابتن وتستلم إشعارات وطلبات تكسي
          البازار. باقي الكباتن لا يرون الزر ولا تصلهم طلبات البازار.
        </p>

        <div style={{ display: 'flex', gap: 8, marginBottom: 12 }}>
          <input
            type="tel"
            dir="ltr"
            placeholder="07XXXXXXXXX"
            value={phoneDraft}
            onChange={(e) => setPhoneDraft(e.target.value)}
            style={{ flex: 1 }}
          />
          <button
            type="button"
            className="adm-btn"
            disabled={saving || !phoneDraft.trim()}
            onClick={() => void addPhones([phoneDraft.trim()])}
          >
            <Plus size={16} />
            إضافة
          </button>
        </div>

        <label className="adm-field">
          <span>إضافة عدة أرقام (سطر أو فاصلة بين كل رقم)</span>
          <textarea
            dir="ltr"
            rows={4}
            value={bulkPhones}
            onChange={(e) => setBulkPhones(e.target.value)}
            placeholder={'07000000000\n07111111111'}
          />
        </label>
        <button
          type="button"
          className="adm-btn adm-btn-secondary"
          disabled={saving || !bulkPhones.trim()}
          onClick={() => void addPhones(parsePhoneLines(bulkPhones))}
          style={{ marginBottom: 16 }}
        >
          إضافة الأرقام
        </button>

        {(config?.designatedDriverPhones?.length ?? 0) === 0 ? (
          <p style={{ color: 'var(--adm-muted)' }}>لا يوجد سائقون مضافون بعد.</p>
        ) : (
          <ul style={{ listStyle: 'none', padding: 0, margin: 0 }}>
            {(config?.designatedDriverPhones || []).map((phone) => (
              <li
                key={phone}
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  padding: '10px 12px',
                  border: '1px solid var(--adm-border)',
                  borderRadius: 12,
                  marginBottom: 8,
                }}
              >
                <span dir="ltr" style={{ fontWeight: 700 }}>
                  {phone}
                </span>
                <button
                  type="button"
                  className="adm-btn adm-btn-ghost"
                  onClick={() => void removePhone(phone)}
                  disabled={saving}
                  title="إزالة"
                >
                  <Trash2 size={16} />
                </button>
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}
