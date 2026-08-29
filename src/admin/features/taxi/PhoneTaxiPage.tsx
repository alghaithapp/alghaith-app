import React, { useCallback, useEffect, useState } from 'react';
import { Phone, Plus, Trash2 } from 'lucide-react';
import type { PhoneTaxiConfig, PhoneTaxiNumber } from '../../../admin-types';
import { loadPhoneTaxiConfig, savePhoneTaxiConfig } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';

function newId(): string {
  if (typeof crypto !== 'undefined' && 'randomUUID' in crypto) {
    return crypto.randomUUID();
  }
  return `pt_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
}

export function PhoneTaxiPage() {
  const token = useAdminToken();
  const [config, setConfig] = useState<PhoneTaxiConfig | null>(null);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');
  const [nameDraft, setNameDraft] = useState('');
  const [phoneDraft, setPhoneDraft] = useState('');
  const [noteDraft, setNoteDraft] = useState('');

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = await loadPhoneTaxiConfig(token);
      setConfig(data);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذر تحميل إعدادات تكسي تلفوني.');
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const persist = async (next: PhoneTaxiConfig) => {
    setSaving(true);
    setError('');
    setSuccess('');
    try {
      const saved = await savePhoneTaxiConfig(token, next);
      setConfig(saved);
      setSuccess('تم حفظ إعدادات تكسي تلفوني.');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل الحفظ.');
    } finally {
      setSaving(false);
    }
  };

  const handleSaveMeta = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!config) return;
    await persist(config);
  };

  const addNumber = async () => {
    if (!config || !phoneDraft.trim()) return;
    const entry: PhoneTaxiNumber = {
      id: newId(),
      nameAr: nameDraft.trim() || 'تكسي تلفوني',
      phone: phoneDraft.trim(),
      noteAr: noteDraft.trim(),
      sortOrder: config.numbers.length,
      enabled: true,
    };
    await persist({ ...config, numbers: [...config.numbers, entry] });
    setNameDraft('');
    setPhoneDraft('');
    setNoteDraft('');
  };

  const removeNumber = async (id: string) => {
    if (!config) return;
    const target = config.numbers.find((n) => n.id === id);
    if (!window.confirm(`إزالة ${target?.phone || id} من دليل تكسي تلفوني؟`)) return;
    await persist({
      ...config,
      numbers: config.numbers.filter((n) => n.id !== id),
    });
  };

  const toggleNumber = async (id: string) => {
    if (!config) return;
    await persist({
      ...config,
      numbers: config.numbers.map((n) =>
        n.id === id ? { ...n, enabled: !n.enabled } : n,
      ),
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
            <Phone size={22} />
          </div>
          <div>
            <h1 style={{ margin: 0 }}>طلب سيارة هاتفياً</h1>
            <p style={{ margin: '4px 0 0', color: 'var(--adm-muted)', fontSize: '0.9rem' }}>
              دليل أرقام يظهر للزبون للاتصال فقط — بدون طلب رحلة من التطبيق. بعد الاتصال يُنشأ الطلب
              من لوحة التشغيل برقم الزبون.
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

      {config ? (
        <form className="adm-card" onSubmit={handleSaveMeta} style={{ marginBottom: 20 }}>
          <h2 style={{ margin: '0 0 12px', fontSize: '1.05rem' }}>إعدادات العرض</h2>
          <label className="adm-field" style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <input
              type="checkbox"
              checked={config.enabled}
              onChange={(e) => setConfig({ ...config, enabled: e.target.checked })}
            />
            <span>تفعيل الخدمة في التطبيق</span>
          </label>
          <label className="adm-field">
            <span>العنوان</span>
            <input
              type="text"
              value={config.titleAr}
              onChange={(e) => setConfig({ ...config, titleAr: e.target.value })}
            />
          </label>
          <label className="adm-field">
            <span>النص التوضيحي</span>
            <input
              type="text"
              value={config.subtitleAr}
              onChange={(e) => setConfig({ ...config, subtitleAr: e.target.value })}
            />
          </label>
          <button type="submit" className="adm-btn" disabled={saving}>
            {saving ? 'جاري الحفظ...' : 'حفظ الإعدادات'}
          </button>
        </form>
      ) : null}

      <div className="adm-card" style={{ marginBottom: 20 }}>
        <h2 style={{ margin: '0 0 12px', fontSize: '1.05rem' }}>أرقام الاتصال</h2>
        <p style={{ color: 'var(--adm-muted)', fontSize: '0.9rem', marginTop: 0 }}>
          تظهر هذه الأرقام في التطبيق ضمن «تكسي تلفوني». يمكن التعديل فوراً بدون تحديث المتجر.
        </p>

        <div
          style={{
            display: 'grid',
            gridTemplateColumns: '1fr 1fr',
            gap: 10,
            marginBottom: 12,
          }}
        >
          <label className="adm-field" style={{ margin: 0 }}>
            <span>الاسم</span>
            <input
              type="text"
              value={nameDraft}
              onChange={(e) => setNameDraft(e.target.value)}
              placeholder="مكتب التكسي"
            />
          </label>
          <label className="adm-field" style={{ margin: 0 }}>
            <span>الهاتف</span>
            <input
              type="tel"
              dir="ltr"
              value={phoneDraft}
              onChange={(e) => setPhoneDraft(e.target.value)}
              placeholder="07XXXXXXXXX"
            />
          </label>
        </div>
        <label className="adm-field">
          <span>ملاحظة (اختياري)</span>
          <input
            type="text"
            value={noteDraft}
            onChange={(e) => setNoteDraft(e.target.value)}
            placeholder="مثلاً: متاح من 7 صباحاً"
          />
        </label>
        <button
          type="button"
          className="adm-btn"
          disabled={saving || !phoneDraft.trim()}
          onClick={() => void addNumber()}
          style={{ marginBottom: 16 }}
        >
          <Plus size={16} />
          إضافة رقم
        </button>

        {(config?.numbers?.length ?? 0) === 0 ? (
          <p style={{ color: 'var(--adm-muted)' }}>لا توجد أرقام بعد.</p>
        ) : (
          <ul style={{ listStyle: 'none', padding: 0, margin: 0 }}>
            {config!.numbers.map((item) => (
              <li
                key={item.id}
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'space-between',
                  gap: 12,
                  padding: '10px 0',
                  borderBottom: '1px solid var(--adm-border)',
                }}
              >
                <div>
                  <div style={{ fontWeight: 600 }}>
                    {item.nameAr}
                    {!item.enabled ? (
                      <span style={{ color: 'var(--adm-muted)', fontWeight: 400 }}> (معطّل)</span>
                    ) : null}
                  </div>
                  <div dir="ltr" style={{ fontFamily: 'monospace' }}>
                    {item.phone}
                  </div>
                  {item.noteAr ? (
                    <div style={{ fontSize: '0.85rem', color: 'var(--adm-muted)' }}>
                      {item.noteAr}
                    </div>
                  ) : null}
                </div>
                <div style={{ display: 'flex', gap: 8 }}>
                  <button
                    type="button"
                    className="adm-btn adm-btn-secondary"
                    disabled={saving}
                    onClick={() => void toggleNumber(item.id)}
                  >
                    {item.enabled ? 'تعطيل' : 'تفعيل'}
                  </button>
                  <button
                    type="button"
                    className="adm-btn adm-btn-secondary"
                    disabled={saving}
                    onClick={() => void removeNumber(item.id)}
                    aria-label="حذف"
                  >
                    <Trash2 size={16} />
                  </button>
                </div>
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}
