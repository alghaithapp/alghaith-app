import React, { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useQueryClient } from '@tanstack/react-query';
import { preRegisterLab } from '../../../admin-api';
import {
  DoctorWorkingHoursField,
  defaultDoctorShiftHours,
} from '../../components/DoctorWorkingHoursField';
import { ImageUploadField } from '../../components/ImageUploadField';
import { useAdminToken } from '../../context/AuthContext';
import { deriveOpenCloseFromShifts, type DoctorShiftHours } from '../../utils/workingHours';

export function RegisterLabPage() {
  const token = useAdminToken();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const [form, setForm] = useState({
    subscriberPhone: '',
    fullName: '',
    contactPhone: '',
    whatsapp: '',
    address: '',
    latitude: '',
    longitude: '',
    profileImageUrl: '',
    clinicImageUrl: '',
  });
  const [shifts, setShifts] = useState<DoctorShiftHours>(() => ({
    ...defaultDoctorShiftHours(),
    morningOpenTime: '08:00',
    morningCloseTime: '13:00',
    eveningOpenTime: '16:00',
    eveningCloseTime: '22:00',
  }));
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  const set = (key: keyof typeof form, value: string) => setForm((f) => ({ ...f, [key]: value }));

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!shifts.morningEnabled && !shifts.eveningEnabled) {
      setError('فعّل دوام صباحاً أو مساءً على الأقل.');
      return;
    }
    if (shifts.morningEnabled && (!shifts.morningOpenTime || !shifts.morningCloseTime)) {
      setError('أكمل أوقات الدوام الصباحي.');
      return;
    }
    if (shifts.eveningEnabled && (!shifts.eveningOpenTime || !shifts.eveningCloseTime)) {
      setError('أكمل أوقات الدوام المسائي.');
      return;
    }

    const { openTime, closeTime } = deriveOpenCloseFromShifts(shifts);
    setLoading(true);
    setError('');
    try {
      await preRegisterLab(token, {
        subscriberPhone: form.subscriberPhone.trim(),
        fullName: form.fullName.trim(),
        contactPhone: form.contactPhone.trim(),
        whatsapp: form.whatsapp.trim() || form.contactPhone.trim(),
        address: form.address.trim(),
        latitude: form.latitude ? Number(form.latitude) : undefined,
        longitude: form.longitude ? Number(form.longitude) : undefined,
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
      navigate('/admin/health-beauty/labs');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل التسجيل');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div>
      <div className="adm-page-header">
        <h1>تسجيل مختبر طبي</h1>
        <button type="button" className="adm-btn adm-btn-secondary" onClick={() => navigate(-1)}>
          رجوع
        </button>
      </div>
      <form className="adm-card" style={{ maxWidth: 720 }} onSubmit={submit}>
        <div className="adm-grid adm-grid-2">
          <div className="adm-field">
            <label className="adm-label">رقم حساب التطبيق *</label>
            <input
              className="adm-input"
              dir="ltr"
              required
              value={form.subscriberPhone}
              onChange={(e) => set('subscriberPhone', e.target.value)}
            />
          </div>
          <div className="adm-field">
            <label className="adm-label">اسم المختبر *</label>
            <input
              className="adm-input"
              required
              value={form.fullName}
              onChange={(e) => set('fullName', e.target.value)}
            />
          </div>
          <div className="adm-field">
            <label className="adm-label">رقم التواصل *</label>
            <input
              className="adm-input"
              dir="ltr"
              required
              value={form.contactPhone}
              onChange={(e) => set('contactPhone', e.target.value)}
            />
          </div>
          <div className="adm-field">
            <label className="adm-label">واتساب</label>
            <input
              className="adm-input"
              dir="ltr"
              value={form.whatsapp}
              onChange={(e) => set('whatsapp', e.target.value)}
            />
          </div>
        </div>

        <DoctorWorkingHoursField
          value={shifts}
          onChange={setShifts}
          label="أوقات دوام المختبر"
        />

        <div className="adm-field">
          <label className="adm-label">العنوان *</label>
          <textarea
            className="adm-textarea"
            rows={2}
            required
            value={form.address}
            onChange={(e) => set('address', e.target.value)}
          />
        </div>
        <div className="adm-grid adm-grid-2">
          <div className="adm-field">
            <label className="adm-label">خط العرض (الخريطة)</label>
            <input
              className="adm-input"
              dir="ltr"
              value={form.latitude}
              onChange={(e) => set('latitude', e.target.value)}
              placeholder="32.93"
            />
          </div>
          <div className="adm-field">
            <label className="adm-label">خط الطول (الخريطة)</label>
            <input
              className="adm-input"
              dir="ltr"
              value={form.longitude}
              onChange={(e) => set('longitude', e.target.value)}
              placeholder="44.77"
            />
          </div>
        </div>
        <div className="adm-grid adm-grid-2">
          <ImageUploadField
            label="شعار المختبر"
            value={form.profileImageUrl}
            onChange={(v) => set('profileImageUrl', v)}
          />
          <ImageUploadField
            label="صورة واجهة المختبر"
            value={form.clinicImageUrl}
            onChange={(v) => set('clinicImageUrl', v)}
          />
        </div>
        {error && <p className="adm-error">{error}</p>}
        <button type="submit" className="adm-btn adm-btn-primary" disabled={loading}>
          تسجيل المختبر
        </button>
      </form>
    </div>
  );
}
