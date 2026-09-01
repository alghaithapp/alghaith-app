import React, { useEffect, useMemo, useState } from 'react';
import { CUSTOMER_ONLY_PRODUCT_CATEGORIES } from '../../../admin-types';
import { ImageUploadField } from '../../components/ImageUploadField';
import {
  PRODUCT_CATEGORY_LABELS,
  PRODUCT_LISTING_MODE_LABELS,
} from '../moderation/constants';
import { productSubCategoryOptions } from '../../utils/productPlacement';

export type AdminProductSection = {
  id: string;
  nameAr: string;
  sortOrder?: number;
};

export type AdminMerchantProductRow = {
  id: string;
  name?: string;
  nameAr?: string;
  title?: string;
  category?: string;
  subCategory?: string;
  sub_category?: string;
  sectionId?: string;
  section_id?: string;
  listingMode?: string;
  listing_mode?: string;
  price?: number;
  descriptionAr?: string;
  description_ar?: string;
  image?: string;
  imageUrl?: string;
  isAvailable?: boolean;
  available?: boolean;
  isApproved?: boolean;
};

type Draft = {
  nameAr: string;
  descriptionAr: string;
  price: string;
  imageUrl: string;
  category: string;
  subCategory: string;
  sectionId: string;
  listingMode: string;
  isAvailable: boolean;
};

type Props = {
  product: AdminMerchantProductRow;
  sections?: AdminProductSection[];
  disabled?: boolean;
  saving?: boolean;
  error?: string | null;
  onClose: () => void;
  onSave: (draft: Draft) => void;
};

const CATEGORY_OPTIONS = Object.entries(PRODUCT_CATEGORY_LABELS)
  .filter(([id]) => !CUSTOMER_ONLY_PRODUCT_CATEGORIES.has(id))
  .map(([id, labelAr]) => ({
    id,
    labelAr,
  }));

const LISTING_MODE_OPTIONS = Object.entries(PRODUCT_LISTING_MODE_LABELS).map(([id, labelAr]) => ({
  id,
  labelAr,
}));

export function AdminMerchantProductEditModal({
  product,
  sections = [],
  disabled,
  saving,
  error,
  onClose,
  onSave,
}: Props) {
  const [draft, setDraft] = useState<Draft>(() => buildDraft(product, sections));

  useEffect(() => {
    setDraft(buildDraft(product, sections));
  }, [product, sections]);

  const subOptions = useMemo(
    () => productSubCategoryOptions(draft.category),
    [draft.category],
  );

  const isStoreProduct =
    draft.category === 'product' ||
    draft.category === 'restaurant' ||
    draft.category === 'bazar_ghaith';
  const needsSection = isStoreProduct && sections.length > 0;
  const isCustomerOnlyCategory = CUSTOMER_ONLY_PRODUCT_CATEGORIES.has(draft.category);
  const showListingMode =
    draft.category === 'cars' ||
    (isCustomerOnlyCategory &&
      (draft.category === 'real_estate' || draft.category === 'used'));

  return (
    <div
      className="adm-lightbox"
      role="dialog"
      aria-modal="true"
      onClick={(event) => {
        if (event.target === event.currentTarget && !saving) onClose();
      }}
    >
      <div
        className="adm-card"
        style={{ width: 'min(520px, 100%)', maxHeight: '90vh', overflow: 'auto', padding: 20 }}
        onClick={(event) => event.stopPropagation()}
      >
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 16 }}>
          <h3 style={{ margin: 0 }}>تعديل المنتج</h3>
          <button type="button" className="adm-btn adm-btn-secondary" disabled={saving} onClick={onClose}>
            إغلاق
          </button>
        </div>

        <div className="adm-field">
          <label className="adm-label">اسم المنتج</label>
          <input
            className="adm-input"
            value={draft.nameAr}
            disabled={disabled || saving}
            onChange={(event) => setDraft((prev) => ({ ...prev, nameAr: event.target.value }))}
          />
        </div>

        <div className="adm-field">
          <label className="adm-label">الوصف</label>
          <textarea
            className="adm-textarea"
            rows={4}
            value={draft.descriptionAr}
            disabled={disabled || saving}
            onChange={(event) => setDraft((prev) => ({ ...prev, descriptionAr: event.target.value }))}
          />
        </div>

        <div className="adm-field">
          <label className="adm-label">السعر (د.ع)</label>
          <input
            className="adm-input"
            type="number"
            min={0}
            value={draft.price}
            disabled={disabled || saving}
            onChange={(event) => setDraft((prev) => ({ ...prev, price: event.target.value }))}
          />
        </div>

        <div className="adm-field">
          <label className="adm-label">القسم الرئيسي *</label>
          {isCustomerOnlyCategory ? (
            <>
              <input
                className="adm-input"
                value={PRODUCT_CATEGORY_LABELS[draft.category as keyof typeof PRODUCT_CATEGORY_LABELS] ?? draft.category}
                disabled
              />
              <p style={{ margin: '6px 0 0', color: 'var(--adm-muted)', fontSize: '0.85rem' }}>
                هذا القسم يُدار من حساب الزبون — عدّله من تبويب المراجعة المناسب.
              </p>
            </>
          ) : (
            <select
              className="adm-select"
              value={draft.category}
              disabled={disabled || saving}
              onChange={(event) =>
                setDraft((prev) => ({
                  ...prev,
                  category: event.target.value,
                  subCategory: '',
                  listingMode: event.target.value === 'cars' ? prev.listingMode : '',
                }))
              }
            >
              <option value="">— اختر القسم —</option>
              {CATEGORY_OPTIONS.map((option) => (
                <option key={option.id} value={option.id}>
                  {option.labelAr}
                </option>
              ))}
            </select>
          )}
        </div>

        <div className="adm-field">
          <label className="adm-label">الفئة الفرعية</label>
          <select
            className="adm-select"
            value={draft.subCategory}
            disabled={disabled || saving || !draft.category}
            onChange={(event) => setDraft((prev) => ({ ...prev, subCategory: event.target.value }))}
          >
            <option value="">— بدون فئة —</option>
            {subOptions.map((option) => (
              <option key={option.id} value={option.id}>
                {option.labelAr}
              </option>
            ))}
          </select>
        </div>

        {showListingMode ? (
          <div className="adm-field">
            <label className="adm-label">نوع النشر</label>
            <select
              className="adm-select"
              value={draft.listingMode}
              disabled={disabled || saving}
              onChange={(event) => setDraft((prev) => ({ ...prev, listingMode: event.target.value }))}
            >
              <option value="">— بدون —</option>
              {LISTING_MODE_OPTIONS.map((option) => (
                <option key={option.id} value={option.id}>
                  {option.labelAr}
                </option>
              ))}
            </select>
          </div>
        ) : null}

        {needsSection ? (
          <div className="adm-field">
            <label className="adm-label">قسم المتجر *</label>
            <select
              className="adm-select"
              value={draft.sectionId}
              disabled={disabled || saving}
              onChange={(event) => setDraft((prev) => ({ ...prev, sectionId: event.target.value }))}
            >
              <option value="">اختر القسم</option>
              {sections.map((section) => (
                <option key={section.id} value={section.id}>
                  {section.nameAr}
                </option>
              ))}
            </select>
            <p style={{ margin: '6px 0 0', color: 'var(--adm-muted)', fontSize: '0.85rem' }}>
              القسم الذي يظهر فيه المنتج داخل صفحة متجر التاجر.
            </p>
          </div>
        ) : isStoreProduct ? (
          <div className="adm-field">
            <span className="adm-label">قسم المتجر</span>
            <p style={{ margin: 0, color: 'var(--adm-muted)' }}>لم يُنشئ التاجر أقساماً بعد.</p>
          </div>
        ) : null}

        <ImageUploadField
          label="صورة المنتج"
          value={draft.imageUrl}
          onChange={(url) => setDraft((prev) => ({ ...prev, imageUrl: url }))}
        />

        <label className="adm-field" style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          <input
            type="checkbox"
            checked={draft.isAvailable}
            disabled={disabled || saving}
            onChange={(event) => setDraft((prev) => ({ ...prev, isAvailable: event.target.checked }))}
          />
          <span>متوفر للزبائن</span>
        </label>

        {error && <p className="adm-error">{formatSaveError(error)}</p>}

        <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end', marginTop: 8 }}>
          <button type="button" className="adm-btn adm-btn-secondary" disabled={saving} onClick={onClose}>
            إلغاء
          </button>
          <button
            type="button"
            className="adm-btn adm-btn-primary"
            disabled={
              disabled ||
              saving ||
              !draft.nameAr.trim() ||
              !draft.category.trim() ||
              (needsSection && !draft.sectionId.trim())
            }
            onClick={() => onSave(draft)}
          >
            {saving ? 'جاري الحفظ...' : 'حفظ التعديلات'}
          </button>
        </div>
      </div>
    </div>
  );
}

function buildDraft(product: AdminMerchantProductRow, sections: AdminProductSection[]): Draft {
  let sectionId = product.sectionId || product.section_id || '';
  if (!sectionId && sections.length === 1) {
    sectionId = sections[0].id;
  }
  return {
    nameAr: product.nameAr || product.name || product.title || '',
    descriptionAr: product.descriptionAr || product.description_ar || '',
    price: String(product.price ?? 0),
    imageUrl: product.imageUrl || product.image || '',
    category: String(product.category || 'product').trim() || 'product',
    subCategory: String(product.subCategory || product.sub_category || '').trim(),
    sectionId,
    listingMode: String(product.listingMode || product.listing_mode || '').trim(),
    isAvailable: (product.isAvailable ?? product.available) !== false,
  };
}

function formatSaveError(error: string) {
  if (error.includes('SECTION_REQUIRED')) {
    return 'يجب اختيار قسم المنشور فيه لهذا المنتج.';
  }
  if (error.includes('SECTION_NOT_FOUND')) {
    return 'القسم المختار غير موجود في متجر التاجر.';
  }
  return error;
}

export function buildAdminMerchantProductPayload(
  product: AdminMerchantProductRow,
  draft: Draft,
) {
  const category = draft.category.trim() || product.category || 'product';
  const sectionId = draft.sectionId.trim() || product.sectionId || product.section_id || '';
  const subCategory = draft.subCategory.trim();
  const listingMode = draft.listingMode.trim();
  return {
    id: product.id,
    nameAr: draft.nameAr.trim(),
    name_ar: draft.nameAr.trim(),
    // عمود name_en إلزامي في قاعدة البيانات — انسخ الاسم العربي إن لم يوجد إنجليزي.
    nameEn: draft.nameAr.trim(),
    name_en: draft.nameAr.trim(),
    descriptionAr: draft.descriptionAr.trim(),
    description_ar: draft.descriptionAr.trim(),
    price: Number.parseInt(draft.price, 10) || 0,
    category,
    service_id: category,
    subCategory,
    sub_category: subCategory,
    sectionId,
    listingMode,
    listing_mode: listingMode,
    image: draft.imageUrl.trim(),
    is_available: draft.isAvailable,
    // Preserve rejection; keep approved products live after reclassification.
    ...(product.isApproved === false
      ? {
          isApproved: false,
          is_approved: false,
          approval_status: 'rejected',
        }
      : {
          isApproved: true,
          is_approved: true,
          approval_status: 'approved',
        }),
  };
}
