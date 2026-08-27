import React, { useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { loadMerchantDetails, loadMerchants } from '../../../admin-api';
import { DOCTOR_SPECIALTIES } from '../../../admin-types';
import type { MerchantSummary } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { useAuth } from '../../context/AuthContext';
import { EditMerchantModal } from '../merchants/EditMerchantModal';
import { MerchantQuickActions } from '../../components/MerchantQuickActions';
import { AdminPagination } from '../../components/AdminPagination';
import { AdminAvatar, pickMerchantAvatarUrl } from '../../components/AdminAvatar';
import {
  type HealthBeautySubCategoryId,
  isLabMerchant,
  isPharmacyMerchant,
  matchesHealthBeautySubCategory,
} from './constants';
import type { WhatsAppContactRole } from '../../utils/whatsapp';

/** بيانات التعديل الكاملة — تملأ النافذة من الخادم وليس من ملخص القائمة. */
type EditMerchantData = {
  phone: string;
  storeName: string;
  description: string;
  address?: string;
  specialty?: string | null;
  specialties?: string[] | null;
  workingDays?: string[] | null;
  doctorPhone?: string | null;
  clinicPhone?: string | null;
  openTime?: string | null;
  closeTime?: string | null;
  morningOpenTime?: string | null;
  morningCloseTime?: string | null;
  eveningOpenTime?: string | null;
  eveningCloseTime?: string | null;
  profileImageUrl?: string | null;
  logoImageUrl?: string | null;
  coverImageUrl?: string | null;
  clinicImageUrl?: string | null;
  avatarImageUrl?: string | null;
  serviceSubCategory?: string | null;
};

type Props = {
  title: string;
  subCategoryId: HealthBeautySubCategoryId;
  registerPath: string;
  registerLabel: string;
  emptyHint: string;
};

export function HealthBeautyMerchantsPage({
  title,
  subCategoryId,
  registerPath,
  registerLabel,
  emptyHint,
}: Props) {
  const token = useAdminToken();
  const { hasPermission } = useAuth();
  const [q, setQ] = useState('');
  const [specialtyFilter, setSpecialtyFilter] = useState('');
  const [editingMerchant, setEditingMerchant] = useState<EditMerchantData | null>(null);
  const [page, setPage] = useState(1);
  const PAGE_SIZE = 15;
  const isDoctorsPage = subCategoryId === 'أطباء وعيادات';

  // فتح التعديل: نجلب التفاصيل الكاملة من الخادم حتى تظهر كل بيانات الطبيب
  // (التخصصات/الأيام/الهواتف/الدوام) بدل تمرير ملخص القائمة الفارغ.
  const handleEditMerchant = async (m: MerchantSummary) => {
    try {
      const detail = await loadMerchantDetails(token, m.phone);
      const dm = detail?.merchant;
      if (dm) {
        setEditingMerchant({
          phone: dm.phone,
          storeName: dm.storeName,
          description: dm.description ?? '',
          address: (dm as { address?: string }).address,
          specialty: dm.specialty ?? null,
          specialties: dm.specialties ?? null,
          workingDays: dm.workingDays ?? null,
          doctorPhone: dm.doctorPhone ?? null,
          clinicPhone: dm.clinicPhone ?? null,
          openTime: dm.openTime ?? null,
          closeTime: dm.closeTime ?? null,
          morningOpenTime: (dm as { morningOpenTime?: string | null }).morningOpenTime ?? null,
          morningCloseTime: (dm as { morningCloseTime?: string | null }).morningCloseTime ?? null,
          eveningOpenTime: (dm as { eveningOpenTime?: string | null }).eveningOpenTime ?? null,
          eveningCloseTime: (dm as { eveningCloseTime?: string | null }).eveningCloseTime ?? null,
          profileImageUrl: dm.profileImageUrl ?? null,
          logoImageUrl: dm.logoImageUrl ?? null,
          coverImageUrl: dm.coverImageUrl ?? null,
          clinicImageUrl: dm.clinicImageUrl ?? null,
          avatarImageUrl: dm.avatarImageUrl ?? null,
          serviceSubCategory:
            dm.serviceSubCategory ??
            m.serviceSubCategory ??
            subCategoryId,
        });
        return;
      }
    } catch (_) {
      // إن فشل الجلب نفتح ببيانات الملخص المتاحة.
    }
    setEditingMerchant({
      phone: m.phone,
      storeName: m.storeName,
      description: m.description ?? '',
      specialty: m.specialty ?? null,
      profileImageUrl: m.profileImageUrl ?? null,
      logoImageUrl: m.logoImageUrl ?? null,
      coverImageUrl: m.coverImageUrl ?? null,
      clinicImageUrl: m.clinicImageUrl ?? null,
      avatarImageUrl: m.avatarImageUrl ?? null,
      serviceSubCategory: m.serviceSubCategory ?? subCategoryId,
    });
  };
  const { data = [], isLoading } = useQuery({
    queryKey: ['merchants'],
    queryFn: () => loadMerchants(token),
    refetchOnMount: 'always',
  });

  const filtered = useMemo(() => {
    const base = data.filter((m) => {
      if (subCategoryId === 'صيدلية') {
        return isPharmacyMerchant(m);
      }
      if (subCategoryId === 'مختبرات طبية') {
        return isLabMerchant(m);
      }
      if (m.primaryServiceId !== 'beauty') return false;
      return matchesHealthBeautySubCategory(m, subCategoryId);
    });
    const withSpecialty = specialtyFilter
      ? base.filter((m) => (m.specialty || '').trim() === specialtyFilter)
      : base;
    const hay = q.trim().toLowerCase();
    if (!hay) return withSpecialty;
    return withSpecialty.filter((m) =>
      `${m.phone} ${m.storeName} ${m.fullName} ${m.serviceSubCategory ?? ''} ${m.specialty ?? ''}`
        .toLowerCase()
        .includes(hay),
    );
  }, [data, q, subCategoryId, specialtyFilter]);

  const pageRows = useMemo(() => {
    const offset = (page - 1) * PAGE_SIZE;
    return filtered.slice(offset, offset + PAGE_SIZE);
  }, [filtered, page]);

  return (
    <div>
      <div className="adm-page-header">
        <h2 style={{ margin: 0 }}>{title}</h2>
        <Link to={registerPath} className="adm-btn adm-btn-primary">
          + {registerLabel}
        </Link>
      </div>
      <div className={`adm-card${isDoctorsPage ? ' adm-grid adm-grid-2' : ''}`} style={{ marginBottom: 16 }}>
        <input
          className="adm-input"
          placeholder="بحث بالاسم أو الهاتف..."
          value={q}
          onChange={(e) => {
            setQ(e.target.value);
            setPage(1);
          }}
        />
        {isDoctorsPage && (
          <select
            className="adm-select"
            value={specialtyFilter}
            onChange={(e) => {
              setSpecialtyFilter(e.target.value);
              setPage(1);
            }}
          >
            <option value="">كل التخصصات</option>
            {DOCTOR_SPECIALTIES.map((item) => (
              <option key={item.id} value={item.id}>
                {item.labelAr}
              </option>
            ))}
          </select>
        )}
      </div>
      {isLoading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : filtered.length === 0 ? (
        <div className="adm-card">
          <p style={{ margin: 0, color: 'var(--adm-muted)' }}>{emptyHint}</p>
          <Link to={registerPath} className="adm-btn adm-btn-primary" style={{ marginTop: 12 }}>
            {registerLabel}
          </Link>
        </div>
      ) : (
        <MerchantsTable
          rows={pageRows}
          showSpecialty={isDoctorsPage}
          whatsappRole={
            subCategoryId === 'صيدلية' || subCategoryId === 'مختبرات طبية'
              ? 'pharmacy'
              : 'doctor'
          }
          canEdit={hasPermission('canApprove')}
          onEdit={(m) => void handleEditMerchant(m)}
        />
      )}
      {filtered.length > PAGE_SIZE && (
        <AdminPagination page={page} pageSize={PAGE_SIZE} total={filtered.length} onPageChange={setPage} />
      )}
      {editingMerchant && (
        <EditMerchantModal
          merchant={editingMerchant}
          isDoctor={isDoctorsPage}
          isPharmacy={
            subCategoryId === 'صيدلية' || subCategoryId === 'مختبرات طبية'
          }
          onClose={() => setEditingMerchant(null)}
        />
      )}
    </div>
  );
}

function MerchantsTable({
  rows,
  showSpecialty,
  whatsappRole,
  canEdit,
  onEdit,
}: {
  rows: MerchantSummary[];
  showSpecialty: boolean;
  whatsappRole: WhatsAppContactRole;
  canEdit: boolean;
  onEdit: (m: MerchantSummary) => void;
}) {
  return (
    <div className="adm-table-wrap">
      <table className="adm-table">
        <thead>
          <tr>
            <th>الصورة</th>
            <th>الاسم</th>
            <th>الهاتف</th>
            {showSpecialty ? <th>التخصص</th> : null}
            <th>التصنيف</th>
            <th>الموافقة</th>
            <th>الطلبات</th>
            <th>إجراءات</th>
            <th></th>
          </tr>
        </thead>
        <tbody>
          {rows.map((m) => (
            <tr key={m.phone}>
              <td>
                <AdminAvatar src={pickMerchantAvatarUrl(m)} alt={m.storeName || m.fullName || ''} />
              </td>
              <td>{m.storeName || m.fullName || '—'}</td>
              <td dir="ltr">{m.phone}</td>
              {showSpecialty ? <td>{m.specialty || '—'}</td> : null}
              <td>{m.serviceSubCategory || '—'}</td>
              <td>
                {m.isApproved ? (
                  <span className="adm-badge adm-badge-success">معتمد</span>
                ) : m.approvalStatus === 'rejected' ? (
                  <span className="adm-badge adm-badge-danger">مرفوض</span>
                ) : (
                  <Link
                    to={`/admin/merchants/${encodeURIComponent(m.phone)}`}
                    className="adm-badge adm-badge-warning"
                    style={{ textDecoration: 'none' }}
                  >
                    معلق — مراجعة
                  </Link>
                )}
              </td>
              <td>{m.totalOrders ?? 0}</td>
              <td>
                <MerchantQuickActions
                  phone={m.phone}
                  label={m.storeName || m.fullName || m.phone}
                  isFrozen={m.isFrozen}
                  invalidateKeys={['merchants']}
                  whatsappPhones={[m.phone]}
                  whatsappRole={whatsappRole}
                />
              </td>
              <td>
                <div style={{ display: 'flex', gap: 6 }}>
                  <Link
                    to={`/admin/merchants/${encodeURIComponent(m.phone)}`}
                    className="adm-btn adm-btn-secondary adm-btn-sm"
                  >
                    إدارة
                  </Link>
                  {canEdit && (
                    <button
                      type="button"
                      className="adm-btn adm-btn-primary adm-btn-sm"
                      onClick={() => onEdit(m)}
                    >
                      تعديل
                    </button>
                  )}
                </div>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
