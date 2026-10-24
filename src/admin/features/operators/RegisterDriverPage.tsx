import React, { useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { LoaderCircle, Upload, X } from 'lucide-react';
import { preRegisterDriver, uploadOperatorDocumentImage } from '../../../admin-api';
import type { OperatorDocumentKey } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { operatorDocumentDefs } from './operatorUtils';

const DOC_DEFS = operatorDocumentDefs('driver');
const MAX_SIZE = 5 * 1024 * 1024;

export function RegisterDriverPage() {
  const token = useAdminToken();
  const navigate = useNavigate();
  const [driverPhone, setDriverPhone] = useState('');
  const [fullName, setFullName] = useState('');
  const [taxiType, setTaxiType] = useState<'economic' | 'six_seater' | 'starx11'>('economic');
  const [note, setNote] = useState('');
  const [documents, setDocuments] = useState<Partial<Record<OperatorDocumentKey, string>>>({});
  const [docBusy, setDocBusy] = useState<OperatorDocumentKey | null>(null);
  const [docError, setDocError] = useState('');
  const docInputs = useRef<Record<string, HTMLInputElement | null>>({});
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');

  const uploadDoc = async (key: OperatorDocumentKey, file: File) => {
    const phone = driverPhone.trim();
    if (!phone) {
      setDocError('أدخل رقم هاتف السائق أولاً قبل رفع المستندات.');
      return;
    }
    if (file.size > MAX_SIZE) {
      setDocError('الحد الأقصى لحجم الصورة 5 ميغابايت');
      return;
    }
    setDocBusy(key);
    setDocError('');
    try {
      const url = await uploadOperatorDocumentImage(token, file, 'driver', phone);
      setDocuments((current) => ({ ...current, [key]: url }));
    } catch (e: unknown) {
      setDocError(e instanceof Error ? e.message : 'فشل رفع المستند');
    } finally {
      setDocBusy(null);
    }
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoading(true);
    setError('');
    try {
      const docs = Object.fromEntries(
        Object.entries(documents).filter(([, url]) => String(url || '').trim()),
      ) as Partial<Record<OperatorDocumentKey, string>>;
      const result = await preRegisterDriver(token, {
        driverPhone: driverPhone.trim(),
        fullName: fullName.trim(),
        taxiType,
        note: note.trim() || undefined,
        documents: Object.keys(docs).length > 0 ? docs : undefined,
      });
      navigate(`/admin/drivers/${encodeURIComponent(result.phone)}`);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل التسجيل');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div>
      <div className="adm-page-header">
        <h1>تسجيل سائق تكسي</h1>
        <button type="button" className="adm-btn adm-btn-secondary" onClick={() => navigate('/admin/drivers')}>
          رجوع
        </button>
      </div>
      <form className="adm-card" style={{ maxWidth: 720 }} onSubmit={submit}>
        <p style={{ marginTop: 0, color: 'var(--adm-muted)', lineHeight: 1.7 }}>
          يُنشأ حساب السائق ويُرسل له إشعار لإكمال المستندات من التطبيق. اختر نوع المركبة
          ليصلته فقط طلبات هذا النوع (اقتصادي، سيارة 6 مقعد، أو سيارة 11 راكب).
        </p>
        <div className="adm-field">
          <label className="adm-label">رقم هاتف السائق *</label>
          <input
            className="adm-input"
            dir="ltr"
            required
            value={driverPhone}
            onChange={(e) => setDriverPhone(e.target.value)}
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">الاسم الثلاثي *</label>
          <input
            className="adm-input"
            required
            value={fullName}
            onChange={(e) => setFullName(e.target.value)}
          />
        </div>
        <div className="adm-field">
          <label className="adm-label">نوع المركبة *</label>
          <select
            className="adm-input"
            value={taxiType}
            onChange={(e) => setTaxiType(e.target.value as 'economic' | 'six_seater' | 'starx11')}
          >
            <option value="economic">تكسي اقتصادي</option>
            <option value="six_seater">سيارة 6 مقعد</option>
            <option value="starx11">سيارة 11 راكب</option>
          </select>
        </div>
        <div className="adm-field">
          <label className="adm-label">ملاحظة داخلية</label>
          <textarea className="adm-textarea" rows={2} value={note} onChange={(e) => setNote(e.target.value)} />
        </div>

        <div className="adm-field">
          <label className="adm-label">المستندات المطلوبة (اختياري — يمكن إكمالها لاحقاً)</label>
          <p style={{ margin: '0 0 8px', fontSize: 12, color: 'var(--adm-muted)' }}>
            ارفع ما يتوفر لديك الآن — تُحفظ الصور على رقم الهاتف المدخل أعلاه.
          </p>
          <div className="adm-media-grid">
            {DOC_DEFS.map((def) => {
              const url = documents[def.key];
              return (
                <figure key={def.key} className="adm-media-card">
                  {url ? (
                    <img src={url} alt={def.label} className="adm-media-preview" />
                  ) : (
                    <div
                      className="adm-media-preview"
                      style={{
                        display: 'flex',
                        alignItems: 'center',
                        justifyContent: 'center',
                        color: 'var(--adm-muted)',
                        border: '1px dashed var(--adm-border)',
                        borderRadius: 8,
                        minHeight: 120,
                      }}
                    >
                      {docBusy === def.key ? <LoaderCircle size={22} className="spin" /> : 'لا صورة'}
                    </div>
                  )}
                  <figcaption>{def.label}</figcaption>
                  <div style={{ display: 'flex', gap: 6, marginTop: 6 }}>
                    <input
                      ref={(el) => {
                        docInputs.current[def.key] = el;
                      }}
                      type="file"
                      accept="image/*"
                      hidden
                      onChange={(e) => {
                        const file = e.target.files?.[0];
                        if (file) void uploadDoc(def.key, file);
                        e.target.value = '';
                      }}
                    />
                    <button
                      type="button"
                      className="adm-btn adm-btn-xs adm-btn-secondary"
                      disabled={docBusy !== null}
                      onClick={() => docInputs.current[def.key]?.click()}
                    >
                      <Upload size={11} /> {url ? 'استبدال' : 'رفع'}
                    </button>
                    {url ? (
                      <button
                        type="button"
                        className="adm-btn adm-btn-xs adm-btn-danger"
                        disabled={docBusy !== null}
                        onClick={() =>
                          setDocuments((current) => {
                            const next = { ...current };
                            delete next[def.key];
                            return next;
                          })
                        }
                      >
                        <X size={11} /> إزالة
                      </button>
                    ) : null}
                  </div>
                </figure>
              );
            })}
          </div>
          {docError ? <p className="adm-error">{docError}</p> : null}
        </div>

        {error ? <p className="adm-error">{error}</p> : null}
        <button type="submit" className="adm-btn adm-btn-primary" disabled={loading || docBusy !== null}>
          {loading ? 'جاري التسجيل...' : 'تسجيل السائق'}
        </button>
      </form>
    </div>
  );
}
