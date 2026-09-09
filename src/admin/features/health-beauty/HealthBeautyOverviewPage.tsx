import React, { useMemo } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { loadMerchants } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import { isMerchantAccountPending } from '../../utils/moderation';
import { AdminAvatar, pickMerchantAvatarUrl } from '../../components/AdminAvatar';
import {
  HEALTH_BEAUTY_CATEGORIES,
  isHealthBeautyMerchant,
  matchesHealthBeautySubCategory,
} from './constants';

export function HealthBeautyOverviewPage() {
  const token = useAdminToken();
  const { data = [], isLoading } = useQuery({
    queryKey: ['merchants'],
    queryFn: () => loadMerchants(token),
    refetchOnMount: 'always',
  });

  const healthMerchants = useMemo(
    () => data.filter(isHealthBeautyMerchant),
    [data],
  );

  const pending = useMemo(
    () => healthMerchants.filter(isMerchantAccountPending),
    [healthMerchants],
  );

  const counts = useMemo(() => {
    const map: Record<string, number> = {};
    for (const cat of HEALTH_BEAUTY_CATEGORIES) {
      map[cat.id] = healthMerchants.filter((m) =>
        matchesHealthBeautySubCategory(m, cat.id),
      ).length;
    }
    return map;
  }, [healthMerchants]);

  return (
    <div>
      {pending.length > 0 && (
        <div className="adm-card" style={{ marginBottom: 24 }}>
          <div className="adm-page-header" style={{ marginBottom: 12 }}>
            <h3 style={{ margin: 0 }}>بانتظار الموافقة</h3>
            <span className="adm-badge adm-badge-warning">{pending.length}</span>
          </div>
          <div className="adm-stack-list">
            {pending.map((m) => (
              <article key={m.phone} className="adm-item-card">
                <div className="adm-item-card-head">
                  <AdminAvatar
                    src={pickMerchantAvatarUrl(m)}
                    alt={m.storeName || m.fullName || ''}
                  />
                  <div className="adm-item-card-body">
                    <h3 className="adm-item-card-title">
                      {m.storeName || m.fullName || '—'}
                    </h3>
                    <div className="adm-item-card-meta">
                      <span dir="ltr">{m.phone}</span>
                      {m.serviceSubCategory ? (
                        <span>{m.serviceSubCategory}</span>
                      ) : null}
                    </div>
                  </div>
                </div>
                <div className="adm-action-row">
                  <Link
                    to={`/admin/merchants/${encodeURIComponent(m.phone)}`}
                    className="adm-btn adm-btn-primary"
                  >
                    مراجعة والموافقة
                  </Link>
                </div>
              </article>
            ))}
          </div>
          <Link
            to="/admin/moderation/health-beauty"
            className="adm-btn adm-btn-secondary"
            style={{ marginTop: 12 }}
          >
            كل طلبات الموافقة
          </Link>
        </div>
      )}

      <div className="adm-grid adm-grid-3" style={{ marginBottom: 24 }}>
        <div className="adm-card">
          <div className="adm-stat-value">{healthMerchants.length}</div>
          <div className="adm-stat-label">إجمالي الصحة والجمال</div>
        </div>
        {HEALTH_BEAUTY_CATEGORIES.map((cat) => (
          <div key={cat.id} className="adm-card">
            <div className="adm-stat-value">{counts[cat.id] ?? 0}</div>
            <div className="adm-stat-label">{cat.label}</div>
          </div>
        ))}
      </div>

      <div className="adm-grid adm-grid-2">
        {HEALTH_BEAUTY_CATEGORIES.map((cat) => (
          <div key={cat.id} className="adm-card">
            <h3 style={{ marginTop: 0 }}>{cat.label}</h3>
            <p style={{ color: 'var(--adm-muted)', fontSize: '0.9rem' }}>
              {counts[cat.id] ?? 0} مسجّل
            </p>
            <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
              <Link
                to={cat.listPath}
                className="adm-btn adm-btn-secondary"
              >
                عرض القائمة
              </Link>
              <Link to={cat.registerPath} className="adm-btn adm-btn-primary">
                {cat.registerLabel}
              </Link>
            </div>
          </div>
        ))}
      </div>

      {isLoading && <p style={{ color: 'var(--adm-muted)', marginTop: 16 }}>جاري التحميل...</p>}
    </div>
  );
}
