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
import { SupportChatButton } from '../../components/SupportChatButton';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { formatAdminMoney } from '../../utils/formatNumbers';
import { merchantWhatsAppRole } from '../../utils/whatsapp';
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

function pendingProductWhatsAppMessage(item: PendingProductSummary): string {
  const name = String(item.name_ar ?? item.nameAr ?? 'منتجكم').trim() || 'منتجكم';
  return `السلام عليكم، تواصل من إدارة تطبيق الغيث بخصوص إعلانكم المعلق للمراجعة: ${name}.`;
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
        <p className="adm-item-card-desc" style={{ marginTop: 10 }}>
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
        <>
          <div className="adm-stack-list">
            {pageRows.map((item) => (
              <PendingProductCard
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
          </div>
          <AdminPagination page={page} pageSize={PAGE_SIZE} total={filtered.length} onPageChange={setPage} />
        </>
      )}
    </div>
  );
}

type PendingProductCardProps = {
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

const PendingProductCard: React.FC<PendingProductCardProps> = ({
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
          {description ? (
            <p className="adm-item-card-desc">{String(description).slice(0, 120)}</p>
          ) : null}
          <div className="adm-placement-inline">طلب النشر في: {placement.fullLabel}</div>
        </div>
      </div>

      <div className="adm-item-card-meta">
        <span>
          المتجر: <strong>{item.merchantStoreName || '—'}</strong>
        </span>
        <span dir="ltr">{item.merchantPhone}</span>
        <span>
          السعر: <strong>{item.price > 0 ? formatAdminMoney(item.price) : '—'}</strong>
        </span>
        <Link to={`/admin/merchants/${encodeURIComponent(item.merchantPhone)}`}>عرض التاجر</Link>
      </div>

      <div className="adm-contact-actions" style={{ marginTop: 10 }}>
        <SupportChatButton
          phone={item.merchantPhone}
          displayName={item.merchantStoreName}
          orderRef={item.id}
          label="محادثة"
          title="محادثة في التطبيق مع التاجر"
        />
        <WhatsAppButton
          phone={item.merchantPhone}
          role={merchantWhatsAppRole(item.merchantCategory)}
          displayName={item.merchantStoreName}
          label="واتساب"
          message={pendingProductWhatsAppMessage(item)}
        />
      </div>

      {canApprove ? (
        <div className="adm-item-card-section">
          <p className="adm-item-card-section-title">التصنيف قبل الموافقة</p>
          <div className="adm-field-tight">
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
          </div>

          <div className="adm-field-tight">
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
          </div>

          {(draft.category === 'cars' ||
            draft.category === 'real_estate' ||
            draft.category === 'used') && (
            <div className="adm-field-tight">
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
            </div>
          )}

          {sections.length > 0 ? (
            <div className="adm-field-tight">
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
            </div>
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
        <div className="adm-item-card-meta">
          <span>
            القسم: <strong>{placement.categoryLabel}</strong>
          </span>
          {placement.subCategoryLabel ? (
            <span>
              الفرعي: <strong>{placement.subCategoryLabel}</strong>
            </span>
          ) : null}
        </div>
      )}

      {canApprove || canDelete ? (
        <div className="adm-action-stack">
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
              <div className="adm-action-row">
                <button type="button" className="adm-btn adm-btn-danger" onClick={onReject} disabled={busy}>
                  رفض
                </button>
                {canDelete ? (
                  <button type="button" className="adm-btn adm-btn-secondary" onClick={onDelete} disabled={busy}>
                    حذف نهائي
                  </button>
                ) : null}
              </div>
            </>
          ) : canDelete ? (
            <button type="button" className="adm-btn adm-btn-secondary" onClick={onDelete} disabled={busy}>
              حذف نهائي
            </button>
          ) : null}
        </div>
      ) : (
        <span className="adm-badge adm-badge-muted">لا صلاحية</span>
      )}
    </article>
  );
};
