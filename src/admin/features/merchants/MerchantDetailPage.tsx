import React, { useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  deleteAdminMerchantProduct,
  deleteMerchantReview,
  loadAdminMerchantProducts,
  loadMerchantDetails,
  loadMerchantReviews,
  saveAdminMerchantProduct,
  toggleMerchantApproval,
  toggleMerchantBazaar,
  toggleMerchantFreeze,
  updateMerchantCategory,
} from '../../../admin-api';
import type { AdminMerchantReview } from '../../../admin-types';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import { AdminAvatar, AdminMediaGallery, pickMerchantAvatarUrl } from '../../components/AdminAvatar';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { formatPrimaryServiceLabel } from '../../utils/serviceLabels';
import { formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';
import { merchantWhatsAppRole } from '../../utils/whatsapp';
import { ClickableImageThumb } from '../../components/ImageLightbox';
import {
  AdminMerchantProductEditModal,
  buildAdminMerchantProductPayload,
  type AdminMerchantProductRow,
  type AdminProductSection,
} from './AdminMerchantProductEditModal';
import { EditMerchantModal } from './EditMerchantModal';

export function MerchantDetailPage() {
  const { phone = '' } = useParams();
  const merchantPhone = decodeURIComponent(phone);
  const token = useAdminToken();
  const { hasPermission } = useAuth();
  const navigate = useNavigate();
  const qc = useQueryClient();
  const [tab, setTab] = useState<'info' | 'products' | 'reviews'>('info');
  const [editingProduct, setEditingProduct] = useState<AdminMerchantProductRow | null>(null);
  const [editingMerchant, setEditingMerchant] = useState(false);

  const { data, isLoading, error } = useQuery({
    queryKey: ['merchant-details', merchantPhone],
    queryFn: () => loadMerchantDetails(token, merchantPhone),
    enabled: Boolean(merchantPhone),
  });

  const { data: products = [], refetch: refetchProducts, error: productsError, isLoading: productsLoading } = useQuery({
    queryKey: ['merchant-products', merchantPhone],
    queryFn: () => loadAdminMerchantProducts(token, merchantPhone),
    enabled: Boolean(merchantPhone) && tab === 'products',
  });

  const { data: reviewsData, refetch: refetchReviews, error: reviewsError, isLoading: reviewsLoading } = useQuery({
    queryKey: ['merchant-reviews', merchantPhone],
    queryFn: () =>
      loadMerchantReviews(token, { merchantPhone, limit: 100 }),
    enabled: Boolean(merchantPhone) && tab === 'reviews',
  });

  const deleteReviewMut = useMutation({
    mutationFn: (reviewId: string) => deleteMerchantReview(token, reviewId),
    onSuccess: () => refetchReviews(),
  });

  const approveMut = useMutation({
    mutationFn: (approved: boolean) => toggleMerchantApproval(token, merchantPhone, approved),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['merchant-details', merchantPhone] }),
  });

  const freezeMut = useMutation({
    mutationFn: (frozen: boolean) => toggleMerchantFreeze(token, merchantPhone, frozen),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['merchant-details', merchantPhone] }),
  });

  const bazaarMut = useMutation({
    mutationFn: (isBazaarMember: boolean) =>
      toggleMerchantBazaar(token, merchantPhone, isBazaarMember),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['merchant-details', merchantPhone] });
      qc.invalidateQueries({ queryKey: ['merchants'] });
    },
  });

  const deleteProductMut = useMutation({
    mutationFn: (id: string) => deleteAdminMerchantProduct(token, merchantPhone, id),
    onSuccess: () => refetchProducts(),
  });

  const saveProductMut = useMutation({
    mutationFn: ({
      product,
      draft,
    }: {
      product: AdminMerchantProductRow;
      draft: Parameters<typeof buildAdminMerchantProductPayload>[1];
    }) => saveAdminMerchantProduct(token, merchantPhone, buildAdminMerchantProductPayload(product, draft)),
    onSuccess: () => {
      setEditingProduct(null);
      refetchProducts();
      qc.invalidateQueries({ queryKey: ['merchant-details', merchantPhone] });
    },
  });

  const removeServiceMut = useMutation({
    mutationFn: (serviceId: string) => {
      const merchant = data?.merchant;
      if (!merchant) throw new Error('بيانات التاجر غير محملة.');
      const current = normalizeMerchantServiceIds(merchant.serviceIds, merchant.primaryServiceId);
      const next = current.filter((id) => id !== serviceId);
      if (next.length === 0) throw new Error('لا يمكن حذف آخر خدمة للتاجر.');
      const primaryServiceId = merchant.primaryServiceId === serviceId ? next[0] : merchant.primaryServiceId;
      return updateMerchantCategory(token, {
        merchantPhone,
        primaryServiceId,
        serviceIds: next,
        isBazaarMember: merchant.isBazaarMember,
      });
    },
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['merchant-details', merchantPhone] });
      qc.invalidateQueries({ queryKey: ['merchants'] });
    },
  });

  if (isLoading) return <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>;
  if (error || !data) return <p className="adm-error">{error instanceof Error ? error.message : 'غير موجود'}</p>;

  const m = data.merchant;
  const storeSections = (m.productSections ?? []) as AdminProductSection[];
  const serviceIds = normalizeMerchantServiceIds(m.serviceIds, m.primaryServiceId);
  const productRows = (Array.isArray(products) && products.length ? products : data.products) as AdminMerchantProductRow[];
  const canAppearInBazaar =
    serviceIds.includes('product') ||
    serviceIds.includes('restaurant') ||
    m.primaryServiceId === 'product' ||
    m.primaryServiceId === 'restaurant';

  const isDoctor =
    m.primaryServiceId === 'beauty' &&
    (m.serviceSubCategory === 'أطباء وعيادات' ||
      (m as { subCategoryId?: string }).subCategoryId === 'أطباء وعيادات');

  const isPharmacyOrLab =
    m.primaryServiceId === 'beauty' &&
    (m.serviceSubCategory === 'صيدلية' ||
      m.serviceSubCategory === 'مختبرات طبية' ||
      (m as { subCategoryId?: string }).subCategoryId === 'صيدلية' ||
      (m as { subCategoryId?: string }).subCategoryId === 'مختبرات طبية');

  // حقول الصور موحّدة مع صفحة التعديل: حقلان فقط حسب نوع الكيان،
  // مع إزالة التكرار عند تساوي الروابط.
  const galleryItems: Array<{ label: string; url?: string | null }> = [];
  if (isDoctor) {
    galleryItems.push({ label: 'صورة البروفايل', url: m.profileImageUrl });
    galleryItems.push({ label: 'صورة العيادة', url: m.clinicImageUrl });
  } else if (isPharmacyOrLab) {
    const isLab = m.serviceSubCategory === 'مختبرات طبية';
    const logoUrl = m.logoImageUrl || m.profileImageUrl;
    const facadeUrl = m.clinicImageUrl || m.coverImageUrl;
    galleryItems.push({
      label: isLab ? 'شعار المختبر' : 'شعار الصيدلية',
      url: logoUrl,
    });
    galleryItems.push({
      label: isLab ? 'صورة واجهة المختبر' : 'صورة واجهة الصيدلية',
      url: facadeUrl,
    });
  } else {
    const profileUrl = m.profileImageUrl || m.logoImageUrl;
    const facadeUrl = m.coverImageUrl || m.clinicImageUrl;
    galleryItems.push({ label: 'صورة البروفايل / الشعار', url: profileUrl });
    galleryItems.push({ label: 'صورة الغلاف / الواجهة', url: facadeUrl });
  }
  // إزالة العناصر الفارغة أو المكررة رابطاً.
  const seenUrls = new Set<string>();
  const uniqueGalleryItems = galleryItems.filter((item) => {
    const url = String(item.url || '').trim();
    if (!url) return false;
    if (seenUrls.has(url)) return false;
    seenUrls.add(url);
    return true;
  });
  uniqueGalleryItems.push(
    ...(m.workSampleUrls || []).map((url, index) => ({
      label: `عمل سابق ${index + 1}`,
      url,
    })),
  );

  const productLabel = (p: { name?: string; nameAr?: string; title?: string; id: string }) =>
    p.name || p.nameAr || p.title || p.id;

  return (
    <div>
      <div className="adm-page-header">
        <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
          <AdminAvatar
            src={pickMerchantAvatarUrl(m)}
            alt={m.storeName || m.fullName || merchantPhone}
            size="lg"
          />
          <h1 style={{ margin: 0 }}>{m.storeName || m.fullName || merchantPhone}</h1>
        </div>
        <div className="adm-contact-actions">
          <WhatsAppButton
            phone={m.phone}
            role={merchantWhatsAppRole(m.primaryServiceId)}
            displayName={m.storeName || m.fullName}
            size="md"
            label="تواصل واتساب"
          />
          <button type="button" className="adm-btn adm-btn-secondary" onClick={() => navigate(-1)}>
            رجوع
          </button>
        </div>
      </div>

      <div className="adm-tabs">
        <button type="button" className={`adm-tab ${tab === 'info' ? 'active' : ''}`} onClick={() => setTab('info')}>
          المعلومات
        </button>
        <button type="button" className={`adm-tab ${tab === 'products' ? 'active' : ''}`} onClick={() => setTab('products')}>
          المنتجات ({data.stats?.totalProducts ?? productRows.length})
        </button>
        <button type="button" className={`adm-tab ${tab === 'reviews' ? 'active' : ''}`} onClick={() => setTab('reviews')}>
          التقييمات
        </button>
      </div>

      {tab === 'info' && (
        <div className="adm-card">
          <div style={{ display: 'flex', alignItems: 'center', gap: 12, marginBottom: 16 }}>
            <h3 style={{ margin: 0, flex: 1 }}>الصور</h3>
            {hasPermission('canApprove') && (
              <button type="button" className="adm-btn adm-btn-primary" onClick={() => setEditingMerchant(true)}>
                ✏️ تعديل المعلومات
              </button>
            )}
          </div>
          {String(m.description || '').trim() ? (
            <div
              style={{
                marginBottom: 18,
                padding: '12px 14px',
                borderRadius: 10,
                background: 'rgba(20, 91, 102, 0.05)',
                border: '1px solid rgba(20, 91, 102, 0.12)',
              }}
            >
              <span className="adm-stat-label" style={{ display: 'block', marginBottom: 6 }}>
                الوصف
              </span>
              <p style={{ margin: 0, whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>
                {m.description}
              </p>
            </div>
          ) : null}
          <AdminMediaGallery
            items={uniqueGalleryItems}
          />
          <div className="adm-grid adm-grid-2" style={{ marginBottom: 20, marginTop: 24 }}>
            <div>
              <span className="adm-stat-label">الهاتف</span>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
                <span dir="ltr">{m.phone}</span>
                <WhatsAppButton
                  phone={m.phone}
                  role={merchantWhatsAppRole(m.primaryServiceId)}
                  displayName={m.storeName || m.fullName}
                />
              </div>
            </div>
            <div><span className="adm-stat-label">القسم</span><div>{formatPrimaryServiceLabel(m.primaryServiceId)}</div></div>
            <div><span className="adm-stat-label">عدد الخدمات</span><div>{serviceIds.length}</div></div>
            <div><span className="adm-stat-label">العنوان</span><div>{m.address || '—'}</div></div>
            <div><span className="adm-stat-label">التقييم</span><div>{formatAdminNumber(m.rating)}</div></div>
            <div>
              <span className="adm-stat-label">الموافقة</span>
              <div>{(m.isApproved ?? m.approvalStatus === 'approved') ? <span className="adm-badge adm-badge-success">معتمد</span> : <span className="adm-badge adm-badge-warning">معلق</span>}</div>
            </div>
            <div>
              <span className="adm-stat-label">التجميد</span>
              <div>{m.isFrozen ? <span className="adm-badge adm-badge-danger">مجمد</span> : <span className="adm-badge adm-badge-success">نشط</span>}</div>
            </div>
            <div>
              <span className="adm-stat-label">بازار ومطاعم الغيث</span>
              <div>
                {m.isBazaarMember ? (
                  <span className="adm-badge adm-badge-success">ظاهر في البازار</span>
                ) : (
                  <span className="adm-badge adm-badge-muted">غير مضاف</span>
                )}
              </div>
            </div>
          </div>
          <div className="adm-services-card" style={{ marginBottom: 20 }}>
            <div>
              <h3 style={{ margin: 0 }}>بازار ومطاعم الغيث</h3>
              <p style={{ margin: '4px 0 0', color: 'var(--adm-muted)', fontSize: '0.85rem' }}>
                فعّل هذا الخيار ليظهر متجر التاجر في قسم «بازار ومطاعم الغيث» للزبائن.
                يشترط أن يكون التاجر متجراً أو مطعماً ولديه منتجات معتمدة.
              </p>
            </div>
            {hasPermission('canApprove') ? (
              <div style={{ marginTop: 12, display: 'flex', gap: 8, flexWrap: 'wrap', alignItems: 'center' }}>
                <button
                  type="button"
                  className={`adm-btn ${m.isBazaarMember ? 'adm-btn-danger' : 'adm-btn-primary'}`}
                  disabled={bazaarMut.isPending || (!m.isBazaarMember && !canAppearInBazaar)}
                  onClick={() => {
                    const next = !m.isBazaarMember;
                    const ok = confirm(
                      next
                        ? 'إظهار هذا المتجر في بازار ومطاعم الغيث؟'
                        : 'إخفاء هذا المتجر من بازار ومطاعم الغيث؟',
                    );
                    if (ok) bazaarMut.mutate(next);
                  }}
                >
                  {bazaarMut.isPending
                    ? 'جاري الحفظ...'
                    : m.isBazaarMember
                      ? 'إخفاء من بازار ومطاعم الغيث'
                      : 'إظهار المتجر في بازار ومطاعم الغيث'}
                </button>
                {!canAppearInBazaar && !m.isBazaarMember && (
                  <span className="adm-stat-label">
                    متاح فقط لتجار المتاجر أو المطاعم
                  </span>
                )}
              </div>
            ) : (
              <p className="adm-stat-label" style={{ marginTop: 12 }}>لا صلاحية لتعديل البازار</p>
            )}
            {bazaarMut.error && (
              <p className="adm-error">
                {bazaarMut.error instanceof Error ? bazaarMut.error.message : 'فشل تحديث البازار'}
              </p>
            )}
          </div>
          <div className="adm-services-card" style={{ marginBottom: 20 }}>
            <div>
              <h3 style={{ margin: 0 }}>خدمات التاجر</h3>
              <p style={{ margin: '4px 0 0', color: 'var(--adm-muted)', fontSize: '0.85rem' }}>
                مسجل في {serviceIds.length} خدمة. يمكنك حذف خدمة لا تريد أن يظهر فيها التاجر.
              </p>
            </div>
            <div className="adm-services-list">
              {serviceIds.map((serviceId) => {
                const isPrimary = serviceId === m.primaryServiceId;
                const canRemove = hasPermission('canApprove') && serviceIds.length > 1;
                return (
                  <div key={serviceId} className="adm-service-pill">
                    <div>
                      <strong>{formatPrimaryServiceLabel(serviceId)}</strong>
                      {isPrimary && <span className="adm-badge adm-badge-muted" style={{ marginRight: 8 }}>رئيسية</span>}
                    </div>
                    {canRemove ? (
                      <button
                        type="button"
                        className="adm-btn adm-btn-danger"
                        disabled={removeServiceMut.isPending}
                        onClick={() => {
                          if (confirm(`حذف خدمة «${formatPrimaryServiceLabel(serviceId)}» من هذا التاجر؟`)) {
                            removeServiceMut.mutate(serviceId);
                          }
                        }}
                      >
                        حذف الخدمة
                      </button>
                    ) : (
                      <span className="adm-stat-label">
                        {serviceIds.length <= 1 ? 'آخر خدمة' : 'لا صلاحية'}
                      </span>
                    )}
                  </div>
                );
              })}
            </div>
            {removeServiceMut.error && (
              <p className="adm-error">
                {removeServiceMut.error instanceof Error ? removeServiceMut.error.message : 'فشل حذف الخدمة'}
              </p>
            )}
          </div>
          {hasPermission('canApprove') && (
            <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
              <button type="button" className="adm-btn adm-btn-primary" onClick={() => approveMut.mutate(!(m.isApproved ?? m.approvalStatus === 'approved'))}>
                {(m.isApproved ?? m.approvalStatus === 'approved') ? 'إلغاء الموافقة' : 'موافقة'}
              </button>
              <button type="button" className="adm-btn adm-btn-secondary" onClick={() => freezeMut.mutate(!m.isFrozen)}>
                {m.isFrozen ? 'إلغاء التجميد' : 'تجميد المتجر'}
              </button>
            </div>
          )}
          {data.stats && (
            <div className="adm-grid adm-grid-3" style={{ marginTop: 24 }}>
              <div className="adm-card" style={{ padding: 12 }}>
                <div className="adm-stat-value">{formatAdminNumber(data.stats.totalOrders)}</div>
                <div className="adm-stat-label">الطلبات</div>
              </div>
              <div className="adm-card" style={{ padding: 12 }}>
                <div className="adm-stat-value">{formatAdminNumber(data.stats.totalRevenue)}</div>
                <div className="adm-stat-label">الإيراد (د.ع)</div>
              </div>
              <div className="adm-card" style={{ padding: 12 }}>
                <div className="adm-stat-value">{formatAdminNumber(data.stats.totalProducts)}</div>
                <div className="adm-stat-label">المنتجات</div>
              </div>
            </div>
          )}
        </div>
      )}

      {tab === 'products' && (
        <div className="adm-table-wrap">
          {productsLoading && <p style={{ padding: 16, color: 'var(--adm-muted)' }}>جاري تحميل المنتجات...</p>}
          {productsError && (
            <p className="adm-error" style={{ padding: 16 }}>
              {productsError instanceof Error ? productsError.message : 'تعذر تحميل المنتجات'}
            </p>
          )}
          <table className="adm-table">
            <thead>
              <tr>
                <th>الصورة</th>
                <th>الاسم</th>
                <th>قسم المنشور فيه</th>
                <th>السعر</th>
                <th>متوفر</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              {productRows.map((p) => (
                <tr key={p.id}>
                  <td>
                    {(p.image || p.imageUrl) ? (
                      <ClickableImageThumb
                        src={p.image || p.imageUrl || ''}
                        alt={productLabel(p)}
                        className="adm-product-thumb-sm"
                      />
                    ) : (
                      <div className="adm-product-thumb-sm adm-product-thumb-empty">—</div>
                    )}
                  </td>
                  <td>{productLabel(p)}</td>
                  <td>{storeSectionLabel(storeSections, p)}</td>
                  <td>{formatAdminMoney(p.price)}</td>
                  <td>{(p.isAvailable ?? p.available) !== false ? 'نعم' : 'لا'}</td>
                  <td>
                    <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                      {hasPermission('canApprove') && (
                        <button
                          type="button"
                          className="adm-btn adm-btn-secondary"
                          onClick={() => setEditingProduct(p)}
                        >
                          تعديل
                        </button>
                      )}
                      {hasPermission('canDelete') && (
                        <button
                          type="button"
                          className="adm-btn adm-btn-danger"
                          onClick={() => {
                            if (confirm('حذف هذا المنتج؟')) deleteProductMut.mutate(p.id);
                          }}
                        >
                          حذف
                        </button>
                      )}
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          {!productRows.length && !productsLoading && (
            <p style={{ padding: 16, color: 'var(--adm-muted)' }}>لا توجد منتجات</p>
          )}
          {saveProductMut.error && (
            <p className="adm-error" style={{ padding: 16 }}>
              {saveProductMut.error instanceof Error
                ? saveProductMut.error.message
                : 'فشل حفظ المنتج'}
            </p>
          )}
        </div>
      )}

      {tab === 'reviews' && (
        <div className="adm-card">
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 12 }}>
            <span style={{ color: 'var(--adm-muted)', fontSize: 13 }}>
              إجمالي التقييمات: {reviewsData?.total ?? 0}
            </span>
            <button type="button" className="adm-btn" onClick={() => void refetchReviews()}>
              تحديث
            </button>
          </div>
          {reviewsLoading && <p style={{ color: 'var(--adm-muted)' }}>جاري تحميل التقييمات...</p>}
          {reviewsError && (
            <p className="adm-error">
              {reviewsError instanceof Error ? reviewsError.message : 'تعذر تحميل التقييمات'}
            </p>
          )}
          <div className="adm-table-wrap">
            <table className="adm-table">
              <thead>
                <tr>
                  <th>الوقت</th>
                  <th>الزبون</th>
                  <th>النجوم</th>
                  <th>التعليق</th>
                  <th>رد التاجر</th>
                  <th></th>
                </tr>
              </thead>
              <tbody>
                {(reviewsData?.items ?? []).map((review: AdminMerchantReview) => (
                  <tr key={review.id}>
                    <td>{review.createdAt ? new Date(review.createdAt).toLocaleDateString('ar-EG') : '—'}</td>
                    <td dir="ltr">
                      {review.customerName || review.customerPhone || '—'}
                    </td>
                    <td>{'★'.repeat(Math.max(0, Math.min(5, review.stars)))}</td>
                    <td style={{ maxWidth: 280 }}>{review.comment || '—'}</td>
                    <td style={{ maxWidth: 200 }}>{review.reply || '—'}</td>
                    <td>
                      {hasPermission('canDelete') && (
                        <button
                          type="button"
                          className="adm-btn adm-btn-danger"
                          disabled={deleteReviewMut.isPending}
                          onClick={() => {
                            if (confirm('حذف هذا التقييم؟')) deleteReviewMut.mutate(review.id);
                          }}
                        >
                          حذف
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
                {(reviewsData?.items?.length ?? 0) === 0 && !reviewsLoading && (
                  <tr>
                    <td colSpan={6} style={{ color: 'var(--adm-muted)' }}>
                      لا توجد تقييمات
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {editingProduct && (
        <AdminMerchantProductEditModal
          product={editingProduct}
          sections={storeSections}
          disabled={!hasPermission('canApprove')}
          saving={saveProductMut.isPending}
          error={
            saveProductMut.error instanceof Error
              ? saveProductMut.error.message
              : saveProductMut.error
                ? 'فشل حفظ المنتج'
                : null
          }
          onClose={() => {
            if (!saveProductMut.isPending) setEditingProduct(null);
          }}
          onSave={(draft) => saveProductMut.mutate({ product: editingProduct, draft })}
        />
      )}

      {editingMerchant && (
        <EditMerchantModal
          merchant={m}
          isDoctor={
            m.primaryServiceId === 'beauty' &&
            (m.serviceSubCategory === 'أطباء وعيادات' || (m as { subCategoryId?: string }).subCategoryId === 'أطباء وعيادات')
          }
          isPharmacy={
            m.primaryServiceId === 'beauty' &&
            (m.serviceSubCategory === 'صيدلية' ||
              m.serviceSubCategory === 'مختبرات طبية' ||
              (m as { subCategoryId?: string }).subCategoryId === 'صيدلية' ||
              (m as { subCategoryId?: string }).subCategoryId === 'مختبرات طبية')
          }
          onClose={() => setEditingMerchant(false)}
        />
      )}
    </div>
  );
}

function storeSectionLabel(sections: AdminProductSection[], product: AdminMerchantProductRow) {
  const sectionId = String(product.sectionId ?? product.section_id ?? '').trim();
  if (!sectionId) return '—';
  const match = sections.find((section) => section.id === sectionId);
  return match?.nameAr || sectionId;
}

function normalizeMerchantServiceIds(serviceIds: string[] | undefined, primaryServiceId?: string) {
  const ids = new Set<string>();
  const primary = String(primaryServiceId || '').trim();
  if (primary) ids.add(primary);
  for (const raw of serviceIds || []) {
    const id = String(raw || '').trim();
    if (id) ids.add(id);
  }
  return [...ids];
}
