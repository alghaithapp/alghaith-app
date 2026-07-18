import React, { useEffect, useState } from 'react';
import { ImageUploadField } from '../../components/ImageUploadField';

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
  sectionId: string;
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

export function AdminMerchantProductEditModal({
  product,
  sections = [],
  disabled,
  saving,
  error,
  onClose,
  onSave,
}: Props) {
  const category = product.category || 'product';
  const isStoreProduct =
    category === 'product' || category === 'restaurant' || category === 'bazar_ghaith';
  const needsSection = isStoreProduct && sections.length > 0;
  const [draft, setDraft] = useState<Draft>(() => buildDraft(product, sections));

  useEffect(() => {
    setDraft(buildDraft(product, sections));
  }, [product, sections]);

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

        {needsSection ? (
          <div className="adm-field">
            <label className="adm-label">قسم المنشور فيه *</label>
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
            <span className="adm-label">قسم المنشور فيه</span>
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

        {error && (
          <p className="adm-error">
            {formatSaveError(error)}
          </p>
        )}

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
    sectionId,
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
  const category = product.category || 'product';
  const sectionId = draft.sectionId.trim() || product.sectionId || product.section_id || '';
  const subCategory = product.subCategory || product.sub_category || '';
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
    subCategory,
    sectionId,
    image: draft.imageUrl.trim(),
    is_available: draft.isAvailable,
    isApproved: product.isApproved !== false,
  };
}
