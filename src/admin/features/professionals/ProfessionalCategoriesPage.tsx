import React, { useEffect, useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import type { ProfessionalCategoryItem } from '../../../admin-types';
import { saveAdminProfessionalCategories } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import { useProfessionalCategories } from './useProfessionalCategories';

const SLUG_RE = /^[a-z][a-z0-9_]{1,48}$/;

export function ProfessionalCategoriesPage() {
  const token = useAdminToken();
  const qc = useQueryClient();
  const { data, isLoading } = useProfessionalCategories();
  const [items, setItems] = useState<ProfessionalCategoryItem[]>([]);
  const [newId, setNewId] = useState('');
  const [newLabelAr, setNewLabelAr] = useState('');
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');

  useEffect(() => {
    if (data?.items) setItems(data.items);
  }, [data?.items]);

  const saveMutation = useMutation({
    mutationFn: () => saveAdminProfessionalCategories(token, items),
    onSuccess: async () => {
      await qc.invalidateQueries({ queryKey: ['professional-categories'] });
      setSuccess('تم حفظ المهن بنجاح.');
      setError('');
    },
    onError: (err: unknown) => {
      setSuccess('');
      setError(err instanceof Error ? err.message : 'فشل الحفظ');
    },
  });

  const addCategory = () => {
    const id = newId.trim().toLowerCase();
    const labelAr = newLabelAr.trim();
    if (!id || !labelAr) {
      setError('أدخل معرّف المهنة واسمها بالعربية.');
      return;
    }
    if (!SLUG_RE.test(id)) {
      setError('المعرّف: حروف إنجليزية صغيرة وأرقام و _ فقط (مثال: pool_cleaner)');
      return;
    }
    if (items.some((item) => item.id === id)) {
      setError('هذا المعرّف مستخدم مسبقاً.');
      return;
    }
    setItems((prev) => [
      ...prev,
      { id, labelAr, labelEn: labelAr, enabled: true, builtin: false, sortOrder: prev.length + 1 },
    ]);
    setNewId('');
    setNewLabelAr('');
    setError('');
    setSuccess('');
  };

  const updateItem = (id: string, patch: Partial<ProfessionalCategoryItem>) => {
    setItems((prev) => prev.map((item) => (item.id === id ? { ...item, ...patch } : item)));
    setSuccess('');
  };

  const removeItem = (id: string) => {
    const target = items.find((item) => item.id === id);
    if (target?.builtin) {
      setError('لا يمكن حذف مهنة أساسية — يمكنك إيقافها فقط.');
      return;
    }
    setItems((prev) => prev.filter((item) => item.id !== id));
    setError('');
    setSuccess('');
  };

  return (
    <div>
      <div className="adm-page-header">
        <div>
          <h1>إدارة مهن المهنيين</h1>
          <p style={{ margin: 0, color: 'var(--adm-muted)', fontSize: '0.9rem' }}>
            أضف أو عدّل المهن من هنا دون تحديث التطبيق. المعرّف يُستخدم داخلياً ولا يُغيّر بعد الإضافة.
          </p>
        </div>
        <button
          type="button"
          className="adm-btn adm-btn-primary"
          disabled={saveMutation.isPending || isLoading}
          onClick={() => saveMutation.mutate()}
        >
          {saveMutation.isPending ? 'جار الحفظ...' : 'حفظ التغييرات'}
        </button>
      </div>

      <div className="adm-card" style={{ marginBottom: 16 }}>
        <h3 style={{ marginTop: 0 }}>إضافة مهنة جديدة</h3>
        <div className="adm-grid adm-grid-2">
          <div className="adm-field">
            <label className="adm-label">المعرّف (إنجليزي)</label>
            <input
              className="adm-input"
              dir="ltr"
              placeholder="مثال: glass_work"
              value={newId}
              onChange={(e) => setNewId(e.target.value)}
            />
          </div>
          <div className="adm-field">
            <label className="adm-label">اسم المهنة بالعربية *</label>
            <input
              className="adm-input"
              placeholder="مثال: أعمال زجاج"
              value={newLabelAr}
              onChange={(e) => setNewLabelAr(e.target.value)}
            />
          </div>
        </div>
        <button type="button" className="adm-btn adm-btn-secondary" onClick={addCategory}>
          + إضافة للقائمة
        </button>
      </div>

      {error && <p className="adm-error">{error}</p>}
      {success && <p style={{ color: 'var(--adm-success, #16a34a)' }}>{success}</p>}

      <div className="adm-card">
        {isLoading ? (
          <p>جار التحميل...</p>
        ) : (
          <table className="adm-table">
            <thead>
              <tr>
                <th>الاسم</th>
                <th>المعرّف</th>
                <th>النوع</th>
                <th>مفعّلة</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              {items.map((item) => (
                <tr key={item.id}>
                  <td>
                    <input
                      className="adm-input"
                      value={item.labelAr}
                      onChange={(e) => updateItem(item.id, { labelAr: e.target.value })}
                    />
                  </td>
                  <td dir="ltr">{item.id}</td>
                  <td>{item.builtin ? 'أساسية' : 'مخصصة'}</td>
                  <td>
                    <input
                      type="checkbox"
                      checked={item.enabled !== false}
                      onChange={(e) => updateItem(item.id, { enabled: e.target.checked })}
                    />
                  </td>
                  <td>
                    {!item.builtin && (
                      <button
                        type="button"
                        className="adm-btn adm-btn-danger"
                        onClick={() => removeItem(item.id)}
                      >
                        حذف
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </div>
  );
}
