import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { LayoutGrid, LoaderCircle } from 'lucide-react';
import {
  TOGGLEABLE_HOME_CATEGORIES,
  type HomeCategoryPlatformOverride,
} from '../../../admin-types';
import { loadHomeCategoriesConfig, saveHomeCategoriesConfig } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';

type PlatformKey = 'default' | 'android' | 'ios' | 'web';

const PLATFORMS: Array<{ key: PlatformKey; label: string }> = [
  { key: 'default', label: 'الكل' },
  { key: 'android', label: 'أندرويد' },
  { key: 'ios', label: 'آيفون' },
  { key: 'web', label: 'ويب' },
];

/** أقسام الرئيسية القابلة للتحكم (من القائمة المعتمدة). */
const HOME_CATEGORIES = TOGGLEABLE_HOME_CATEGORIES;

function isEnabled(
  override: HomeCategoryPlatformOverride | undefined,
  platform: PlatformKey,
): boolean {
  if (!override) return true;
  const direct = override[platform];
  if (typeof direct === 'boolean') return direct;
  if (platform !== 'default' && typeof override.default === 'boolean') {
    return override.default;
  }
  return true;
}

function setPlatformEnabled(
  override: HomeCategoryPlatformOverride | undefined,
  platform: PlatformKey,
  enabled: boolean,
): HomeCategoryPlatformOverride {
  return {
    ...(override || {}),
    [platform]: enabled,
  };
}

export function HomeCategoriesPage() {
  const token = useAdminToken();
  const [draft, setDraft] = useState<Record<string, HomeCategoryPlatformOverride>>({});
  const [updatedAt, setUpdatedAt] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = await loadHomeCategoriesConfig(token);
      setDraft(data.overrides ?? {});
      setUpdatedAt(data.updatedAt ?? null);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذر تحميل أقسام الرئيسية.');
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const rows = useMemo(() => HOME_CATEGORIES, []);

  const toggle = (categoryId: string, platform: PlatformKey) => {
    setDraft((prev) => {
      const current = prev[categoryId];
      const nextEnabled = !isEnabled(current, platform);
      return {
        ...prev,
        [categoryId]: setPlatformEnabled(current, platform, nextEnabled),
      };
    });
    setSuccess('');
  };

  const setAllForPlatform = (platform: PlatformKey, enabled: boolean) => {
    setDraft((prev) => {
      const next = { ...prev };
      for (const cat of rows) {
        next[cat.id] = setPlatformEnabled(next[cat.id], platform, enabled);
      }
      return next;
    });
    setSuccess('');
  };

  const handleSave = async () => {
    setSaving(true);
    setError('');
    setSuccess('');
    try {
      const result = await saveHomeCategoriesConfig(token, draft);
      setDraft(result.overrides ?? draft);
      setUpdatedAt(result.updatedAt ?? null);
      setSuccess('تم الحفظ — يظهر التغيير بعد تحديث أقسام الرئيسية في التطبيق.');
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
            <LayoutGrid size={22} />
            أقسام الصفحة الرئيسية
          </h1>
          <p style={{ margin: '6px 0 0', color: 'var(--adm-muted)', fontSize: 13 }}>
            إظهار أو إخفاء أقسام الرئيسية في التطبيق حسب المنصة — بدون تحديث المتجر
          </p>
        </div>
        <button
          type="button"
          className="adm-btn adm-btn-primary"
          onClick={() => void handleSave()}
          disabled={saving || loading}
        >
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
            <p style={{ fontSize: 12, color: 'var(--adm-muted)', marginBottom: 12 }}>
              آخر تحديث: {new Date(updatedAt).toLocaleString('ar-IQ')}
            </p>
          ) : null}

          <div className="adm-card" style={{ marginBottom: 16 }}>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 12 }}>
              {PLATFORMS.map((p) => (
                <React.Fragment key={p.key}>
                  <button
                    type="button"
                    className="adm-btn adm-btn-secondary"
                    onClick={() => setAllForPlatform(p.key, true)}
                  >
                    إظهار الكل · {p.label}
                  </button>
                  <button
                    type="button"
                    className="adm-btn adm-btn-secondary"
                    onClick={() => setAllForPlatform(p.key, false)}
                  >
                    إخفاء الكل · {p.label}
                  </button>
                </React.Fragment>
              ))}
            </div>
            <p style={{ margin: 0, fontSize: 12, color: 'var(--adm-muted)' }}>
              عمود «الكل» يطبَّق عندما لا يوجد إعداد خاص بالمنصة. إذا عطّلت أندرويد فقط يبقى القسم ظاهراً في
              آيفون.
            </p>
          </div>

          <div className="adm-card">
            <div className="adm-table-wrap">
              <table className="adm-table">
                <thead>
                  <tr>
                    <th>القسم</th>
                    {PLATFORMS.map((p) => (
                      <th key={p.key} style={{ width: 100, textAlign: 'center' }}>
                        {p.label}
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {rows.map((cat) => (
                    <tr key={cat.id}>
                      <td>
                        <div style={{ fontWeight: 700 }}>{cat.titleAr}</div>
                        <div style={{ fontSize: 11, color: 'var(--adm-muted)' }} dir="ltr">
                          {cat.id}
                        </div>
                      </td>
                      {PLATFORMS.map((p) => {
                        const on = isEnabled(draft[cat.id], p.key);
                        return (
                          <td key={p.key} style={{ textAlign: 'center' }}>
                            <input
                              type="checkbox"
                              checked={on}
                              onChange={() => toggle(cat.id, p.key)}
                              aria-label={`${cat.titleAr} — ${p.label}`}
                            />
                          </td>
                        );
                      })}
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        </>
      )}
    </div>
  );
}
