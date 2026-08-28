import React, { useCallback, useEffect, useState } from 'react';
import { Link2, MapPin, Trash2, Wand2, CheckSquare } from 'lucide-react';
import type { TaxiSavedPlace } from '../../../admin-types';
import {
  addTaxiPlaceFromMapsUrl,
  addTaxiPlacesBatch,
  deleteTaxiPlace,
  extractTaxiPlaces,
  loadTaxiPlaces,
  updateTaxiPlace,
  type ExtractedTaxiPlace,
} from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';

const OSM_CATEGORY_OPTIONS = [
  { id: 'all', label: 'الكل' },
  { id: 'education', label: 'مدارس وجامعات' },
  { id: 'health', label: 'مستشفيات وعيادات' },
  { id: 'religious', label: 'مساجد وأماكن دينية' },
  { id: 'food', label: 'مطاعم ومقاهٍ' },
  { id: 'shops', label: 'محلات وأسواق' },
  { id: 'fuel', label: 'محطات وقود' },
  { id: 'services', label: 'خدمات حكومية وبنوك' },
];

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

  // ── استخراج من منطقة ──
  const [extLat, setExtLat] = useState('32.94');
  const [extLng, setExtLng] = useState('44.78');
  const [extRadius, setExtRadius] = useState('5');
  const [extTypes, setExtTypes] = useState<string[]>(['all']);
  const [extracting, setExtracting] = useState(false);
  const [extracted, setExtracted] = useState<ExtractedTaxiPlace[]>([]);
  const [selectedIds, setSelectedIds] = useState<Set<string>>(new Set());
  const [addingBatch, setAddingBatch] = useState(false);
  const [filterText, setFilterText] = useState('');
  const [updatingId, setUpdatingId] = useState<string | null>(null);
  const [page, setPage] = useState(0);
  const pageSize = 25;
  const filteredPlaces = places.filter((place) => {
    const q = filterText.trim().toLowerCase();
    if (!q) return true;
    return place.name.toLowerCase().includes(q);
  });
  const totalPages = Math.max(1, Math.ceil(filteredPlaces.length / pageSize));
  const safePage = Math.min(page, totalPages - 1);
  const pageItems = filteredPlaces.slice(safePage * pageSize, (safePage + 1) * pageSize);

  const refresh = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const data = await loadTaxiPlaces(token);
      setPlaces(data.places ?? []);
      setPage(0);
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
      setPlaces(result.place ? [...places, result.place] : places);
      await refresh();
      setMapsUrl('');
      setName('');
      setSuccess('تمت إضافة المكان — يظهر في التطبيق بدون تحديث.');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشلت إضافة المكان.');
    } finally {
      setSaving(false);
    }
  };

  const handlePatch = async (
    place: TaxiSavedPlace,
    patch: Partial<Pick<TaxiSavedPlace, 'kind' | 'quickPick' | 'enabled'>>,
  ) => {
    setUpdatingId(place.id);
    setError('');
    try {
      const result = await updateTaxiPlace(token, place.id, patch);
      setPlaces((prev) =>
        prev.map((item) => (item.id === place.id ? { ...item, ...result.place } : item)),
      );
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل تحديث المكان.');
    } finally {
      setUpdatingId(null);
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

  const toggleType = (typeId: string) => {
    setExtTypes((prev) => {
      if (typeId === 'all') return ['all'];
      const next = prev.filter((t) => t !== 'all');
      return next.includes(typeId) ? next.filter((t) => t !== typeId) : [...next, typeId];
    });
  };

  const handleExtract = async () => {
    const lat = Number(extLat);
    const lng = Number(extLng);
    const radius = Number(extRadius);
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || !Number.isFinite(radius) || radius <= 0) {
      setError('أدخل إحداثيات مركز صحيحة ونصف قطر موجباً.');
      setExtracted([]);
      return;
    }
    setExtracting(true);
    setError('');
    setSuccess('');
    setExtracted([]);
    setSelectedIds(new Set());
    try {
      const types = extTypes.length ? extTypes : ['all'];
      const data = await extractTaxiPlaces(token, { latitude: lat, longitude: lng, radiusKm: radius, types });
      setExtracted(data.results ?? []);
      if (!data.results.length) setError('لم يُعثر على أماكن بهذه المنطقة والأنواع. جرّب زيادة النطاق.');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل الاستخراج.');
    } finally {
      setExtracting(false);
    }
  };

  const toggleSelected = (index: number) => {
    setSelectedIds((prev) => {
      const next = new Set(prev);
      if (next.has(String(index))) next.delete(String(index));
      else next.add(String(index));
      return next;
    });
  };

  const handleAddSelected = async () => {
    const selected = extracted.filter((_, i) => selectedIds.has(String(i)));
    if (!selected.length) {
      setError('اختر أماكن من القائمة أولاً.');
      return;
    }
    setAddingBatch(true);
    setError('');
    setSuccess('');
    try {
      const result = await addTaxiPlacesBatch(token, selected);
      setSuccess(`أُضيف ${result.added.length} مكاناً.${result.skipped.length ? ` (تخطّى ${result.skipped.length} مكرراً)` : ''}`);
      setExtracted([]);
      setSelectedIds(new Set());
      await refresh();
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل إضافة الأماكن.');
    } finally {
      setAddingBatch(false);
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
              الصق رابط مشاركة من Google Maps لإضافة مكان جديد. يُرفض فقط إذا كان نفس الاسم أو نفس الرابط مسجّلاً مسبقاً.
            </p>
          </div>
        </div>
      </div>

      <form className="adm-card" onSubmit={handleAdd} style={{ marginBottom: 20 }}>
        <h2 style={{ margin: '0 0 12px', fontSize: '1.05rem' }}>إضافة مكان من رابط</h2>
        <p style={{ margin: '0 0 12px', color: 'var(--adm-muted)', fontSize: '0.85rem' }}>
          تُحفظ الأماكن ضمن منطقة خدمة <strong>الصويرة</strong> حالياً. لاحقاً يمكن إضافة مناطق أخرى وأماكن تابعة لها.
        </p>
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

      <div className="adm-card" style={{ marginBottom: 20 }}>
        <h2 style={{ margin: '0 0 6px', fontSize: '1.05rem', display: 'flex', alignItems: 'center', gap: 8 }}>
          <Wand2 size={18} /> استخراج أماكن من منطقة
        </h2>
        <p style={{ margin: '0 0 14px', color: 'var(--adm-muted)', fontSize: '0.85rem' }}>
          أدخل مركز المنطقة ونصف القطر واختر الأنواع — تُستخرج الأماكن تلقائياً من OpenStreetMap، ثم اختر ما تريد إضافته.
        </p>

        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(150px, 1fr))', gap: 12 }}>
          <label className="adm-field">
            <span>خط العرض (Lat)</span>
            <input dir="ltr" type="number" step="any" value={extLat} onChange={(e) => setExtLat(e.target.value)} />
          </label>
          <label className="adm-field">
            <span>خط الطول (Lng)</span>
            <input dir="ltr" type="number" step="any" value={extLng} onChange={(e) => setExtLng(e.target.value)} />
          </label>
          <label className="adm-field">
            <span>نصف القطر (كم)</span>
            <input dir="ltr" type="number" min="0.2" max="30" step="0.5" value={extRadius} onChange={(e) => setExtRadius(e.target.value)} />
          </label>
        </div>

        <div style={{ marginTop: 12 }}>
          <span style={{ display: 'block', marginBottom: 6, fontWeight: 600, fontSize: '0.9rem' }}>الأنواع</span>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
            {OSM_CATEGORY_OPTIONS.map((opt) => (
              <label
                key={opt.id}
                style={{
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: 6,
                  padding: '6px 12px',
                  borderRadius: 999,
                  border: `1px solid ${extTypes.includes(opt.id) ? 'var(--adm-brand, #145B66)' : 'var(--adm-border, #ddd)'}`,
                  background: extTypes.includes(opt.id) ? 'var(--adm-brand-soft, rgba(20,91,102,.08))' : 'transparent',
                  cursor: 'pointer',
                  fontSize: '0.85rem',
                }}
              >
                <input type="checkbox" checked={extTypes.includes(opt.id)} onChange={() => toggleType(opt.id)} style={{ margin: 0 }} />
                {opt.label}
              </label>
            ))}
          </div>
        </div>

        <div style={{ marginTop: 14, display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
          <button type="button" className="adm-btn adm-btn-primary" onClick={() => void handleExtract()} disabled={extracting}>
            <Wand2 size={16} />
            {extracting ? 'جارٍ الاستخراج...' : 'استخراج الأماكن'}
          </button>
          {extracted.length > 0 ? (
            <span style={{ color: 'var(--adm-muted)', fontSize: '0.85rem' }}>وُجد {extracted.length} مكاناً</span>
          ) : null}
        </div>

        {extracted.length > 0 ? (
          <div style={{ marginTop: 14 }}>
            <div className="adm-table-wrap" style={{ maxHeight: 380, overflow: 'auto' }}>
              <table className="adm-table">
                <thead>
                  <tr>
                    <th style={{ width: 40 }}>
                      <input
                        type="checkbox"
                        checked={selectedIds.size === extracted.length}
                        onChange={() => {
                          setSelectedIds(selectedIds.size === extracted.length ? new Set() : new Set(extracted.map((_, i) => String(i))));
                        }}
                      />
                    </th>
                    <th>الاسم</th>
                    <th>التصنيف</th>
                    <th>الإحداثيات</th>
                  </tr>
                </thead>
                <tbody>
                  {extracted.map((item, index) => (
                    <tr key={`${item.name}-${index}`}>
                      <td>
                        <input type="checkbox" checked={selectedIds.has(String(index))} onChange={() => toggleSelected(index)} />
                      </td>
                      <td>
                        <strong>{item.name}</strong>
                      </td>
                      <td style={{ fontSize: '0.85rem', color: 'var(--adm-muted)' }}>{item.category}</td>
                      <td dir="ltr" style={{ fontSize: '0.8rem' }}>
                        {item.latitude.toFixed(5)}, {item.longitude.toFixed(5)}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <div style={{ marginTop: 12 }}>
              <button type="button" className="adm-btn adm-btn-primary" onClick={() => void handleAddSelected()} disabled={addingBatch || selectedIds.size === 0}>
                <CheckSquare size={16} />
                {addingBatch ? 'جارٍ الإضافة...' : `إضافة المحدد (${selectedIds.size})`}
              </button>
            </div>
          </div>
        ) : null}
      </div>

      <div className="adm-card">
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 12, gap: 12, flexWrap: 'wrap' }}>
          <h2 style={{ margin: 0, fontSize: '1.05rem' }}>الأماكن المحفوظة ({places.length})</h2>
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            <input
              type="search"
              className="adm-input"
              placeholder="بحث بالاسم..."
              value={filterText}
              onChange={(e) => {
                setFilterText(e.target.value);
                setPage(0);
              }}
              style={{ minWidth: 200 }}
            />
            <button type="button" className="adm-btn adm-btn-secondary" onClick={() => void refresh()} disabled={loading}>
              تحديث
            </button>
          </div>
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
                  <th>النوع</th>
                  <th>معروف</th>
                  <th>مفعّل</th>
                  <th>المنطقة</th>
                  <th>الإحداثيات</th>
                  <th>الرابط</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {pageItems.map((place) => (
                  <tr key={place.id}>
                    <td>
                      <strong>{place.name}</strong>
                      {place.updatedAt ? (
                        <div style={{ color: 'var(--adm-muted)', fontSize: '0.8rem', marginTop: 4 }}>
                          آخر تحديث: {formatDate(place.updatedAt)}
                        </div>
                      ) : null}
                    </td>
                    <td>
                      <select
                        className="adm-input"
                        value={place.kind || 'poi'}
                        disabled={updatingId === place.id}
                        onChange={(e) =>
                          void handlePatch(place, {
                            kind: e.target.value as TaxiSavedPlace['kind'],
                          })
                        }
                      >
                        <option value="neighborhood">حي</option>
                        <option value="landmark">معلم</option>
                        <option value="poi">مكان</option>
                      </select>
                    </td>
                    <td>
                      <input
                        type="checkbox"
                        checked={place.quickPick === true}
                        disabled={updatingId === place.id}
                        onChange={(e) => void handlePatch(place, { quickPick: e.target.checked })}
                      />
                    </td>
                    <td>
                      <input
                        type="checkbox"
                        checked={place.enabled !== false}
                        disabled={updatingId === place.id}
                        onChange={(e) => void handlePatch(place, { enabled: e.target.checked })}
                      />
                    </td>
                    <td>{place.serviceAreaNameAr || 'الصويرة'}</td>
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
        {totalPages > 1 ? (
          <div
            style={{
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'center',
              gap: 8,
              marginTop: 14,
              flexWrap: 'wrap',
            }}
          >
            <button
              type="button"
              className="adm-btn adm-btn-secondary adm-btn-sm"
              disabled={safePage === 0}
              onClick={() => setPage((p) => Math.max(0, p - 1))}
            >
              السابق
            </button>
            {Array.from({ length: totalPages }, (_, i) => i).map((i) => (
              <button
                key={i}
                type="button"
                className={`adm-btn adm-btn-sm ${i === safePage ? 'adm-btn-primary' : 'adm-btn-secondary'}`}
                style={{ minWidth: 34 }}
                onClick={() => setPage(i)}
              >
                {i + 1}
              </button>
            ))}
            <button
              type="button"
              className="adm-btn adm-btn-secondary adm-btn-sm"
              disabled={safePage >= totalPages - 1}
              onClick={() => setPage((p) => Math.min(totalPages - 1, p + 1))}
            >
              التالي
            </button>
            <span style={{ color: 'var(--adm-muted)', fontSize: '0.85rem', marginInlineStart: 6 }}>
              {safePage * pageSize + 1}–{Math.min((safePage + 1) * pageSize, filteredPlaces.length)} من {filteredPlaces.length}
            </span>
          </div>
        ) : null}
      </div>
    </div>
  );
}

function formatDate(value: string) {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  return date.toLocaleString('en-GB', {
    timeZone: 'Asia/Baghdad',
    dateStyle: 'short',
    timeStyle: 'short',
    numberingSystem: 'latn',
  });
}
