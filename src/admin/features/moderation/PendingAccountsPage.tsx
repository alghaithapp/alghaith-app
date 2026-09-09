import React, { useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { loadMerchants } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import {
  isMerchantAccountPending,
  merchantModerationReviewPath,
} from '../../utils/moderation';
import { AdminAvatar, pickMerchantAvatarUrl } from '../../components/AdminAvatar';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { formatPrimaryServiceLabel } from '../../utils/serviceLabels';
import { merchantWhatsAppRole } from '../../utils/whatsapp';
import { isHealthBeautyMerchant } from '../health-beauty/constants';

type Props = {
  title?: string;
  serviceFilter?: string;
  healthBeautyOnly?: boolean;
  emptyHint?: string;
};

export function PendingAccountsPage({
  title = 'حسابات بانتظار الموافقة',
  serviceFilter,
  healthBeautyOnly = false,
  emptyHint = 'لا توجد حسابات معلقة حالياً.',
}: Props) {
  const token = useAdminToken();
  const [q, setQ] = useState('');
  const { data = [], isLoading } = useQuery({
    queryKey: ['merchants'],
    queryFn: () => loadMerchants(token),
    refetchOnMount: 'always',
  });

  const pending = useMemo(() => {
    let base = data.filter(isMerchantAccountPending);
    if (healthBeautyOnly) {
      base = base.filter(isHealthBeautyMerchant);
    } else if (serviceFilter) {
      base = base.filter((m) => m.primaryServiceId === serviceFilter);
    } else {
      base = base.filter((m) =>
        ['product', 'restaurant', 'real_estate', 'cars', 'used', 'offers', 'bazar_ghaith'].includes(
          m.primaryServiceId || '',
        ),
      );
    }
    const hay = q.trim().toLowerCase();
    if (!hay) return base;
    return base.filter((m) =>
      `${m.phone} ${m.storeName} ${m.fullName} ${m.serviceSubCategory ?? ''}`
        .toLowerCase()
        .includes(hay),
    );
  }, [data, q, serviceFilter, healthBeautyOnly]);

  return (
    <div>
      <div className="adm-page-header">
        <h2 style={{ margin: 0 }}>{title}</h2>
        <span className="adm-badge adm-badge-warning">{pending.length}</span>
      </div>

      <div className="adm-card" style={{ marginBottom: 16 }}>
        <input
          className="adm-input"
          placeholder="بحث بالاسم أو الهاتف..."
          value={q}
          onChange={(e) => setQ(e.target.value)}
        />
      </div>

      {isLoading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : pending.length === 0 ? (
        <div className="adm-card">
          <p style={{ margin: 0, color: 'var(--adm-muted)' }}>{emptyHint}</p>
        </div>
      ) : (
        <div className="adm-stack-list">
          {pending.map((m) => (
            <article key={m.phone} className="adm-item-card">
              <div className="adm-item-card-head">
                <AdminAvatar src={pickMerchantAvatarUrl(m)} alt={m.storeName || m.fullName || ''} />
                <div className="adm-item-card-body">
                  <h3 className="adm-item-card-title">{m.storeName || m.fullName || '—'}</h3>
                  <div className="adm-item-card-meta">
                    <span dir="ltr">{m.phone}</span>
                    <span>
                      القسم: <strong>{formatPrimaryServiceLabel(m.primaryServiceId)}</strong>
                    </span>
                    {m.serviceSubCategory ? (
                      <span>
                        التصنيف: <strong>{m.serviceSubCategory}</strong>
                      </span>
                    ) : null}
                  </div>
                </div>
              </div>
              <div className="adm-action-row">
                <WhatsAppButton
                  phone={m.phone}
                  role={merchantWhatsAppRole(m.primaryServiceId)}
                  displayName={m.storeName || m.fullName}
                />
                <Link
                  to={merchantModerationReviewPath(m)}
                  className="adm-btn adm-btn-primary"
                >
                  مراجعة والموافقة
                </Link>
              </div>
            </article>
          ))}
        </div>
      )}

      {!serviceFilter && !healthBeautyOnly && (
        <div className="adm-card" style={{ marginTop: 16 }}>
          <p style={{ margin: 0, color: 'var(--adm-muted)', fontSize: '0.9rem', lineHeight: 1.7 }}>
            متاجر التسوق والمطاعم لا تحتاج موافقة على الحساب — راجع{' '}
            <Link to="/admin/moderation/products">المنتجات المعلقة</Link> بدلاً من ذلك.
            المهنيين والسياحة والصحة والجمال لها أقسام منفصلة في الموافقات.
          </p>
        </div>
      )}
    </div>
  );
}
