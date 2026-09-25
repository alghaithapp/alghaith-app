import React, { useMemo, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  loadPendingGlobalStoreProducts,
  reviewGlobalStoreProduct,
} from '../../../admin-api';
import type { PendingProductSummary } from '../../../admin-types';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import { ClickableImageThumb } from '../../components/ImageLightbox';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { formatAdminMoney } from '../../utils/formatNumbers';

/**
 * مراجعة منتجات «التسوق من الخارج».
 * المتجر لا يدخل هنا؛ هذه الصفحة للمنتجات الجديدة أو المعدّلة فقط.
 */
export function PendingGlobalStoreProductsPage() {
  const token = useAdminToken();
  const { hasPermission } = useAuth();
  const queryClient = useQueryClient();
  const [query, setQuery] = useState('');
  const [rejectReasons, setRejectReasons] = useState<Record<string, string>>({});
  const [error, setError] = useState<string | null>(null);

  const { data = [], isLoading } = useQuery({
    queryKey: ['pending-global-store-products'],
    queryFn: () => loadPendingGlobalStoreProducts(token),
    refetchOnMount: 'always',
  });

  const reviewMutation = useMutation({
    mutationFn: ({ productId, isApproved }: { productId: string; isApproved: boolean }) =>
      reviewGlobalStoreProduct(
        token,
        productId,
        isApproved,
        isApproved ? undefined : rejectReasons[productId]?.trim() || 'تم الرفض من الإدارة.',
      ),
    onSuccess: () => {
      setError(null);
      queryClient.invalidateQueries({ queryKey: ['pending-global-store-products'] });
    },
    onError: (mutationError) => {
      setError(mutationError instanceof Error ? mutationError.message : 'تعذّر تحديث المنتج.');
    },
  });

  const filtered = useMemo(() => {
    const needle = query.trim().toLowerCase();
    if (!needle) return data;
    return data.filter((item) => {
      const name = String(item.name_ar ?? item.nameAr ?? '').toLowerCase();
      const store = String(item.merchantStoreName ?? '').toLowerCase();
      const phone = String(item.merchantPhone ?? '').toLowerCase();
      return name.includes(needle) || store.includes(needle) || phone.includes(needle);
    });
  }, [data, query]);

  const canApprove = hasPermission('canApprove');

  return (
    <div>
      <div className="adm-page-header">
        <h2 style={{ margin: 0 }}>منتجات التسوق من الخارج بانتظار الموافقة</h2>
        <span className="adm-badge adm-badge-warning">{filtered.length} معلق</span>
      </div>

      <div className="adm-card" style={{ marginBottom: 16 }}>
        <input
          className="adm-input"
          value={query}
          onChange={(event) => setQuery(event.target.value)}
          placeholder="بحث باسم المنتج أو المتجر أو الهاتف..."
        />
        <p className="adm-item-card-desc" style={{ marginTop: 10 }}>
          المتجر نفسه لا يحتاج موافقة. تتم مراجعة كل منتج قبل عرضه على الزبائن.
        </p>
      </div>

      {error ? <div className="adm-alert adm-alert-error" style={{ marginBottom: 16 }}>{error}</div> : null}

      {isLoading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : filtered.length === 0 ? (
        <div className="adm-card">
          <p style={{ margin: 0, color: 'var(--adm-muted)' }}>لا توجد منتجات متجر خارجي معلقة حالياً.</p>
        </div>
      ) : (
        <div className="adm-stack-list">
          {filtered.map((item) => (
            <GlobalStoreProductCard
              key={item.id}
              item={item}
              canApprove={canApprove}
              busy={reviewMutation.isPending}
              rejectReason={rejectReasons[item.id] ?? ''}
              onRejectReasonChange={(value) =>
                setRejectReasons((current) => ({ ...current, [item.id]: value }))
              }
              onApprove={() => reviewMutation.mutate({ productId: item.id, isApproved: true })}
              onReject={() => reviewMutation.mutate({ productId: item.id, isApproved: false })}
            />
          ))}
        </div>
      )}
    </div>
  );
}

function GlobalStoreProductCard({
  item,
  canApprove,
  busy,
  rejectReason,
  onRejectReasonChange,
  onApprove,
  onReject,
}: {
  key?: string;
  item: PendingProductSummary;
  canApprove: boolean;
  busy: boolean;
  rejectReason: string;
  onRejectReasonChange: (value: string) => void;
  onApprove: () => void;
  onReject: () => void;
}) {
  const name = item.name_ar ?? item.nameAr ?? '—';
  const image = item.image_url ?? item.image;
  const description = item.description_ar ?? item.descriptionAr;

  return (
    <article className="adm-item-card">
      <div className="adm-item-card-head">
        {image ? (
          <ClickableImageThumb src={image} alt={name} />
        ) : (
          <div className="adm-product-thumb adm-product-thumb-empty">—</div>
        )}
        <div className="adm-item-card-body">
          <h3 className="adm-item-card-title">{name}</h3>
          {description ? <p className="adm-item-card-desc">{String(description).slice(0, 180)}</p> : null}
          <div className="adm-placement-inline">المتجر: {item.merchantStoreName || '—'}</div>
        </div>
      </div>

      <div className="adm-item-card-meta">
        <span dir="ltr">{item.merchantPhone || '—'}</span>
        <span>السعر: <strong>{item.price > 0 ? formatAdminMoney(item.price) : '—'}</strong></span>
        <WhatsAppButton
          phone={item.merchantPhone}
          displayName={item.merchantStoreName}
          message={`السلام عليكم، بخصوص منتج «${name}» في قسم التسوق من الخارج.`}
        />
      </div>

      {canApprove ? (
        <div className="adm-contact-actions" style={{ marginTop: 12 }}>
          <button className="adm-btn adm-btn-primary" type="button" disabled={busy} onClick={onApprove}>
            اعتماد المنتج
          </button>
          <input
            className="adm-input"
            value={rejectReason}
            onChange={(event) => onRejectReasonChange(event.target.value)}
            placeholder="سبب الرفض (اختياري)"
          />
          <button className="adm-btn" type="button" disabled={busy} onClick={onReject}>
            رفض المنتج
          </button>
        </div>
      ) : (
        <p className="adm-item-card-desc" style={{ marginTop: 12 }}>لا تملك صلاحية المراجعة.</p>
      )}
    </article>
  );
}
