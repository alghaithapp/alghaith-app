import React, { useEffect, useState } from 'react';
import {
  adminAssignTaxiCaptain,
  adminCreateTaxiTrip,
  loadDrivers,
} from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import type { DriverSummary } from '../../../admin-types';

type Props = {
  onClose: () => void;
  onCreated: () => void;
};

export function CreateTaxiRequestModal({ onClose, onCreated }: Props) {
  const token = useAdminToken();
  const [customerPhone, setCustomerPhone] = useState('');
  const [customerName, setCustomerName] = useState('');
  const [pickupAddress, setPickupAddress] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [targetMode, setTargetMode] = useState<'general' | 'specific'>('general');
  const [taxiType, setTaxiType] = useState<'economic' | 'six_seater' | 'starx11'>('economic');
  const [drivers, setDrivers] = useState<DriverSummary[]>([]);
  const [selectedDriver, setSelectedDriver] = useState('');
  const [driversLoading, setDriversLoading] = useState(false);

  useEffect(() => {
    if (!token || targetMode !== 'specific') return;
    let cancelled = false;
    setDriversLoading(true);
    void (async () => {
      try {
        const all = await loadDrivers(token);
        if (cancelled) return;
        const approved = (all as DriverSummary[]).filter(
          (d) =>
            d.isApproved ||
            d.approvalStatus === 'approved' ||
            (d as DriverSummary).accountType === 'driver',
        );
        setDrivers(approved);
      } catch {
        if (!cancelled) setDrivers([]);
      } finally {
        if (!cancelled) setDriversLoading(false);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [token, targetMode]);

  async function submit() {
    if (!token) return;
    setError('');
    if (!customerPhone.trim()) {
      setError('أدخل رقم الزبون.');
      return;
    }
    if (targetMode === 'specific' && !selectedDriver.trim()) {
      setError('اختر سائقاً من القائمة، أو بدّل إلى طلب عام.');
      return;
    }

    setBusy(true);
    try {
      const trip = await adminCreateTaxiTrip(token, {
        customerPhone: customerPhone.trim(),
        customerName: customerName.trim() || undefined,
        pickupAddress: pickupAddress.trim() || undefined,
        tripMode: 'open',
        taxiType: taxiType,
      });
      if (targetMode === 'specific' && selectedDriver.trim() && trip?.id) {
        await adminAssignTaxiCaptain(token, trip.id, {
          driverPhone: selectedDriver.trim(),
        });
      }
      onCreated();
      onClose();
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر إنشاء الطلب');
    } finally {
      setBusy(false);
    }
  }

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        background: 'rgba(0,0,0,0.5)',
        zIndex: 1000,
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        padding: 16,
        overflow: 'auto',
      }}
    >
      <div
        className="adm-card"
        style={{
          maxWidth: 560,
          width: '100%',
          maxHeight: '96vh',
          overflow: 'auto',
        }}
      >
        <div style={{ display: 'flex', alignItems: 'flex-start', justifyContent: 'space-between', gap: 10 }}>
          <div>
            <h2 style={{ marginTop: 0, marginBottom: 6 }}>طلب تكسي باسم زبون</h2>
            <p style={{ margin: '0 0 14px', fontSize: 13, color: 'var(--adm-muted)' }}>
              رحلة مفتوحة باسم الزبون. اكتب موقع الانطلاق إن توفر، وسيتواصل الكابتن مع الزبون لتحديد مكان الالتقاء.
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="إغلاق"
            style={{
              background: 'transparent',
              border: 'none',
              fontSize: 24,
              lineHeight: 1,
              cursor: 'pointer',
              color: 'var(--adm-muted)',
              padding: '4px 8px',
            }}
          >
            ×
          </button>
        </div>

        <div
          className="adm-card"
          style={{
            marginBottom: 12,
            padding: '12px 14px',
            background: 'rgba(20, 91, 102, 0.06)',
            border: '1px solid rgba(20, 91, 102, 0.18)',
          }}
        >
          <div style={{ fontSize: 13, fontWeight: 700, marginBottom: 8 }}>توجيه الطلب</div>
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 8 }}>
            <button
              type="button"
              className={`adm-btn${targetMode === 'general' ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
              onClick={() => setTargetMode('general')}
            >
              طلب عام (للكل)
            </button>
            <button
              type="button"
              className={`adm-btn${targetMode === 'specific' ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
              onClick={() => setTargetMode('specific')}
            >
              اختيار سائق محدد
            </button>
          </div>
          {targetMode === 'specific' ? (
            <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
              <span style={{ fontSize: 12, fontWeight: 700 }}>السائق *</span>
              {driversLoading ? (
                <span style={{ fontSize: 12, color: 'var(--adm-muted)' }}>جاري تحميل السائقين...</span>
              ) : drivers.length === 0 ? (
                <span style={{ fontSize: 12, color: 'var(--adm-muted)' }}>
                  لا يوجد سائقون معتمدون متاحون حالياً.
                </span>
              ) : (
                <select
                  className="adm-input"
                  value={selectedDriver}
                  onChange={(e) => setSelectedDriver(e.target.value)}
                >
                  <option value="">— اختر السائق —</option>
                  {drivers.map((d) => (
                    <option key={d.phone} value={d.phone}>
                      {d.name || d.contactPhone || d.phone} · {d.plate || d.vehicle || 'بدون لوحة'}
                    </option>
                  ))}
                </select>
              )}
            </label>
          ) : (
            <p style={{ margin: 0, fontSize: 12, color: 'var(--adm-muted)' }}>
              سيبث الطلب لجميع الكباتن المتاحين، وأول من يقبل يتولى الرحلة.
            </p>
          )}
        </div>

        <div
          style={{
            display: 'grid',
            gridTemplateColumns: '1fr 1fr',
            gap: 10,
            marginBottom: 12,
          }}
        >
          <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ fontSize: 12, fontWeight: 700 }}>رقم الزبون *</span>
            <input
              className="adm-input"
              dir="ltr"
              placeholder="07XXXXXXXXX"
              value={customerPhone}
              onChange={(e) => setCustomerPhone(e.target.value)}
            />
          </label>
          <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ fontSize: 12, fontWeight: 700 }}>نوع التكسي</span>
            <select
              className="adm-input"
              value={taxiType}
              onChange={(e) => setTaxiType(e.target.value as 'economic' | 'six_seater' | 'starx11')}
            >
              <option value="economic">اقتصادي (تكسي)</option>
              <option value="six_seater">سيارة 6 مقعد</option>
              <option value="starx11">سيارة 11 راكب</option>
            </select>
          </label>
          <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ fontSize: 12, fontWeight: 700 }}>اسم الزبون (اختياري)</span>
            <input
              className="adm-input"
              placeholder="الاسم"
              value={customerName}
              onChange={(e) => setCustomerName(e.target.value)}
            />
          </label>
          <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ fontSize: 12, fontWeight: 700 }}>وصف الانطلاق (اختياري)</span>
            <input
              className="adm-input"
              placeholder="مثال: قرب جامع النور"
              value={pickupAddress}
              onChange={(e) => setPickupAddress(e.target.value)}
            />
          </label>
        </div>

        <div
          className="adm-card"
          style={{
            marginBottom: 12,
            padding: '12px 14px',
            background: 'rgba(20, 91, 102, 0.06)',
            border: '1px solid rgba(20, 91, 102, 0.18)',
          }}
        >
          <div style={{ fontSize: 13, fontWeight: 700, marginBottom: 4 }}>رحلة مفتوحة · عداد</div>
          <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>
            بدون وجهة أو إحداثيات مسبقة. الأجرة تبدأ بعد ضغط الكابتن «صعد زبون».
          </div>
        </div>

        {error ? (
          <div className="adm-alert adm-alert-error" style={{ marginBottom: 12 }}>
            {error}
          </div>
        ) : null}

        <div style={{ display: 'flex', gap: 10, justifyContent: 'flex-end' }}>
          <button type="button" className="adm-btn adm-btn-secondary" onClick={onClose} disabled={busy}>
            إلغاء
          </button>
          <button type="button" className="adm-btn" onClick={() => void submit()} disabled={busy}>
            {busy ? 'جاري الإنشاء…' : 'إنشاء رحلة مفتوحة'}
          </button>
        </div>
      </div>
    </div>
  );
}
