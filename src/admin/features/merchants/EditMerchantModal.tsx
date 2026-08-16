import React, { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { updateAdminMerchantProfile } from '../../../admin-api';
import { DOCTOR_SPECIALTIES, DOCTOR_WORKING_DAYS } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';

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
  };
  isDoctor: boolean;
  onClose: () => void;
}

export function EditMerchantModal({ merchant, isDoctor, onClose }: Props) {
  const token = useAdminToken();
  const qc = useQueryClient();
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
  const [openTime, setOpenTime] = useState(merchant.openTime || '');
  const [closeTime, setCloseTime] = useState(merchant.closeTime || '');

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
        ...(openTime.trim() ? { openTime: openTime.trim() } : {}),
        ...(closeTime.trim() ? { closeTime: closeTime.trim() } : {}),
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
        <h2 style={{ marginTop: 0 }}>تعديل معلومات {isDoctor ? 'الطبيب' : 'المتجر'}</h2>

        <div className="adm-field">
          <label className="adm-label">الاسم *</label>
          <input className="adm-input" value={storeName} onChange={(e) => setStoreName(e.target.value)} />
        </div>

        {isDoctor && (
          <>
            <div className="adm-field">
              <label className="adm-label">التخصصات</label>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                {DOCTOR_SPECIALTIES.map((item) => {
                  const selected = specialties.includes(item.id);
                  return (
                    <button
                      key={item.id}
                      type="button"
                      onClick={() => toggle(specialties, setSpecialties, item.id)}
                      style={{
                        padding: '6px 12px', borderRadius: 8, cursor: 'pointer', fontSize: 13, fontWeight: 600,
                        border: selected ? '2px solid var(--adm-primary)' : '1px solid var(--adm-border)',
                        background: selected ? 'var(--adm-primary-light)' : 'var(--adm-surface)',
                        color: selected ? 'var(--adm-primary)' : 'var(--adm-muted)',
                      }}
                    >
                      {item.labelAr}
                    </button>
                  );
                })}
              </div>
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
              <div className="adm-field">
                <label className="adm-label">وقت الفتح</label>
                <input className="adm-input" type="time" value={openTime} onChange={(e) => setOpenTime(e.target.value)} />
              </div>
              <div className="adm-field">
                <label className="adm-label">وقت الإغلاق</label>
                <input className="adm-input" type="time" value={closeTime} onChange={(e) => setCloseTime(e.target.value)} />
              </div>
            </div>
          </>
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
