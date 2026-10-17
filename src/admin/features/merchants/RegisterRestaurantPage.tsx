import React, { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import {
  RESTAURANT_CUISINE_TYPES,
  RESTAURANT_VENUE_TYPES,
  type RestaurantMenuSectionInput,
  type RestaurantOwnerRegisterPayload,
} from '../../../admin-types';
import { registerRestaurantOwner, uploadMerchantImage } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';

interface ItemDraft {
  name: string;
  price: string;
  description: string;
  imageFile: File | null;
  imagePreview: string;
}

interface SectionDraft {
  name: string;
  items: ItemDraft[];
}

const emptyItem = (): ItemDraft => ({
  name: '',
  price: '',
  description: '',
  imageFile: null,
  imagePreview: '',
});

export function RegisterRestaurantPage() {
  const token = useAdminToken();
  const navigate = useNavigate();
  const [phone, setPhone] = useState('');
  const [storeName, setStoreName] = useState('');
  const [fullName, setFullName] = useState('');
  const [address, setAddress] = useState('');
  const [venue, setVenue] = useState<string>(RESTAURANT_VENUE_TYPES[0]);
  const [cuisine, setCuisine] = useState<string>(RESTAURANT_CUISINE_TYPES[0]);
  const [note, setNote] = useState('');
  const [logoFile, setLogoFile] = useState<File | null>(null);
  const [logoPreview, setLogoPreview] = useState('');
  const [sections, setSections] = useState<SectionDraft[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [success, setSuccess] = useState('');

  const updateSection = (index: number, patch: Partial<SectionDraft>) => {
    setSections((prev) =>
      prev.map((section, i) => (i === index ? { ...section, ...patch } : section)),
    );
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setError('');
    setSuccess('');

    const ownerPhone = phone.trim();
    try {
      let logoImageUrl: string | undefined;
      if (logoFile) {
        logoImageUrl = await uploadMerchantImage(token, logoFile, ownerPhone);
      }

      const menu: RestaurantMenuSectionInput[] = [];
      for (const section of sections) {
        const items = [];
        for (const item of section.items) {
          const name = item.name.trim();
          if (!name) continue;
          const price = Number(item.price);
          if (!Number.isFinite(price) || price < 0) {
            throw new Error(`سعر الصنف «${name}» غير صالح.`);
          }
          let imageUrl: string | undefined;
          if (item.imageFile) {
            imageUrl = await uploadMerchantImage(token, item.imageFile, ownerPhone);
          }
          items.push({
            name,
            price,
            description: item.description.trim() || undefined,
            imageUrl,
          });
        }
        if (section.name.trim() || items.length > 0) {
          menu.push({ name: section.name.trim(), items });
        }
      }

      const payload: RestaurantOwnerRegisterPayload = {
        merchantPhone: ownerPhone,
        storeName: storeName.trim() || undefined,
        fullName: fullName.trim() || undefined,
        address: address.trim(),
        cuisine,
        venue,
        note: note.trim() || undefined,
        logoImageUrl,
        sections: menu.length > 0 ? menu : undefined,
      };
      const result = await registerRestaurantOwner(token, payload);
      setSuccess(
        `تم تسجيل «${result.storeName}» بنجاح — ${result.sectionsCount} قسم و ${result.productsCount} صنف.`,
      );
      setTimeout(() => navigate(`/admin/merchants/${encodeURIComponent(result.phone)}`), 1200);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل التسجيل');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div>
      <div className="adm-page-header">
        <h1>تسجيل صاحب مطعم</h1>
        <button type="button" className="adm-btn adm-btn-secondary" onClick={() => navigate(-1)}>
          رجوع
        </button>
      </div>

      <form className="adm-card" style={{ maxWidth: 680, marginBottom: 24 }} onSubmit={submit}>
        <h2 style={{ marginTop: 0, fontSize: 18 }}>بيانات المطعم</h2>
        <p style={{ color: 'var(--adm-muted)', marginTop: 0 }}>
          تسجيل مباشر لأصحاب المطاعم غير المسجلين — يظهر المطعم في تطبيق الزبون فوراً.
        </p>
        <div className="adm-field">
          <label className="adm-label">رقم هاتف صاحب المطعم *</label>
          <input
            className="adm-input"
            dir="ltr"
            required
            value={phone}
            onChange={(e) => setPhone(e.target.value)}
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">اسم المطعم</label>
          <input
            className="adm-input"
            value={storeName}
            onChange={(e) => setStoreName(e.target.value)}
            placeholder="يظهر للزبائن في قائمة المطاعم"
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">اسم المالك</label>
          <input
            className="adm-input"
            value={fullName}
            onChange={(e) => setFullName(e.target.value)}
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">عنوان المطعم *</label>
          <input
            className="adm-input"
            required
            value={address}
            onChange={(e) => setAddress(e.target.value)}
            placeholder="مثال: الصويرة — شارع ..."
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">نوع المنشأة</label>
          <select
            className="adm-select"
            value={venue}
            onChange={(e) => setVenue(e.target.value)}
          >
            {RESTAURANT_VENUE_TYPES.map((v) => (
              <option key={v} value={v}>{v}</option>
            ))}
          </select>
        </div>
        <div className="adm-field">
          <label className="adm-label">نوع الطعام *</label>
          <select
            className="adm-select"
            value={cuisine}
            onChange={(e) => setCuisine(e.target.value)}
          >
            {RESTAURANT_CUISINE_TYPES.map((c) => (
              <option key={c} value={c}>{c}</option>
            ))}
          </select>
        </div>
        <div className="adm-field">
          <label className="adm-label">شعار المطعم</label>
          <input
            type="file"
            accept="image/*"
            onChange={(e) => {
              const file = e.target.files?.[0] ?? null;
              setLogoFile(file);
              setLogoPreview(file ? URL.createObjectURL(file) : '');
            }}
          />
          {logoPreview && (
            <img
              src={logoPreview}
              alt="شعار المطعم"
              style={{ marginTop: 8, width: 72, height: 72, objectFit: 'cover', borderRadius: 8 }}
            />
          )}
        </div>
        <div className="adm-field">
          <label className="adm-label">ملاحظة</label>
          <textarea
            className="adm-textarea"
            rows={2}
            value={note}
            onChange={(e) => setNote(e.target.value)}
          />
        </div>

        <h2 style={{ fontSize: 18 }}>المنيو والأقسام</h2>
        <p style={{ color: 'var(--adm-muted)', marginTop: 0 }}>
          اختياري — أضف أقسام المنيو وأصنافها الآن، أو أضفها لاحقاً من صفحة التاجر.
        </p>

        {sections.map((section, sectionIndex) => (
          <div
            key={sectionIndex}
            style={{
              border: '1px solid var(--adm-border, #334155)',
              borderRadius: 8,
              padding: 12,
              marginBottom: 12,
            }}
          >
            <div style={{ display: 'flex', gap: 8, alignItems: 'center', marginBottom: 8 }}>
              <input
                className="adm-input"
                style={{ flex: 1 }}
                placeholder={`اسم القسم ${sectionIndex + 1} (مثال: مشويات، عصائر)`}
                value={section.name}
                onChange={(e) => updateSection(sectionIndex, { name: e.target.value })}
              />
              <button
                type="button"
                className="adm-btn adm-btn-secondary"
                onClick={() =>
                  setSections((prev) => prev.filter((_, i) => i !== sectionIndex))
                }
              >
                حذف القسم
              </button>
            </div>
            {section.items.map((item, itemIndex) => (
              <div
                key={itemIndex}
                style={{ display: 'flex', gap: 8, marginBottom: 8, flexWrap: 'wrap' }}
              >
                <input
                  className="adm-input"
                  style={{ flex: 2, minWidth: 140 }}
                  placeholder="اسم الصنف"
                  value={item.name}
                  onChange={(e) =>
                    updateSection(sectionIndex, {
                      items: section.items.map((it, i) =>
                        i === itemIndex ? { ...it, name: e.target.value } : it,
                      ),
                    })
                  }
                />
                <input
                  className="adm-input"
                  style={{ flex: 1, minWidth: 100 }}
                  dir="ltr"
                  inputMode="numeric"
                  placeholder="السعر د.ع"
                  value={item.price}
                  onChange={(e) =>
                    updateSection(sectionIndex, {
                      items: section.items.map((it, i) =>
                        i === itemIndex ? { ...it, price: e.target.value } : it,
                      ),
                    })
                  }
                />
                <input
                  className="adm-input"
                  style={{ flex: 2, minWidth: 140 }}
                  placeholder="وصف (اختياري)"
                  value={item.description}
                  onChange={(e) =>
                    updateSection(sectionIndex, {
                      items: section.items.map((it, i) =>
                        i === itemIndex ? { ...it, description: e.target.value } : it,
                      ),
                    })
                  }
                />
                <label
                  className="adm-btn adm-btn-secondary"
                  style={{ display: 'flex', alignItems: 'center', gap: 6, cursor: 'pointer' }}
                >
                  صورة
                  <input
                    type="file"
                    accept="image/*"
                    style={{ display: 'none' }}
                    onChange={(e) => {
                      const file = e.target.files?.[0] ?? null;
                      updateSection(sectionIndex, {
                        items: section.items.map((it, i) =>
                          i === itemIndex
                            ? {
                                ...it,
                                imageFile: file,
                                imagePreview: file ? URL.createObjectURL(file) : '',
                              }
                            : it,
                        ),
                      });
                    }}
                  />
                </label>
                {item.imagePreview && (
                  <img
                    src={item.imagePreview}
                    alt=""
                    style={{ width: 40, height: 40, objectFit: 'cover', borderRadius: 6 }}
                  />
                )}
                <button
                  type="button"
                  className="adm-btn adm-btn-secondary"
                  onClick={() =>
                    updateSection(sectionIndex, {
                      items: section.items.filter((_, i) => i !== itemIndex),
                    })
                  }
                >
                  حذف
                </button>
              </div>
            ))}
            <button
              type="button"
              className="adm-btn adm-btn-secondary"
              onClick={() =>
                updateSection(sectionIndex, { items: [...section.items, emptyItem()] })
              }
            >
              + صنف
            </button>
          </div>
        ))}

        <button
          type="button"
          className="adm-btn adm-btn-secondary"
          style={{ marginBottom: 16 }}
          onClick={() =>
            setSections((prev) => [...prev, { name: '', items: [emptyItem()] }])
          }
        >
          + قسم جديد
        </button>

        {error && <p className="adm-error">{error}</p>}
        {success && <p style={{ color: 'var(--adm-success, #22c55e)' }}>{success}</p>}
        <button type="submit" className="adm-btn adm-btn-primary" disabled={loading}>
          تسجيل المطعم
        </button>
      </form>
    </div>
  );
}
