import React, { useMemo } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { loadModerationPendingSummary } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';

export function ModerationOverviewPage() {
  const token = useAdminToken();
  const { data, isLoading: loading } = useQuery({
    queryKey: ['moderation-pending-summary'],
    queryFn: () => loadModerationPendingSummary(token),
    staleTime: 20_000,
  });

  const stats = useMemo(() => {
    const counts = data?.counts;
    const products = Number(counts?.products || 0);
    const realEstate = Number(counts?.realEstate || 0);
    const cars = Number(counts?.cars || 0);
    const used = Number(counts?.used || 0);
    const offers = Number(counts?.offers || 0);
    const globalShopping = Number(counts?.globalShopping || 0);
    const globalStoreVerifications = Number(counts?.globalStoreVerifications || 0);
    const accounts = Number(counts?.accounts || 0);
    const tourism = Number(counts?.tourism || 0);
    const healthBeauty = Number(counts?.healthBeauty || 0);
    const professionals = Number(counts?.professionals || 0);
    const drivers = Number(counts?.drivers || 0);
    const couriers = Number(counts?.couriers || 0);
    return {
      products,
      realEstate,
      cars,
      used,
      offers,
      globalShopping,
      globalStoreVerifications,
      accounts,
      tourism,
      healthBeauty,
      professionals,
      drivers,
      couriers,
      total: Number(data?.total || 0),
    };
  }, [data]);

  const links = [
    { to: '/admin/moderation/products', label: 'منتجات وطعام', count: stats.products },
    { to: '/admin/moderation/real-estate', label: 'عقارات', count: stats.realEstate },
    { to: '/admin/moderation/cars', label: 'سيارات', count: stats.cars },
    { to: '/admin/moderation/used', label: 'مستعمل', count: stats.used },
    {
      to: '/admin/moderation/global-shopping',
      label: 'تسوق من الخارج',
      count: stats.globalShopping,
    },
    {
      to: '/admin/moderation/global-store-verifications',
      label: 'توثيق الأرقام والأكواد',
      count: stats.globalStoreVerifications,
    },
    { to: '/admin/moderation/offers', label: 'عروض زبائن', count: stats.offers },
    { to: '/admin/moderation/accounts', label: 'حسابات متاجر', count: stats.accounts },
    { to: '/admin/moderation/tourism', label: 'سياحة', count: stats.tourism },
    { to: '/admin/moderation/health-beauty', label: 'صحة وجمال', count: stats.healthBeauty },
    { to: '/admin/moderation/professionals', label: 'مهنيين', count: stats.professionals },
    { to: '/admin/moderation/drivers', label: 'سائقين', count: stats.drivers },
    { to: '/admin/moderation/couriers', label: 'مندوبين', count: stats.couriers },
  ];

  return (
    <div>
      <div className="adm-grid adm-grid-3" style={{ marginBottom: 24 }}>
        <div className="adm-stat-card">
          <div className="adm-stat-value">{loading ? '…' : stats.total}</div>
          <div className="adm-stat-label">إجمالي العناصر المعلقة</div>
        </div>
        <div className="adm-stat-card">
          <div className="adm-stat-value">
            {loading
              ? '…'
              : stats.products +
                stats.realEstate +
                stats.cars +
                stats.used +
                stats.globalShopping +
                stats.offers}
          </div>
          <div className="adm-stat-label">منتجات وإعلانات</div>
        </div>
        <div className="adm-stat-card">
          <div className="adm-stat-value">
            {loading
              ? '…'
              : stats.accounts +
                stats.professionals +
                stats.tourism +
                stats.healthBeauty +
                stats.drivers +
                stats.couriers}
          </div>
          <div className="adm-stat-label">حسابات وبروفايلات</div>
        </div>
      </div>

      <div className="adm-card">
        <h3 style={{ marginTop: 0 }}>مراجعة سريعة</h3>
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
          {links.map(({ to, label, count }) => (
            <Link key={to} to={to} className="adm-btn adm-btn-secondary">
              {label} ({loading ? '…' : count})
            </Link>
          ))}
        </div>
      </div>

      {!loading && stats.total === 0 && (
        <div className="adm-card" style={{ marginTop: 16 }}>
          <p style={{ margin: 0, color: 'var(--adm-muted)', lineHeight: 1.7 }}>
            لا توجد عناصر معلقة حالياً. عندما ينشر تاجر منتجاً جديداً سيظهر في{' '}
            <Link to="/admin/moderation/products">منتجات وطعام</Link>. حسابات المهنيين
            والصحة والجمال تظهر في أقسامها المخصصة أعلاه.
          </p>
        </div>
      )}

      <div className="adm-card" style={{ marginTop: 16 }}>
        <h3 style={{ marginTop: 0 }}>كيف تعمل الموافقات؟</h3>
        <ul style={{ margin: 0, paddingInlineStart: 20, color: 'var(--adm-muted)', lineHeight: 1.8 }}>
          <li>
            <strong>متاجر ومطاعم:</strong> الحساب يُفعَّل مباشرة — راجع المنتجات والأطعمة المنشورة فقط.
          </li>
          <li>
            <strong>مهنيين / سياحة / صحة وجمال:</strong> يحتاجون موافقة على الحساب قبل الظهور.
          </li>
          <li>عند الموافقة أو الرفض يُرسل إشعار للمستخدم على هاتفه.</li>
        </ul>
      </div>
    </div>
  );
}
