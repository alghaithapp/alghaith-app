import React, { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  loadPendingProducts,
  toggleProductApproval,
  updatePendingProductPlacement,
  deleteAdminMerchantProduct,
} from '../../../admin-api';
import type { PendingProductSummary, ProductPlacementPayload } from '../../../admin-types';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import {
  productSubCategoryOptions,
  resolveProductPlacement,
} from '../../utils/productPlacement';
import { ClickableImageThumb } from '../../components/ImageLightbox';
import { AdminPagination } from '../../components/AdminPagination';
import { formatAdminMoney } from '../../utils/formatNumbers';
import { PRODUCT_CATEGORY_LABELS, PRODUCT_LISTING_MODE_LABELS } from './constants';

type Props = {
  title: string;
  categoryFilter?: string;
  excludeCategory?: string;
  excludeCategories?: string[];
  emptyHint: string;
};

type PlacementDraft = {
  category: string;
  subCategory: string;
  sectionId: string;
  listingMode: string;
};

const CATEGORY_OPTIONS = Object.entries(PRODUCT_CATEGORY_LABELS).map(([id, labelAr]) => ({
  id,
  labelAr,
}));

const LISTING_MODE_OPTIONS = Object.entries(PRODUCT_LISTING_MODE_LABELS).map(([id, labelAr]) => ({
  id,
  labelAr,
}));

function draftFromItem(item: PendingProductSummary): PlacementDraft {
  return {
    category: String(item.category || '').trim(),
    subCategory: String(item.sub_category ?? item.subCategory ?? '').trim(),
    sectionId: String(item.sectionId ?? item.section_id ?? '').trim(),
    listingMode: String(item.listing_mode ?? item.listingMode ?? '').trim(),
  };
}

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
  const [page, setPage] = useState(1);
  const PAGE_SIZE = 15;
  const [rejectReason, setRejectReason] = useState<Record<string, string>>({});
  const [placementDrafts, setPlacementDrafts] = useState<Record<string, PlacementDraft>>({});

  const { data = [], isLoading } = useQuery({
    queryKey: ['pending-products', categoryFilter ?? 'all'],
    queryFn: () => loadPendingProducts(token, categoryFilter),
    refetchOnMount: 'always',
  });

  useEffect(() => {
    setPlacementDrafts((prev) => {
      const next: Record<string, PlacementDraft> = {};
      for (const item of data) {
        next[item.id] = prev[item.id] ?? draftFromItem(item);
      }
      return next;
    });
  }, [data]);

  const [actionError, setActionError] = useState<string | null>(null);

  const approveMut = useMutation({
    mutationFn: ({
      merchantPhone,
      productId,
      isApproved,
      rejectionMessageAr,
      placement,
    }: {
      merchantPhone: string;
      productId: string;
      isApproved: boolean;
      rejectionMessageAr?: string;
      placement?: ProductPlacementPayload;
    }) =>
      toggleProductApproval(
        token,
        merchantPhone,
        productId,
        isApproved,
        rejectionMessageAr,
        placement,
      ),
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

  const placementMut = useMutation({
    mutationFn: ({
      merchantPhone,
      productId,
      placement,
    }: {
      merchantPhone: string;
      productId: string;
      placement: ProductPlacementPayload;
    }) => updatePendingProductPlacement(token, merchantPhone, productId, placement),
    onSuccess: () => {
      setActionError(null);
      qc.invalidateQueries({ queryKey: ['pending-products'] });
      qc.invalidateQueries({ queryKey: ['moderation-pending-summary'] });
    },
    onError: (error) => {
      setActionError(error instanceof Error ? error.message : 'تعذّر حفظ التصنيف.');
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

  const actionBusy = approveMut.isPending || deleteMut.isPending || placementMut.isPending;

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
      return name.includes(hay) || store.includes(hay) || phone.includes(hay);
    });
  }, [data, q, excludeCategory, excludeCategories]);

  const pageRows = useMemo(() => {
    const offset = (page - 1) * PAGE_SIZE;
    return filtered.slice(offset, offset + PAGE_SIZE);
  }, [filtered, page]);

  function updateDraft(productId: string, patch: Partial<PlacementDraft>) {
    setPlacementDrafts((prev) => {
      const current = prev[productId] ?? draftFromItem(data.find((row) => row.id === productId)!);
      const next = { ...current, ...patch };
      if (patch.category !== undefined && patch.category !== current.category) {
        next.subCategory = '';
      }
      return { ...prev, [productId]: next };
    });
  }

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
          onChange={(e) => {
            setQ(e.target.value);
            setPage(1);
          }}
        />
        <p style={{ margin: '10px 0 0', fontSize: '0.85rem', color: 'var(--adm-muted)' }}>
          يمكنك تصحيح القسم والفئة قبل الموافقة حتى يظهر المنتج للمستخدمين في المكان الصحيح.
        </p>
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
                <th>القسم والفئة</th>
                <th>السعر</th>
                <th>إجراء</th>
              </tr>
            </thead>
            <tbody>
              {pageRows.map((item) => (
                <PendingProductRow
                  key={item.id}
                  item={item}
                  draft={placementDrafts[item.id] ?? draftFromItem(item)}
                  canApprove={hasPermission('canApprove')}
                  canDelete={hasPermission('canApprove') || hasPermission('canDelete')}
                  rejectReason={rejectReason[item.id] ?? ''}
                  onRejectReasonChange={(value) =>
                    setRejectReason((prev) => ({ ...prev, [item.id]: value }))
                  }
                  onDraftChange={(patch) => updateDraft(item.id, patch)}
                  onSavePlacement={() => {
                    const draft = placementDrafts[item.id] ?? draftFromItem(item);
                    if (!draft.category.trim()) {
                      setActionError('اختر القسم الرئيسي قبل الحفظ.');
                      return;
                    }
                    placementMut.mutate({
                      merchantPhone: item.merchantPhone,
                      productId: item.id,
                      placement: {
                        category: draft.category,
                        subCategory: draft.subCategory,
                        sectionId: draft.sectionId,
                        listingMode: draft.listingMode,
                      },
                    });
                  }}
                  onApprove={() => {
                    const draft = placementDrafts[item.id] ?? draftFromItem(item);
                    if (!draft.category.trim()) {
                      setActionError('اختر القسم الرئيسي قبل الموافقة.');
                      return;
                    }
                    approveMut.mutate({
                      merchantPhone: item.merchantPhone,
                      productId: item.id,
                      isApproved: true,
                      placement: {
                        category: draft.category,
                        subCategory: draft.subCategory,
                        sectionId: draft.sectionId,
                        listingMode: draft.listingMode,
                      },
                    });
                  }}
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
          <AdminPagination page={page} pageSize={PAGE_SIZE} total={filtered.length} onPageChange={setPage} />
        </div>
      )}
    </div>
  );
}

type PendingProductRowProps = {
  item: PendingProductSummary;
  draft: PlacementDraft;
  canApprove: boolean;
  canDelete: boolean;
  rejectReason: string;
  onRejectReasonChange: (value: string) => void;
  onDraftChange: (patch: Partial<PlacementDraft>) => void;
  onSavePlacement: () => void;
  onApprove: () => void;
  onReject: () => void;
  onDelete: () => void;
  busy: boolean;
};

const PendingProductRow: React.FC<PendingProductRowProps> = ({
  item,
  draft,
  canApprove,
  canDelete,
  rejectReason,
  onRejectReasonChange,
  onDraftChange,
  onSavePlacement,
  onApprove,
  onReject,
  onDelete,
  busy,
}) => {
  const name = item.name_ar ?? item.nameAr ?? '—';
  const image = item.image_url ?? item.image;
  const placement = resolveProductPlacement(item);
  const subOptions = productSubCategoryOptions(draft.category);
  const sections = item.productSections ?? [];
  const original = draftFromItem(item);
  const dirty =
    draft.category !== original.category ||
    draft.subCategory !== original.subCategory ||
    draft.sectionId !== original.sectionId ||
    draft.listingMode !== original.listingMode;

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
            <div className="adm-placement-inline">طلب النشر في: {placement.fullLabel}</div>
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
        {canApprove ? (
          <div className="adm-placement-card" style={{ minWidth: 220, gap: 8 }}>
            <label className="adm-placement-label" htmlFor={`cat-${item.id}`}>
              القسم الرئيسي
            </label>
            <select
              id={`cat-${item.id}`}
              className="adm-input"
              value={draft.category}
              disabled={busy}
              onChange={(e) => onDraftChange({ category: e.target.value })}
            >
              <option value="">— اختر القسم —</option>
              {CATEGORY_OPTIONS.map((option) => (
                <option key={option.id} value={option.id}>
                  {option.labelAr}
                </option>
              ))}
            </select>

            <label className="adm-placement-label" htmlFor={`sub-${item.id}`}>
              الفئة الفرعية
            </label>
            <select
              id={`sub-${item.id}`}
              className="adm-input"
              value={draft.subCategory}
              disabled={busy || !draft.category}
              onChange={(e) => onDraftChange({ subCategory: e.target.value })}
            >
              <option value="">— بدون فئة —</option>
              {subOptions.map((option) => (
                <option key={option.id} value={option.id}>
                  {option.labelAr}
                </option>
              ))}
            </select>

            {(draft.category === 'cars' ||
              draft.category === 'real_estate' ||
              draft.category === 'used') && (
              <>
                <label className="adm-placement-label" htmlFor={`mode-${item.id}`}>
                  نوع النشر
                </label>
                <select
                  id={`mode-${item.id}`}
                  className="adm-input"
                  value={draft.listingMode}
                  disabled={busy}
                  onChange={(e) => onDraftChange({ listingMode: e.target.value })}
                >
                  <option value="">— بدون —</option>
                  {LISTING_MODE_OPTIONS.map((option) => (
                    <option key={option.id} value={option.id}>
                      {option.labelAr}
                    </option>
                  ))}
                </select>
              </>
            )}

            {sections.length > 0 ? (
              <>
                <label className="adm-placement-label" htmlFor={`sec-${item.id}`}>
                  قسم المتجر
                </label>
                <select
                  id={`sec-${item.id}`}
                  className="adm-input"
                  value={draft.sectionId}
                  disabled={busy}
                  onChange={(e) => onDraftChange({ sectionId: e.target.value })}
                >
                  <option value="">— بدون قسم متجر —</option>
                  {sections.map((section) => (
                    <option key={section.id} value={section.id}>
                      {section.nameAr}
                    </option>
                  ))}
                </select>
              </>
            ) : null}

            <button
              type="button"
              className="adm-btn adm-btn-secondary"
              onClick={onSavePlacement}
              disabled={busy || !dirty || !draft.category}
              title="يحفظ التصنيف فقط دون موافقة"
            >
              حفظ التصنيف
            </button>
          </div>
        ) : (
          <div className="adm-placement-card">
            <span className="adm-placement-label">القسم الرئيسي</span>
            <strong>{placement.categoryLabel}</strong>
            {placement.subCategoryLabel && (
              <>
                <span className="adm-placement-label">القسم الفرعي</span>
                <strong>{placement.subCategoryLabel}</strong>
              </>
            )}
          </div>
        )}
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
