import React, { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useQueryClient } from '@tanstack/react-query';
import { preRegisterDoctor } from '../../../admin-api';
import { DOCTOR_SPECIALTIES, DOCTOR_WORKING_DAYS } from '../../../admin-types';
import {
  DoctorWorkingHoursField,
  defaultDoctorShiftHours,
} from '../../components/DoctorWorkingHoursField';
import { ImageUploadField } from '../../components/ImageUploadField';
import { useAdminToken } from '../../context/AuthContext';
import { deriveOpenCloseFromShifts, type DoctorShiftHours } from '../../utils/workingHours';

export function RegisterDoctorPage() {
  const token = useAdminToken();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const [form, setForm] = useState({
    subscriberPhone: '',
    fullName: '',
    doctorPhone: '',
    clinicPhone: '',
    address: '',
    profileImageUrl: '',
    clinicImageUrl: '',
  });
  const [specialties, setSpecialties] = useState<string[]>([]);
  const [specialtyPick, setSpecialtyPick] = useState('');
  const [workingDays, setWorkingDays] = useState<string[]>([]);
  const [shifts, setShifts] = useState<DoctorShiftHours>(defaultDoctorShiftHours);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  const set = (key: keyof typeof form, value: string) => setForm((f) => ({ ...f, [key]: value }));

  const toggleSpecialty = (id: string) => {
    setSpecialties((prev) => prev.includes(id) ? prev.filter((s) => s !== id) : [...prev, id]);
  };

  const toggleDay = (id: string) => {
    setWorkingDays((prev) => prev.includes(id) ? prev.filter((d) => d !== id) : [...prev, id]);
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (specialties.length === 0) {
      setError('يرجى اختيار تخصص واحد على الأقل.');
      return;
    }
    if (!shifts.morningEnabled && !shifts.eveningEnabled) {
      setError('فعّل فترة صباحية أو مسائية على الأقل.');
      return;
    }
    if (shifts.morningEnabled && (!shifts.morningOpenTime || !shifts.morningCloseTime)) {
      setError('أكمل أوقات الفترة الصباحية.');
      return;
    }
    if (shifts.eveningEnabled && (!shifts.eveningOpenTime || !shifts.eveningCloseTime)) {
      setError('أكمل أوقات الفترة المسائية.');
      return;
    }

    const { openTime, closeTime } = deriveOpenCloseFromShifts(shifts);
    setLoading(true);
    setError('');
    try {
      await preRegisterDoctor(token, {
        subscriberPhone: form.subscriberPhone.trim(),
        fullName: form.fullName.trim(),
        specialty: specialties[0],
        specialties,
        workingDays: workingDays.length ? workingDays : undefined,
        doctorPhone: form.doctorPhone.trim(),
        clinicPhone: form.clinicPhone.trim(),
        address: form.address.trim(),
        openTime,
        closeTime,
        morningOpenTime: shifts.morningEnabled ? shifts.morningOpenTime : '',
        morningCloseTime: shifts.morningEnabled ? shifts.morningCloseTime : '',
        eveningOpenTime: shifts.eveningEnabled ? shifts.eveningOpenTime : '',
        eveningCloseTime: shifts.eveningEnabled ? shifts.eveningCloseTime : '',
        profileImageUrl: form.profileImageUrl || undefined,
        clinicImageUrl: form.clinicImageUrl || undefined,
      });
      await queryClient.invalidateQueries({ queryKey: ['merchants'] });
      navigate('/admin/health-beauty/doctors');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل التسجيل');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div>
      <div className="adm-page-header">
        <h1>تسجيل دكتور</h1>
        <button type="button" className="adm-btn adm-btn-secondary" onClick={() => navigate(-1)}>رجوع</button>
      </div>
      <form className="adm-card" style={{ maxWidth: 720 }} onSubmit={submit}>
        <div className="adm-grid adm-grid-2">
          <div className="adm-field">
            <label className="adm-label">رقم حساب التطبيق *</label>
            <input className="adm-input" dir="ltr" required value={form.subscriberPhone} onChange={(e) => set('subscriberPhone', e.target.value)} />
          </div>
          <div className="adm-field">
            <label className="adm-label">اسم الطبيب *</label>
            <input className="adm-input" required value={form.fullName} onChange={(e) => set('fullName', e.target.value)} />
          </div>
          <div className="adm-field">
            <label className="adm-label">التخصصات * (اختر واحداً أو أكثر)</label>
            <select
              className="adm-select"
              value={specialtyPick}
              onChange={(e) => {
                const id = e.target.value;
                if (id && !specialties.includes(id)) {
                  toggleSpecialty(id);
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
                      onClick={() => toggleSpecialty(id)}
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
            <label className="adm-label">أيام التواجد في العيادة</label>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 4 }}>
              {DOCTOR_WORKING_DAYS.map((day) => {
                const selected = workingDays.includes(day.id);
                return (
                  <button
                    key={day.id}
                    type="button"
                    onClick={() => toggleDay(day.id)}
                    style={{
                      padding: '6px 12px',
                      borderRadius: 8,
                      border: selected ? '2px solid #22c55e' : '1px solid var(--adm-border)',
                      background: selected ? '#f0fdf4' : 'var(--adm-surface)',
                      cursor: 'pointer',
                      fontSize: 13,
                      fontWeight: 600,
                      color: selected ? '#15803d' : 'var(--adm-muted)',
                    }}
                  >
                    {day.labelAr}
                  </button>
                );
              })}
            </div>
            {workingDays.length > 0 && (
              <div style={{ marginTop: 6, fontSize: 12, color: 'var(--adm-muted)' }}>
                أيام العمل: {workingDays.map((id) => DOCTOR_WORKING_DAYS.find((d) => d.id === id)?.labelAr).join('، ')}
              </div>
            )}
          </div>
          <div className="adm-field">
            <label className="adm-label">رقم الدكتور (تواصل) *</label>
            <input className="adm-input" dir="ltr" required value={form.doctorPhone} onChange={(e) => set('doctorPhone', e.target.value)} />
          </div>
          <div className="adm-field">
            <label className="adm-label">رقم العيادة *</label>
            <input className="adm-input" dir="ltr" required value={form.clinicPhone} onChange={(e) => set('clinicPhone', e.target.value)} />
          </div>
        </div>
        <DoctorWorkingHoursField value={shifts} onChange={setShifts} />
        <div className="adm-field">
          <label className="adm-label">عنوان العيادة *</label>
          <textarea className="adm-textarea" rows={2} required value={form.address} onChange={(e) => set('address', e.target.value)} />
        </div>
        <div className="adm-grid adm-grid-2">
          <ImageUploadField label="صورة البروفايل" value={form.profileImageUrl} onChange={(v) => set('profileImageUrl', v)} />
          <ImageUploadField label="صورة العيادة" value={form.clinicImageUrl} onChange={(v) => set('clinicImageUrl', v)} />
        </div>
        {error && <p className="adm-error">{error}</p>}
        <button type="submit" className="adm-btn adm-btn-primary" disabled={loading}>تسجيل الدكتور</button>
      </form>
    </div>
  );
}
