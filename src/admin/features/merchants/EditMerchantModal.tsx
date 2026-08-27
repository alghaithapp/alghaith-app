import React, { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { updateAdminMerchantProfile } from '../../../admin-api';
import { DOCTOR_SPECIALTIES, DOCTOR_WORKING_DAYS } from '../../../admin-types';
import { DoctorWorkingHoursField } from '../../components/DoctorWorkingHoursField';
import { ImageUploadField } from '../../components/ImageUploadField';
import { useAdminToken } from '../../context/AuthContext';
import {
  deriveOpenCloseFromShifts,
  doctorShiftsFromStored,
  type DoctorShiftHours,
} from '../../utils/workingHours';

function firstImageUrl(...values: Array<string | null | undefined>) {
  for (const value of values) {
    const url = String(value || '').trim();
    if (url) return url;
  }
  return '';
}

interface Props {
  merchant: {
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
  isDoctor: boolean;
  /** صيدلية أو مختبر — تفعيل دوام صباحاً/مساءً بدون حقول الطبيب. */
  isPharmacy?: boolean;
  onClose: () => void;
}

export function EditMerchantModal({ merchant, isDoctor, isPharmacy = false, onClose }: Props) {
  const token = useAdminToken();
  const qc = useQueryClient();
  const isLabEntity =
    String(merchant.serviceSubCategory ?? '').trim() === 'مختبرات طبية';
  const entityTitle = isDoctor
    ? 'الطبيب'
    : isLabEntity
      ? 'المختبر'
      : isPharmacy
        ? 'الصيدلية'
        : 'المتجر';
  const [storeName, setStoreName] = useState(merchant.storeName || '');
  const [description, setDescription] = useState(merchant.description || '');
  const [address, setAddress] = useState(merchant.address || '');
  const [specialties, setSpecialties] = useState<string[]>(
    Array.isArray(merchant.specialties)
      ? merchant.specialties
      : merchant.specialty
        ? [merchant.specialty]
        : [],
  );
  const [workingDays, setWorkingDays] = useState<string[]>(merchant.workingDays || []);
  const [doctorPhone, setDoctorPhone] = useState(merchant.doctorPhone || '');
  const [clinicPhone, setClinicPhone] = useState(merchant.clinicPhone || '');
  const [shifts, setShifts] = useState<DoctorShiftHours>(
    doctorShiftsFromStored(merchant),
  );
  const [specialtyPick, setSpecialtyPick] = useState('');
  const [profileImageUrl, setProfileImageUrl] = useState(
    firstImageUrl(merchant.profileImageUrl, merchant.logoImageUrl, merchant.avatarImageUrl),
  );
  const [clinicImageUrl, setClinicImageUrl] = useState(
    firstImageUrl(merchant.clinicImageUrl, merchant.coverImageUrl),
  );

  const mut = useMutation({
    mutationFn: () =>
      updateAdminMerchantProfile(token, {
        merchantPhone: merchant.phone,
        ...(storeName.trim() ? { storeName: storeName.trim() } : {}),
        ...(description.trim() ? { description: description.trim() } : {}),
        ...(address.trim() ? { address: address.trim() } : {}),
        ...(specialties.length ? { specialty: specialties[0], specialties } : {}),
        ...(workingDays.length ? { workingDays } : {}),
        ...(doctorPhone.trim() ? { doctorPhone: doctorPhone.trim() } : {}),
        ...(clinicPhone.trim() ? { clinicPhone: clinicPhone.trim() } : {}),
        profileImageUrl,
        clinicImageUrl,
        ...(() => {
          const { openTime, closeTime } = deriveOpenCloseFromShifts(shifts);
          return {
            openTime,
            closeTime,
            morningOpenTime: shifts.morningEnabled ? shifts.morningOpenTime : '',
            morningCloseTime: shifts.morningEnabled ? shifts.morningCloseTime : '',
            eveningOpenTime: shifts.eveningEnabled ? shifts.eveningOpenTime : '',
            eveningCloseTime: shifts.eveningEnabled ? shifts.eveningCloseTime : '',
          };
        })(),
      }),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['merchant-details', merchant.phone] });
      qc.invalidateQueries({ queryKey: ['merchants'] });
      onClose();
    },
  });

  const toggle = (list: string[], setList: React.Dispatch<React.SetStateAction<string[]>>, id: string) => {
    setList(list.includes(id) ? list.filter((x) => x !== id) : [...list, id]);
  };

  return (
    <div
      style={{
        position: 'fixed', inset: 0, background: 'rgba(0,0,0,0.5)', zIndex: 1000,
        display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 16,
      }}
      onClick={onClose}
    >
      <div
        className="adm-card"
        style={{ maxWidth: 640, width: '100%', maxHeight: '90vh', overflowY: 'auto' }}
        onClick={(e) => e.stopPropagation()}
      >
        <h2 style={{ marginTop: 0 }}>تعديل معلومات {entityTitle}</h2>

        <div className="adm-field">
          <label className="adm-label">الاسم *</label>
          <input className="adm-input" value={storeName} onChange={(e) => setStoreName(e.target.value)} />
        </div>

        <div className="adm-grid adm-grid-2">
          <ImageUploadField
            label={
              isDoctor
                ? 'صورة البروفايل'
                : isLabEntity
                  ? 'شعار المختبر'
                  : isPharmacy
                    ? 'شعار الصيدلية'
                    : 'صورة البروفايل / الشعار'
            }
            value={profileImageUrl}
            onChange={setProfileImageUrl}
          />
          <ImageUploadField
            label={
              isDoctor
                ? 'صورة العيادة'
                : isLabEntity
                  ? 'صورة واجهة المختبر'
                  : isPharmacy
                    ? 'صورة واجهة الصيدلية'
                    : 'صورة الغلاف / الواجهة'
            }
            value={clinicImageUrl}
            onChange={setClinicImageUrl}
          />
        </div>

        {isDoctor && (
          <>
            <div className="adm-field">
              <label className="adm-label">التخصصات</label>
              <select
                className="adm-select"
                value={specialtyPick}
                onChange={(e) => {
                  const id = e.target.value;
                  if (id && !specialties.includes(id)) {
                    setSpecialties([...specialties, id]);
                  }
                  setSpecialtyPick('');
                }}
              >
                <option value="">اختر تخصصاً...</option>
                {DOCTOR_SPECIALTIES.map((item) => (
                  <option key={item.id} value={item.id}>
                    {item.labelAr}
                  </option>
                ))}
              </select>
              {specialties.length > 0 && (
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 8 }}>
                  {specialties.map((id) => (
                    <span
                      key={id}
                      style={{
                        display: 'inline-flex',
                        alignItems: 'center',
                        gap: 6,
                        padding: '4px 10px',
                        borderRadius: 8,
                        background: 'var(--adm-primary-light)',
                        color: 'var(--adm-primary)',
                        fontSize: 13,
                        fontWeight: 600,
                      }}
                    >
                      {DOCTOR_SPECIALTIES.find((s) => s.id === id)?.labelAr ?? id}
                      <button
                        type="button"
                        onClick={() => setSpecialties(specialties.filter((s) => s !== id))}
                        style={{
                          border: 'none',
                          background: 'transparent',
                          color: 'inherit',
                          cursor: 'pointer',
                          fontSize: 15,
                          lineHeight: 1,
                          padding: 0,
                        }}
                        title="إزالة"
                      >
                        ×
                      </button>
                    </span>
                  ))}
                </div>
              )}
            </div>

            <div className="adm-field">
              <label className="adm-label">أيام التواجد</label>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                {DOCTOR_WORKING_DAYS.map((day) => {
                  const selected = workingDays.includes(day.id);
                  return (
                    <button
                      key={day.id}
                      type="button"
                      onClick={() => toggle(workingDays, setWorkingDays, day.id)}
                      style={{
                        padding: '6px 12px', borderRadius: 8, cursor: 'pointer', fontSize: 13, fontWeight: 600,
                        border: selected ? '2px solid #22c55e' : '1px solid var(--adm-border)',
                        background: selected ? '#f0fdf4' : 'var(--adm-surface)',
                        color: selected ? '#15803d' : 'var(--adm-muted)',
                      }}
                    >
                      {day.labelAr}
                    </button>
                  );
                })}
              </div>
            </div>

            <div className="adm-grid adm-grid-2">
              <div className="adm-field">
                <label className="adm-label">رقم الدكتور (تواصل)</label>
                <input className="adm-input" dir="ltr" value={doctorPhone} onChange={(e) => setDoctorPhone(e.target.value)} />
              </div>
              <div className="adm-field">
                <label className="adm-label">رقم العيادة</label>
                <input className="adm-input" dir="ltr" value={clinicPhone} onChange={(e) => setClinicPhone(e.target.value)} />
              </div>
            </div>
            <DoctorWorkingHoursField value={shifts} onChange={setShifts} />
          </>
        )}

        {isPharmacy && !isDoctor && (
          <DoctorWorkingHoursField
            value={shifts}
            onChange={setShifts}
            label={isLabEntity ? 'أوقات دوام المختبر' : 'أوقات دوام الصيدلية'}
          />
        )}

        <div className="adm-field">
          <label className="adm-label">العنوان</label>
          <textarea className="adm-textarea" rows={2} value={address} onChange={(e) => setAddress(e.target.value)} />
        </div>

        <div className="adm-field">
          <label className="adm-label">الوصف</label>
          <textarea className="adm-textarea" rows={3} value={description} onChange={(e) => setDescription(e.target.value)} />
        </div>

        {mut.error && (
          <p className="adm-error">{mut.error instanceof Error ? mut.error.message : 'فشل الحفظ'}</p>
        )}

        <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end', marginTop: 16 }}>
          <button type="button" className="adm-btn adm-btn-secondary" onClick={onClose} disabled={mut.isPending}>
            إلغاء
          </button>
          <button type="button" className="adm-btn adm-btn-primary" onClick={() => mut.mutate()} disabled={mut.isPending}>
            {mut.isPending ? 'جاري الحفظ...' : 'حفظ التعديلات'}
          </button>
        </div>
      </div>
    </div>
  );
}
