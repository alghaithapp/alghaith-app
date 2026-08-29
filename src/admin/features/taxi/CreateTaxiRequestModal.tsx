import React, { useEffect, useMemo, useState } from 'react';
import {
  MapContainer,
  Marker,
  TileLayer,
  useMap,
  useMapEvents,
} from 'react-leaflet';
import L from 'leaflet';
import { adminCreateTaxiTrip } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import 'leaflet/dist/leaflet.css';

const DEFAULT_CENTER: [number, number] = [32.925, 44.78];
const DEFAULT_ZOOM = 13;

type Point = { lat: number; lng: number };

type Props = {
  onClose: () => void;
  onCreated: () => void;
};

function makePointIcon(label: string, color: string) {
  return L.divIcon({
    className: 'adm-taxi-create-marker',
    html: `<div style="
      width:30px;height:30px;border-radius:50%;
      background:${color};color:#fff;font-weight:800;font-size:13px;
      display:flex;align-items:center;justify-content:center;
      box-shadow:0 1px 5px rgba(0,0,0,0.35);border:2px solid #fff;
      font-family:Cairo,sans-serif;
    ">${label}</div>`,
    iconSize: [30, 30],
    iconAnchor: [15, 15],
  });
}

function MapClickCapture({ onPick }: { onPick: (point: Point) => void }) {
  useMapEvents({
    click(e) {
      onPick({ lat: e.latlng.lat, lng: e.latlng.lng });
    },
  });
  return null;
}

function FitPickup({ point }: { point: Point | null }) {
  const map = useMap();
  useEffect(() => {
    if (!point) return;
    map.setView([point.lat, point.lng], 15, { animate: true });
  }, [map, point]);
  return null;
}

/**
 * إنشاء طلب تكسي تلفوني من الأدمن = رحلة مفتوحة فقط.
 * العداد يبدأ عندما يضغط الكابتن «صعد زبون».
 */
export function CreateTaxiRequestModal({ onClose, onCreated }: Props) {
  const token = useAdminToken();
  const [customerPhone, setCustomerPhone] = useState('');
  const [customerName, setCustomerName] = useState('');
  const [pickupAddress, setPickupAddress] = useState('');
  const [pickup, setPickup] = useState<Point | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  const pickupIcon = useMemo(() => makePointIcon('ن', '#145b66'), []);

  async function submit() {
    if (!token) return;
    setError('');
    if (!customerPhone.trim()) {
      setError('أدخل رقم الزبون.');
      return;
    }
    if (!pickup) {
      setError('حدد نقطة الانطلاق على الخريطة.');
      return;
    }
    setBusy(true);
    try {
      await adminCreateTaxiTrip(token, {
        customerPhone: customerPhone.trim(),
        customerName: customerName.trim() || undefined,
        pickupAddress: pickupAddress.trim() || undefined,
        pickupLat: pickup.lat,
        pickupLng: pickup.lng,
        tripMode: 'open',
        taxiType: 'economic',
      });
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
      }}
      onClick={onClose}
    >
      <div
        className="adm-card"
        style={{
          maxWidth: 640,
          width: '100%',
          maxHeight: '92vh',
          overflow: 'auto',
        }}
        onClick={(e) => e.stopPropagation()}
      >
        <h2 style={{ marginTop: 0, marginBottom: 6 }}>تكسي تلفوني — رحلة مفتوحة</h2>
        <p style={{ margin: '0 0 14px', fontSize: 13, color: 'var(--adm-muted)' }}>
          يُنشأ الطلب برقم الزبون كرحلة مفتوحة (عداد). الأجرة تبدأ فقط بعد أن يضغط الكابتن
          «صعد زبون» عند ركوب الزبون.
        </p>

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
            <span style={{ fontSize: 12, fontWeight: 700 }}>اسم الزبون (اختياري)</span>
            <input
              className="adm-input"
              placeholder="الاسم"
              value={customerName}
              onChange={(e) => setCustomerName(e.target.value)}
            />
          </label>
          <label
            style={{
              display: 'flex',
              flexDirection: 'column',
              gap: 4,
              gridColumn: '1 / -1',
            }}
          >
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
            بدون وجهة مسبقة وبدون أجرة ثابتة. حدد موقع انطلاق تقريبي للكابتن، ثم أنشئ الطلب.
          </div>
        </div>

        <p style={{ margin: '0 0 8px', fontSize: 12, color: 'var(--adm-muted)' }}>
          انقر على الخريطة لتحديد نقطة الانطلاق
          {pickup
            ? ` · محدد: ${pickup.lat.toFixed(5)}, ${pickup.lng.toFixed(5)}`
            : ''}
        </p>

        <div
          style={{
            height: 320,
            borderRadius: 12,
            overflow: 'hidden',
            marginBottom: 14,
            border: '1px solid var(--adm-border)',
          }}
        >
          <MapContainer
            center={DEFAULT_CENTER}
            zoom={DEFAULT_ZOOM}
            style={{ height: '100%', width: '100%' }}
            scrollWheelZoom
          >
            <TileLayer
              attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OSM</a>'
              url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
            />
            <MapClickCapture onPick={setPickup} />
            <FitPickup point={pickup} />
            {pickup ? (
              <Marker position={[pickup.lat, pickup.lng]} icon={pickupIcon} />
            ) : null}
          </MapContainer>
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
