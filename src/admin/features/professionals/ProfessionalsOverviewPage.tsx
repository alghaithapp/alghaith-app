import React, { useMemo } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { loadProfessionals } from '../../../admin-api';
import { PROFESSIONAL_CATEGORIES } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { isMerchantAccountPending } from '../../utils/moderation';
import { useProfessionalCategories, enabledProfessionalCategories } from './useProfessionalCategories';

export function ProfessionalsOverviewPage() {
  const token = useAdminToken();
  const { data: categoriesData } = useProfessionalCategories();
  const categories = enabledProfessionalCategories(categoriesData);
  const { data = [], isLoading } = useQuery({
    queryKey: ['professionals'],
    queryFn: () => loadProfessionals(token),
    refetchOnMount: 'always',
  });

  const pending = useMemo(
    () => data.filter((p) => isMerchantAccountPending(p)),
    [data],
  );
  const approved = useMemo(() => data.filter((p) => p.isApproved), [data]);
  const frozen = useMemo(() => data.filter((p) => p.isFrozen), [data]);

  const byCategory = useMemo(() => {
    const map: Record<string, number> = {};
    for (const cat of categories) map[cat.id] = 0;
    for (const row of data) {
      const id = row.professionalCategoryId || '_other';
      map[id] = (map[id] || 0) + 1;
    }
    return map;
  }, [data, categories]);

  const topSpecialties = useMemo(() => {
    const labelById = new Map(categories.map((cat) => [cat.id, cat.label]));
    for (const cat of PROFESSIONAL_CATEGORIES) {
      if (!labelById.has(cat.id)) labelById.set(cat.id, cat.label);
    }
    labelById.set('_other', 'أخرى');

    const ranked = Object.entries(byCategory)
      .map(([id, count]) => ({
        id,
        label: labelById.get(id) || id,
        count: Number(count),
      }))
      .sort((a, b) => b.count - a.count || a.label.localeCompare(b.label, 'ar'));

    const withProfessionals = ranked.filter((row) => row.count > 0).slice(0, 6);
    if (withProfessionals.length > 0) return withProfessionals;

    return categories.slice(0, 6).map((cat) => ({
      id: cat.id,
      label: cat.label,
      count: 0,
    }));
  }, [byCategory, categories]);

  return (
    <div>
      <div className="adm-grid adm-grid-3" style={{ marginBottom: 24 }}>
        <div className="adm-card">
          <div className="adm-stat-value">{data.length}</div>
          <div className="adm-stat-label">إجمالي المهنيين</div>
        </div>
        <div className="adm-card">
          <div className="adm-stat-value">{pending.length}</div>
          <div className="adm-stat-label">بانتظار الموافقة</div>
        </div>
        <div className="adm-card">
          <div className="adm-stat-value">{approved.length}</div>
          <div className="adm-stat-label">معتمدون</div>
        </div>
        <div className="adm-card">
          <div className="adm-stat-value">{frozen.length}</div>
          <div className="adm-stat-label">مجمّدون</div>
        </div>
      </div>

      <div className="adm-grid adm-grid-2" style={{ marginBottom: 24 }}>
        <div className="adm-card">
          <h3 style={{ marginTop: 0 }}>إجراءات سريعة</h3>
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            <Link to="/admin/professionals/pending" className="adm-btn adm-btn-primary">
              طلبات الموافقة ({pending.length})
            </Link>
            <Link to="/admin/professionals/list" className="adm-btn adm-btn-secondary">
              كل المهنيين
            </Link>
            <Link to="/admin/professionals/categories" className="adm-btn adm-btn-secondary">
              إدارة المهن
            </Link>
            <Link to="/admin/professionals/new" className="adm-btn adm-btn-secondary">
              تسجيل مهني جديد
            </Link>
          </div>
        </div>
        <div className="adm-card">
          <h3 style={{ marginTop: 0 }}>أكثر التخصصات</h3>
          {topSpecialties.length === 0 ? (
            <p style={{ margin: 0, color: 'var(--adm-muted)', fontSize: '0.9rem' }}>لا توجد مهن مفعّلة حالياً.</p>
          ) : (
            topSpecialties.map((cat) => (
              <div key={cat.id} style={{ display: 'flex', justifyContent: 'space-between', marginBottom: 8 }}>
                <span>{cat.label}</span>
                <span className="adm-badge adm-badge-muted">{cat.count}</span>
              </div>
            ))
          )}
        </div>
      </div>

      {isLoading && <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>}
    </div>
  );
}
