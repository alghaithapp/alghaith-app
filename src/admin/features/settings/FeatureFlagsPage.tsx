import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Flag, LoaderCircle } from 'lucide-react';
import type { FeatureFlagDefinition } from '../../../admin-types';
import { loadFeatureFlags, saveFeatureFlags } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';

export function FeatureFlagsPage() {
  const token = useAdminToken();
  const [definitions, setDefinitions] = useState<FeatureFlagDefinition[]>([]);
  const [groups, setGroups] = useState<Record<string, string>>({});
  const [draft, setDraft] = useState<Record<string, boolean>>({});
  const [updatedAt, setUpdatedAt] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = await loadFeatureFlags(token);
      setDefinitions(data.definitions ?? []);
      setGroups(data.groups ?? {});
      setUpdatedAt(data.updatedAt ?? null);
      const flags: Record<string, boolean> = {};
      for (const def of data.definitions ?? []) {
        flags[def.key] = def.value;
      }
      setDraft(flags);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذر تحميل أعلام الميزات.');
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const grouped = useMemo(() => {
    const map = new Map<string, FeatureFlagDefinition[]>();
    for (const def of definitions) {
      const list = map.get(def.group) ?? [];
      list.push(def);
      map.set(def.group, list);
    }
    return map;
  }, [definitions]);

  const toggle = (key: string) => {
    setDraft((prev) => ({ ...prev, [key]: !prev[key] }));
    setSuccess('');
  };

  const handleSave = async () => {
    setSaving(true);
    setError('');
    setSuccess('');
    try {
      const result = await saveFeatureFlags(token, draft);
      setUpdatedAt(result.updatedAt ?? null);
      setSuccess('تم الحفظ — يسري عند فتح التطبيق أو بعد تحديث الخلفية (~30 دقيقة).');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل الحفظ.');
    } finally {
      setSaving(false);
    }
  };

  if (!token) return null;

  return (
    <div>
      <div className="adm-page-header">
        <div>
          <h1 style={{ margin: 0, display: 'flex', alignItems: 'center', gap: 8 }}>
            <Flag size={22} />
            أعلام الميزات
          </h1>
          <p style={{ margin: '6px 0 0', color: 'var(--adm-muted)', fontSize: 13 }}>
            تشغيل/إيقاف أجزاء من التطبيق بدون تحديث المتجر
          </p>
        </div>
        <button type="button" className="adm-btn adm-btn-primary" onClick={() => void handleSave()} disabled={saving || loading}>
          {saving ? 'جارٍ الحفظ...' : 'حفظ التغييرات'}
        </button>
      </div>

      {error ? <p className="adm-error">{error}</p> : null}
      {success ? <p style={{ color: 'var(--adm-success, #0a7)' }}>{success}</p> : null}

      {loading ? (
        <p style={{ color: 'var(--adm-muted)', display: 'flex', alignItems: 'center', gap: 8 }}>
          <LoaderCircle size={16} className="adm-spin" />
          جاري التحميل...
        </p>
      ) : (
        <>
          {updatedAt ? (
            <p style={{ fontSize: 12, color: 'var(--adm-muted)', marginBottom: 16 }}>
              آخر تحديث: {new Date(updatedAt).toLocaleString('ar-IQ')}
            </p>
          ) : null}
          {[...grouped.entries()].map(([groupId, items]) => (
            <div key={groupId} className="adm-card" style={{ marginBottom: 16 }}>
              <h2 style={{ margin: '0 0 12px', fontSize: '1rem' }}>
                {groups[groupId] || groupId}
              </h2>
              <div className="adm-table-wrap">
                <table className="adm-table">
                  <thead>
                    <tr>
                      <th>الميزة</th>
                      <th>الوصف</th>
                      <th style={{ width: 90 }}>مفعّل</th>
                    </tr>
                  </thead>
                  <tbody>
                    {items.map((def) => (
                      <tr key={def.key}>
                        <td>
                          <strong>{def.labelAr}</strong>
                          <div style={{ fontSize: 11, color: 'var(--adm-muted)', marginTop: 4 }} dir="ltr">
                            {def.key}
                          </div>
                        </td>
                        <td style={{ fontSize: 13, color: 'var(--adm-muted)' }}>{def.descriptionAr}</td>
                        <td>
                          <input
                            type="checkbox"
                            checked={draft[def.key] !== false}
                            onChange={() => toggle(def.key)}
                          />
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>
          ))}
        </>
      )}
    </div>
  );
}
