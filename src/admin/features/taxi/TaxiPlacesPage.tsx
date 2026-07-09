import React, { useCallback, useEffect, useState } from 'react';
import { Link2, MapPin, Trash2 } from 'lucide-react';
import type { TaxiSavedPlace } from '../../../admin-types';
import { addTaxiPlaceFromMapsUrl, deleteTaxiPlace, loadTaxiPlaces } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';

export function TaxiPlacesPage() {
  const token = useAdminToken();
  const [places, setPlaces] = useState<TaxiSavedPlace[]>([]);
  const [loading, setLoading] = useState(true);
  const [mapsUrl, setMapsUrl] = useState('');
  const [name, setName] = useState('');
  const [saving, setSaving] = useState(false);
  const [deletingId, setDeletingId] = useState<string | null>(null);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = await loadTaxiPlaces(token);
      setPlaces(data.places ?? []);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذر تحميل الأماكن.');
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  const handleAdd = async (e: React.FormEvent) => {
    e.preventDefault();
    const url = mapsUrl.trim();
    if (!url) {
      setError('الصق رابط Google Maps أولاً.');
      return;
    }
    setSaving(true);
    setError('');
    setSuccess('');
    try {
      const result = await addTaxiPlaceFromMapsUrl(token, {
        mapsUrl: url,
        name: name.trim() || undefined,
      });
      setPlaces(result.place ? mergePlace(places, result.place) : places);
      await refresh();
      setMapsUrl('');
      setName('');
      setSuccess(result.updated ? 'تم تحديث المكان الموجود.' : 'تمت إضافة المكان — يظهر في التطبيق بدون تحديث.');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشلت إضافة المكان.');
    } finally {
      setSaving(false);
    }
  };

  const handleDelete = async (place: TaxiSavedPlace) => {
    if (!window.confirm(`حذف «${place.name}» من قائمة التكسي؟`)) return;
    setDeletingId(place.id);
    setError('');
    setSuccess('');
    try {
      await deleteTaxiPlace(token, place.id);
      setPlaces((prev) => prev.filter((item) => item.id !== place.id));
      setSuccess('تم حذف المكان.');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل الحذف.');
    } finally {
      setDeletingId(null);
    }
  };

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
            <MapPin size={22} />
          </div>
          <div>
            <h1 style={{ margin: 0 }}>أماكن التكسي</h1>
            <p style={{ margin: '4px 0 0', color: 'var(--adm-muted)', fontSize: '0.9rem' }}>
              الصق رابط مشاركة من Google Maps لإضافة مكان جديد. يظهر في بحث التكسي فوراً بدون بناء تطبيق جديد.
            </p>
          </div>
        </div>
      </div>

      <form className="adm-card" onSubmit={handleAdd} style={{ marginBottom: 20 }}>
        <h2 style={{ margin: '0 0 12px', fontSize: '1.05rem' }}>إضافة مكان من رابط</h2>
        <label className="adm-field">
          <span>رابط Google Maps</span>
          <input
            type="url"
            dir="ltr"
            placeholder="https://maps.app.goo.gl/..."
            value={mapsUrl}
            onChange={(e) => setMapsUrl(e.target.value)}
            required
          />
        </label>
        <label className="adm-field">
          <span>الاسم (اختياري — يُستخرج تلقائياً من الرابط إن أمكن)</span>
          <input
            type="text"
            placeholder="مثال: مجمع الكفيل"
            value={name}
            onChange={(e) => setName(e.target.value)}
          />
        </label>
        <div style={{ display: 'flex', gap: 10, alignItems: 'center', flexWrap: 'wrap' }}>
          <button type="submit" className="adm-btn adm-btn-primary" disabled={saving}>
            <Link2 size={16} />
            {saving ? 'جاري الإضافة...' : 'إضافة المكان'}
          </button>
          <span style={{ color: 'var(--adm-muted)', fontSize: '0.85rem' }}>
            من تطبيق الخرائط: مشاركة → نسخ الرابط → لصق هنا
          </span>
        </div>
        {error ? <p className="adm-error" style={{ marginTop: 12 }}>{error}</p> : null}
        {success ? (
          <p style={{ marginTop: 12, color: 'var(--adm-success, #16a34a)' }}>{success}</p>
        ) : null}
      </form>

      <div className="adm-card">
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 12 }}>
          <h2 style={{ margin: 0, fontSize: '1.05rem' }}>الأماكن المحفوظة ({places.length})</h2>
          <button type="button" className="adm-btn adm-btn-secondary" onClick={() => void refresh()} disabled={loading}>
            تحديث
          </button>
        </div>

        {loading ? (
          <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
        ) : places.length === 0 ? (
          <p style={{ color: 'var(--adm-muted)' }}>لا توجد أماكن محفوظة بعد. أضف أول مكان من رابط أعلاه.</p>
        ) : (
          <div className="adm-table-wrap">
            <table className="adm-table">
              <thead>
                <tr>
                  <th>الاسم</th>
                  <th>الإحداثيات</th>
                  <th>الرابط</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {places.map((place) => (
                  <tr key={place.id}>
                    <td>
                      <strong>{place.name}</strong>
                      {place.updatedAt ? (
                        <div style={{ color: 'var(--adm-muted)', fontSize: '0.8rem', marginTop: 4 }}>
                          آخر تحديث: {formatDate(place.updatedAt)}
                        </div>
                      ) : null}
                    </td>
                    <td dir="ltr" style={{ fontSize: '0.85rem' }}>
                      {place.latitude.toFixed(5)}, {place.longitude.toFixed(5)}
                    </td>
                    <td>
                      {place.mapsUrl ? (
                        <a href={place.mapsUrl} target="_blank" rel="noreferrer" style={{ fontSize: '0.85rem' }}>
                          فتح الخريطة
                        </a>
                      ) : (
                        '—'
                      )}
                    </td>
                    <td>
                      <button
                        type="button"
                        className="adm-btn adm-btn-danger adm-btn-sm"
                        disabled={deletingId === place.id}
                        onClick={() => void handleDelete(place)}
                      >
                        <Trash2 size={14} />
                        {deletingId === place.id ? '...' : 'حذف'}
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}

function mergePlace(list: TaxiSavedPlace[], place: TaxiSavedPlace) {
  const index = list.findIndex((item) => item.id === place.id);
  if (index < 0) return [...list, place];
  const next = [...list];
  next[index] = place;
  return next;
}

function formatDate(value: string) {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  return date.toLocaleString('ar-IQ', { dateStyle: 'short', timeStyle: 'short' });
}
