import React, { useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { loadPendingProducts, toggleProductApproval, deleteAdminMerchantProduct } from '../../../admin-api';
import type { PendingProductSummary } from '../../../admin-types';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import { resolveProductPlacement } from '../../utils/productPlacement';
import { ClickableImageThumb } from '../../components/ImageLightbox';
import { formatAdminMoney } from '../../utils/formatNumbers';

type Props = {
  title: string;
  categoryFilter?: string;
  excludeCategory?: string;
  excludeCategories?: string[];
  emptyHint: string;
};

export function PendingProductsPage({
  title,
  categoryFilter,
  excludeCategory,
  excludeCategories,
  emptyHint,
}: Props) {
  const token = useAdminToken();
  const { hasPermission } = useAuth();
  const qc = useQueryClient();
  const [q, setQ] = useState('');
  const [rejectReason, setRejectReason] = useState<Record<string, string>>({});

  const { data = [], isLoading } = useQuery({
    queryKey: ['pending-products', categoryFilter ?? 'all'],
    queryFn: () => loadPendingProducts(token, categoryFilter),
    refetchOnMount: 'always',
  });

  const [actionError, setActionError] = useState<string | null>(null);

  const approveMut = useMutation({
    mutationFn: ({
      merchantPhone,
      productId,
      isApproved,
      rejectionMessageAr,
    }: {
      merchantPhone: string;
      productId: string;
      isApproved: boolean;
      rejectionMessageAr?: string;
    }) => toggleProductApproval(token, merchantPhone, productId, isApproved, rejectionMessageAr),
    onSuccess: (_data, variables) => {
      setActionError(null);
      if (!variables.isApproved) {
        setRejectReason((prev) => {
          const next = { ...prev };
          delete next[variables.productId];
          return next;
        });
      }
      qc.invalidateQueries({ queryKey: ['pending-products'] });
      qc.invalidateQueries({ queryKey: ['moderation-pending-summary'] });
    },
    onError: (error) => {
      setActionError(error instanceof Error ? error.message : 'تعذّر تحديث حالة المنتج.');
    },
  });

  const deleteMut = useMutation({
    mutationFn: ({
      merchantPhone,
      productId,
    }: {
      merchantPhone: string;
      productId: string;
    }) => deleteAdminMerchantProduct(token, merchantPhone, productId),
    onSuccess: () => {
      setActionError(null);
      qc.invalidateQueries({ queryKey: ['pending-products'] });
      qc.invalidateQueries({ queryKey: ['moderation-pending-summary'] });
    },
    onError: (error) => {
      setActionError(error instanceof Error ? error.message : 'تعذّر حذف المحتوى.');
    },
  });

  const actionBusy = approveMut.isPending || deleteMut.isPending;

  const filtered = useMemo(() => {
    let base = data;
    const excluded = new Set([
      ...(excludeCategories ?? []),
      ...(excludeCategory ? [excludeCategory] : []),
    ]);
    if (excluded.size > 0) {
      base = base.filter((item) => !excluded.has(item.category));
    }
    const hay = q.trim().toLowerCase();
    if (!hay) return base;
    return base.filter((item) => {
      const name = String(item.name_ar ?? item.nameAr ?? '').toLowerCase();
      const store = String(item.merchantStoreName ?? '').toLowerCase();
      const phone = String(item.merchantPhone ?? '').toLowerCase();
      return `${name} ${store} ${phone}`.includes(hay);
    });
  }, [data, q, excludeCategory, excludeCategories]);

  return (
    <div>
      <div className="adm-page-header">
        <h2 style={{ margin: 0 }}>{title}</h2>
        <span className="adm-badge adm-badge-warning">{filtered.length} معلق</span>
      </div>

      {actionError ? (
        <div className="adm-alert adm-alert-error" style={{ marginBottom: 16 }}>
          {actionError}
        </div>
      ) : null}

      <div className="adm-card" style={{ marginBottom: 16 }}>
        <input
          className="adm-input"
          placeholder="بحث بالاسم أو المتجر أو الهاتف..."
          value={q}
          onChange={(e) => setQ(e.target.value)}
        />
      </div>

      {isLoading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : filtered.length === 0 ? (
        <div className="adm-card">
          <p style={{ margin: 0, color: 'var(--adm-muted)' }}>{emptyHint}</p>
        </div>
      ) : (
        <div className="adm-table-wrap">
          <table className="adm-table">
            <thead>
              <tr>
                <th>المحتوى</th>
                <th>التاجر</th>
                <th>القسم</th>
                <th>السعر</th>
                <th>إجراء</th>
              </tr>
            </thead>
            <tbody>
              {filtered.map((item) => (
                <PendingProductRow
                  key={item.id}
                  item={item}
                  canApprove={hasPermission('canApprove')}
                  canDelete={hasPermission('canApprove') || hasPermission('canDelete')}
                  rejectReason={rejectReason[item.id] ?? ''}
                  onRejectReasonChange={(value) =>
                    setRejectReason((prev) => ({ ...prev, [item.id]: value }))
                  }
                  onApprove={() =>
                    approveMut.mutate({
                      merchantPhone: item.merchantPhone,
                      productId: item.id,
                      isApproved: true,
                    })
                  }
                  onReject={() =>
                    approveMut.mutate({
                      merchantPhone: item.merchantPhone,
                      productId: item.id,
                      isApproved: false,
                      rejectionMessageAr:
                        rejectReason[item.id]?.trim() || 'تم رفض المحتوى من الإدارة.',
                    })
                  }
                  onDelete={() => {
                    const name = item.name_ar ?? item.nameAr ?? 'هذا المحتوى';
                    if (
                      !window.confirm(
                        `حذف «${name}» نهائياً من قاعدة البيانات؟\nالرفض يبقي السجل عند التاجر؛ الحذف لا يمكن التراجع عنه.`,
                      )
                    ) {
                      return;
                    }
                    deleteMut.mutate({
                      merchantPhone: item.merchantPhone,
                      productId: item.id,
                    });
                  }}
                  busy={actionBusy}
                />
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
}

function PendingProductRow({
  item,
  canApprove,
  canDelete,
  rejectReason,
  onRejectReasonChange,
  onApprove,
  onReject,
  onDelete,
  busy,
}: {
  item: PendingProductSummary;
  canApprove: boolean;
  canDelete: boolean;
  rejectReason: string;
  onRejectReasonChange: (value: string) => void;
  onApprove: () => void;
  onReject: () => void;
  onDelete: () => void;
  busy: boolean;
}) {
  const name = item.name_ar ?? item.nameAr ?? '—';
  const image = item.image_url ?? item.image;
  const placement = resolveProductPlacement(item);

  return (
    <tr>
      <td>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
          {image ? (
            <ClickableImageThumb src={image} alt={name} />
          ) : (
            <div className="adm-product-thumb adm-product-thumb-empty">—</div>
          )}
          <div>
            <div>{name}</div>
            {(item.description_ar ?? item.descriptionAr) && (
              <div style={{ fontSize: '0.8rem', color: 'var(--adm-muted)' }}>
                {String(item.description_ar ?? item.descriptionAr).slice(0, 80)}
              </div>
            )}
            <div className="adm-placement-inline">
              طلب النشر في: {placement.fullLabel}
            </div>
          </div>
        </div>
      </td>
      <td>
        <div>{item.merchantStoreName || '—'}</div>
        <div dir="ltr" style={{ fontSize: '0.8rem', color: 'var(--adm-muted)' }}>
          {item.merchantPhone}
        </div>
        <Link
          to={`/admin/merchants/${encodeURIComponent(item.merchantPhone)}`}
          style={{ fontSize: '0.8rem' }}
        >
          عرض التاجر
        </Link>
      </td>
      <td>
        <div className="adm-placement-card">
          <span className="adm-placement-label">القسم الرئيسي</span>
          <strong>{placement.categoryLabel}</strong>
          {placement.subCategoryLabel && (
            <>
              <span className="adm-placement-label">القسم الفرعي</span>
              <strong>{placement.subCategoryLabel}</strong>
            </>
          )}
          {placement.modeLabel && (
            <>
              <span className="adm-placement-label">نوع النشر</span>
              <strong>{placement.modeLabel}</strong>
            </>
          )}
        </div>
      </td>
      <td>{item.price > 0 ? formatAdminMoney(item.price) : '—'}</td>
      <td>
        {canApprove || canDelete ? (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8, minWidth: 180 }}>
            {canApprove ? (
              <>
                <button type="button" className="adm-btn adm-btn-primary" onClick={onApprove} disabled={busy}>
                  موافقة
                </button>
                <input
                  className="adm-input"
                  placeholder="سبب الرفض (اختياري)"
                  value={rejectReason}
                  onChange={(e) => onRejectReasonChange(e.target.value)}
                />
                <button type="button" className="adm-btn adm-btn-danger" onClick={onReject} disabled={busy}>
                  رفض
                </button>
              </>
            ) : null}
            {canDelete ? (
              <button type="button" className="adm-btn adm-btn-secondary" onClick={onDelete} disabled={busy}>
                حذف نهائي
              </button>
            ) : null}
          </div>
        ) : (
          <span className="adm-badge adm-badge-muted">لا صلاحية</span>
        )}
      </td>
    </tr>
  );
}

