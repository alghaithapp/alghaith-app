import React, { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { createAdminCarService } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import { ImageUploadField } from '../../components/ImageUploadField';

type ServiceKind =
  | 'car_truck'
  | 'car_machinery_construction'
  | 'car_machinery_agriculture';

const SERVICE_OPTIONS: { value: ServiceKind; label: string }[] = [
  { value: 'car_truck', label: 'طلب سيارة حمل' },
  { value: 'car_machinery_construction', label: 'معدات إنشائية' },
  { value: 'car_machinery_agriculture', label: 'معدات زراعية' },
];

export function RegisterCarServicePage() {
  const token = useAdminToken();
  const navigate = useNavigate();
  const [serviceKind, setServiceKind] = useState<ServiceKind>('car_truck');
  const [ownerPhone, setOwnerPhone] = useState('');
  const [image, setImage] = useState('');
  const [vehicleName, setVehicleName] = useState('');
  const [location, setLocation] = useState('');
  const [year, setYear] = useState('');
  const [color, setColor] = useState('');
  const [contactPhone, setContactPhone] = useState('');
  const [publisherName, setPublisherName] = useState('');
  const [description, setDescription] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');

  const isMachinery = serviceKind !== 'car_truck';
  const vehicleLabel = isMachinery ? 'المعدة' : 'المركبة';

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError('');
    setNotice('');
    if (!image.trim()) {
      setError(`صورة ${vehicleLabel} مطلوبة`);
      return;
    }
    setLoading(true);
    try {
      await createAdminCarService(token, {
        ownerPhone: ownerPhone.trim(),
        sub_category: serviceKind,
        name_ar: vehicleName.trim(),
        car_location: location.trim(),
        car_year: year.trim(),
        car_color: color.trim(),
        contact_phone: (contactPhone.trim() || ownerPhone.trim()),
        publisher_name: publisherName.trim() || undefined,
        description_ar: description.trim() || undefined,
        image: image.trim(),
      });
      setNotice('تم تسجيل الخدمة واعتمادها — ظاهرة الآن في قسم السيارات بالتطبيق.');
      setVehicleName('');
      setLocation('');
      setYear('');
      setColor('');
      setPublisherName('');
      setDescription('');
      setImage('');
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل تسجيل الخدمة');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div>
      <div className="adm-page-header">
        <h1>تسجيل خدمة حمل / معدات</h1>
      </div>
      <form className="adm-card" style={{ maxWidth: 520 }} onSubmit={submit}>
        <p style={{ marginTop: 0, color: 'var(--adm-muted)', lineHeight: 1.7 }}>
          نفس حقول نموذج الزبون في التطبيق — تُنشأ القائمة باسم صاحب الرقم وتُعتمد فوراً
          فتظهر للزبائن داخل قسم السيارات (طلب سيارة حمل / طلبات الآليات والمعدات).
        </p>
        <div className="adm-field">
          <label className="adm-label">نوع الخدمة *</label>
          <select
            className="adm-input"
            value={serviceKind}
            onChange={(e) => setServiceKind(e.target.value as ServiceKind)}
          >
            {SERVICE_OPTIONS.map((opt) => (
              <option key={opt.value} value={opt.value}>
                {opt.label}
              </option>
            ))}
          </select>
        </div>
        <div className="adm-field">
          <label className="adm-label">رقم هاتف صاحب الخدمة *</label>
          <input
            className="adm-input"
            dir="ltr"
            required
            placeholder="07XXXXXXXXX"
            value={ownerPhone}
            onChange={(e) => {
              setOwnerPhone(e.target.value);
              if (!contactPhone) setContactPhone(e.target.value);
            }}
          />
        </div>
        <ImageUploadField label={`صورة ${vehicleLabel} *`} value={image} onChange={setImage} />
        <div className="adm-field">
          <label className="adm-label">نوع {vehicleLabel} *</label>
          <input
            className="adm-input"
            required
            placeholder={isMachinery ? 'مثال: حفار كاتربيلر' : 'مثال: كيا حمل 3 طن'}
            value={vehicleName}
            onChange={(e) => setVehicleName(e.target.value)}
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">مكان {vehicleLabel} *</label>
          <input
            className="adm-input"
            required
            placeholder="المحافظة - المنطقة"
            value={location}
            onChange={(e) => setLocation(e.target.value)}
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">الموديل (السنة) *</label>
          <input
            className="adm-input"
            dir="ltr"
            required
            placeholder="2020"
            value={year}
            onChange={(e) => setYear(e.target.value)}
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">اللون *</label>
          <input
            className="adm-input"
            required
            value={color}
            onChange={(e) => setColor(e.target.value)}
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">رقم التواصل *</label>
          <input
            className="adm-input"
            dir="ltr"
            required
            placeholder="07XXXXXXXXX"
            value={contactPhone}
            onChange={(e) => setContactPhone(e.target.value)}
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">اسم الناشر (اختياري)</label>
          <input
            className="adm-input"
            value={publisherName}
            onChange={(e) => setPublisherName(e.target.value)}
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">وصف إضافي (اختياري)</label>
          <textarea
            className="adm-textarea"
            rows={2}
            value={description}
            onChange={(e) => setDescription(e.target.value)}
          />
        </div>
        {error ? <p className="adm-error">{error}</p> : null}
        {notice ? <div className="adm-alert adm-alert-success">{notice}</div> : null}
        <div style={{ display: 'flex', gap: 8 }}>
          <button type="submit" className="adm-btn adm-btn-primary" disabled={loading}>
            {loading ? 'جاري التسجيل...' : 'تسجيل الخدمة'}
          </button>
          <button
            type="button"
            className="adm-btn adm-btn-secondary"
            onClick={() => navigate(-1)}
          >
            رجوع
          </button>
        </div>
      </form>
    </div>
  );
}
