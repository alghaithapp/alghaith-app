import React, { useEffect, useMemo, useState } from 'react';
import {
  MapContainer,
  Marker,
  Polyline,
  TileLayer,
  useMap,
  useMapEvents,
} from 'react-leaflet';
import L from 'leaflet';
import { adminCreateTaxiTrip, estimateTaxiFare, fetchDrivingRoute } from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import { formatAdminMoney } from '../../utils/formatNumbers';
import 'leaflet/dist/leaflet.css';

const DEFAULT_CENTER: [number, number] = [32.925, 44.78];
const DEFAULT_ZOOM = 13;
const MIN_TRIP_DISTANCE_KM = 0.1;

type Point = { lat: number; lng: number };
type TripMode = 'open' | 'normal';
type PickMode = 'pickup' | 'dropoff';

type Props = {
  onClose: () => void;
  onCreated: () => void;
};

function haversineKm(a: Point, b: Point): number {
  const R = 6371;
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const dLat = toRad(b.lat - a.lat);
  const dLng = toRad(b.lng - a.lng);
  const x =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(a.lat)) * Math.cos(toRad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(x), Math.sqrt(1 - x));
}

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

function MapClickCapture({
  onPick,
}: {
  onPick: (point: Point) => void;
}) {
  useMapEvents({
    click(e) {
      onPick({ lat: e.latlng.lat, lng: e.latlng.lng });
    },
  });
  return null;
}

function FitPoints({
  points,
  fitKey,
}: {
  points: Array<[number, number]>;
  fitKey: string;
}) {
  const map = useMap();
  useEffect(() => {
    if (!points.length) return;
    if (points.length === 1) {
      map.setView(points[0], 15, { animate: true });
      return;
    }
    const bounds = L.latLngBounds(points);
    map.fitBounds(bounds.pad(0.18), { animate: true, maxZoom: 15 });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [map, fitKey]);
  return null;
}

/**
 * إنشاء طلب تكسي باسم زبون من الأدمن:
 * - رحلة مفتوحة (عداد)
 * - رحلة عادية (انطلاق + وصول + أجرة تقديرية)
 */
export function CreateTaxiRequestModal({ onClose, onCreated }: Props) {
  const token = useAdminToken();
  const [tripMode, setTripMode] = useState<TripMode>('open');
  const [customerPhone, setCustomerPhone] = useState('');
  const [customerName, setCustomerName] = useState('');
  const [pickupAddress, setPickupAddress] = useState('');
  const [dropoffAddress, setDropoffAddress] = useState('');
  const [pickup, setPickup] = useState<Point | null>(null);
  const [dropoff, setDropoff] = useState<Point | null>(null);
  const [pickMode, setPickMode] = useState<PickMode>('pickup');
  const [taxiType, setTaxiType] = useState<'economic' | 'starx11'>('economic');
  const [tripType, setTripType] = useState<'one_way' | 'round_trip'>('one_way');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [routeLoading, setRouteLoading] = useState(false);
  const [routePoints, setRoutePoints] = useState<Array<[number, number]>>([]);
  const [roadDistanceKm, setRoadDistanceKm] = useState(0);
  const [estimatedFare, setEstimatedFare] = useState(0);
  const [fareLoading, setFareLoading] = useState(false);
  const [interGovernorate, setInterGovernorate] = useState(false);

  const isOpen = tripMode === 'open';
  const pickupIcon = useMemo(() => makePointIcon('ن', '#145b66'), []);
  const dropoffIcon = useMemo(() => makePointIcon('و', '#F5A01D'), []);

  const straightKm = useMemo(() => {
    if (!pickup || !dropoff) return 0;
    return Math.round(haversineKm(pickup, dropoff) * 10) / 10;
  }, [pickup, dropoff]);

  const distanceKm = roadDistanceKm > 0 ? roadDistanceKm : straightKm;

  const fitKey = useMemo(() => {
    if (isOpen) {
      return pickup ? `${pickup.lat},${pickup.lng}` : '';
    }
    if (!pickup || !dropoff) return pickup ? `${pickup.lat},${pickup.lng}` : '';
    return `${pickup.lat},${pickup.lng}|${dropoff.lat},${dropoff.lng}|${routePoints.length}`;
  }, [isOpen, pickup, dropoff, routePoints.length]);

  useEffect(() => {
    if (isOpen) {
      setDropoff(null);
      setRoutePoints([]);
      setRoadDistanceKm(0);
      setEstimatedFare(0);
      setInterGovernorate(false);
      setPickMode('pickup');
    }
  }, [isOpen]);

  useEffect(() => {
    if (isOpen || !token || !pickup || !dropoff) {
      setRoutePoints([]);
      setRoadDistanceKm(0);
      return;
    }

    let cancelled = false;
    setRouteLoading(true);
    void (async () => {
      try {
        const route = await fetchDrivingRoute({
          pickupLat: pickup.lat,
          pickupLng: pickup.lng,
          dropoffLat: dropoff.lat,
          dropoffLng: dropoff.lng,
          token,
        });
        if (cancelled) return;
        const pts = (route.points || []).map(
          (p) => [p.latitude, p.longitude] as [number, number],
        );
        setRoutePoints(pts);
        setRoadDistanceKm(Math.round((route.distanceKm || 0) * 10) / 10);
      } catch {
        if (!cancelled) {
          setRoutePoints([]);
          setRoadDistanceKm(0);
        }
      } finally {
        if (!cancelled) setRouteLoading(false);
      }
    })();

    return () => {
      cancelled = true;
    };
  }, [isOpen, pickup, dropoff, token]);

  useEffect(() => {
    if (isOpen || !token || !pickup || !dropoff || distanceKm <= 0) {
      setEstimatedFare(0);
      setInterGovernorate(false);
      return;
    }
    if (routeLoading) return;

    let cancelled = false;
    setFareLoading(true);
    void (async () => {
      try {
        const result = await estimateTaxiFare(token, {
          distanceKm,
          taxiType,
          tripType,
          pickupLat: pickup.lat,
          pickupLng: pickup.lng,
          dropoffLat: dropoff.lat,
          dropoffLng: dropoff.lng,
          pickupAddress: pickupAddress.trim() || undefined,
          dropoffAddress: dropoffAddress.trim() || undefined,
        });
        if (cancelled) return;
        setEstimatedFare(result.fare);
        setInterGovernorate(result.interGovernorate);
      } catch {
        if (!cancelled) {
          setEstimatedFare(0);
          setInterGovernorate(false);
        }
      } finally {
        if (!cancelled) setFareLoading(false);
      }
    })();

    return () => {
      cancelled = true;
    };
  }, [
    isOpen,
    token,
    pickup,
    dropoff,
    distanceKm,
    taxiType,
    tripType,
    pickupAddress,
    dropoffAddress,
    routeLoading,
  ]);

  function handlePick(point: Point) {
    if (isOpen || pickMode === 'pickup') {
      setPickup(point);
      if (!isOpen) setPickMode('dropoff');
      return;
    }
    setDropoff(point);
  }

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

    if (isOpen) {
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
      return;
    }

    if (!dropoff) {
      setError('حدد نقطة الوصول على الخريطة.');
      return;
    }
    const straight = haversineKm(pickup, dropoff);
    if (!Number.isFinite(straight) || straight <= 0) {
      setError('نقطة الوصول مطابقة لنقطة الانطلاق أو المسافة صفر. حدّد وجهة مختلفة.');
      return;
    }
    if (straight < MIN_TRIP_DISTANCE_KM || distanceKm < MIN_TRIP_DISTANCE_KM) {
      setError('المسافة قصيرة جداً (أقل من 100 متر). حدّد نقطة وصول أبعد.');
      return;
    }

    setBusy(true);
    try {
      await adminCreateTaxiTrip(token, {
        customerPhone: customerPhone.trim(),
        customerName: customerName.trim() || undefined,
        pickupAddress: pickupAddress.trim() || undefined,
        dropoffAddress: dropoffAddress.trim() || undefined,
        pickupLat: pickup.lat,
        pickupLng: pickup.lng,
        dropoffLat: dropoff.lat,
        dropoffLng: dropoff.lng,
        distanceKm,
        confirmedFare: estimatedFare > 0 ? estimatedFare : undefined,
        taxiType,
        tripType,
        tripMode: 'normal',
      });
      onCreated();
      onClose();
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر إنشاء الطلب');
    } finally {
      setBusy(false);
    }
  }

  const mapFitPoints: Array<[number, number]> =
    !isOpen && routePoints.length >= 2
      ? routePoints
      : [
          ...(pickup ? ([[pickup.lat, pickup.lng]] as Array<[number, number]>) : []),
          ...(!isOpen && dropoff
            ? ([[dropoff.lat, dropoff.lng]] as Array<[number, number]>)
            : []),
        ];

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
          maxWidth: 720,
          width: '100%',
          maxHeight: '92vh',
          overflow: 'auto',
        }}
        onClick={(e) => e.stopPropagation()}
      >
        <h2 style={{ marginTop: 0, marginBottom: 6 }}>طلب تكسي باسم زبون</h2>
        <p style={{ margin: '0 0 14px', fontSize: 13, color: 'var(--adm-muted)' }}>
          يُنشأ الطلب برقم الزبون ويظهر للكباتن كطلب عادي من حسابه.
        </p>

        <div style={{ display: 'flex', gap: 8, marginBottom: 14, flexWrap: 'wrap' }}>
          <button
            type="button"
            className={`adm-btn${isOpen ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
            onClick={() => setTripMode('open')}
          >
            رحلة مفتوحة (عداد)
          </button>
          <button
            type="button"
            className={`adm-btn${!isOpen ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
            onClick={() => setTripMode('normal')}
          >
            رحلة عادية (انطلاق + وصول)
          </button>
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
          {!isOpen ? (
            <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
              <span style={{ fontSize: 12, fontWeight: 700 }}>وصف الوصول (اختياري)</span>
              <input
                className="adm-input"
                placeholder="مثال: المستشفى"
                value={dropoffAddress}
                onChange={(e) => setDropoffAddress(e.target.value)}
              />
            </label>
          ) : (
            <div />
          )}
          {!isOpen ? (
            <>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
                <span style={{ fontSize: 12, fontWeight: 700 }}>نوع المركبة</span>
                <select
                  className="adm-input"
                  value={taxiType}
                  onChange={(e) => setTaxiType(e.target.value as typeof taxiType)}
                >
                  <option value="economic">تكسي اقتصادي</option>
                  <option value="starx11">سيارة 11 راكب ستاركس</option>
                </select>
              </label>
              <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
                <span style={{ fontSize: 12, fontWeight: 700 }}>نوع الرحلة</span>
                <select
                  className="adm-input"
                  value={tripType}
                  onChange={(e) => setTripType(e.target.value as typeof tripType)}
                >
                  <option value="one_way">ذهاب فقط</option>
                  <option value="round_trip">ذهاب وعودة</option>
                </select>
              </label>
            </>
          ) : null}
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
          {isOpen ? (
            <>
              <div style={{ fontSize: 13, fontWeight: 700, marginBottom: 4 }}>رحلة مفتوحة · عداد</div>
              <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>
                بدون وجهة مسبقة. الأجرة تبدأ بعد ضغط الكابتن «صعد زبون».
              </div>
            </>
          ) : (
            <>
              <div style={{ fontSize: 13, fontWeight: 700, marginBottom: 4 }}>رحلة عادية</div>
              <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>
                حدد الانطلاق والوصول على الخريطة. تُحسب الأجرة التقديرية مثل التطبيق.
              </div>
              {(pickup && dropoff && distanceKm > 0) || fareLoading ? (
                <div style={{ marginTop: 10 }}>
                  <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>
                    الأجرة التقديرية
                    {interGovernorate ? ' · تسعير مسافة طويلة' : ''}
                    {routeLoading
                      ? ' · جاري حساب المسار…'
                      : distanceKm > 0
                        ? ` · ${distanceKm} كم`
                        : ''}
                  </div>
                  <div style={{ fontSize: 22, fontWeight: 900, color: '#145b66' }}>
                    {fareLoading
                      ? 'جاري الحساب…'
                      : estimatedFare > 0
                        ? formatAdminMoney(estimatedFare)
                        : '—'}
                  </div>
                </div>
              ) : null}
            </>
          )}
        </div>

        {!isOpen ? (
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 8 }}>
            <button
              type="button"
              className={`adm-btn${pickMode === 'pickup' ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
              onClick={() => setPickMode('pickup')}
            >
              تحديد الانطلاق
            </button>
            <button
              type="button"
              className={`adm-btn${pickMode === 'dropoff' ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
              onClick={() => setPickMode('dropoff')}
            >
              تحديد الوصول
            </button>
          </div>
        ) : null}

        <p style={{ margin: '0 0 8px', fontSize: 12, color: 'var(--adm-muted)' }}>
          {isOpen
            ? 'انقر على الخريطة لتحديد نقطة الانطلاق'
            : `انقر على الخريطة · الوضع: ${pickMode === 'pickup' ? 'انطلاق' : 'وصول'}`}
          {pickup ? ` · انطلاق: ${pickup.lat.toFixed(5)}, ${pickup.lng.toFixed(5)}` : ''}
          {!isOpen && dropoff
            ? ` · وصول: ${dropoff.lat.toFixed(5)}, ${dropoff.lng.toFixed(5)}`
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
            <MapClickCapture onPick={handlePick} />
            <FitPoints points={mapFitPoints} fitKey={fitKey} />
            {!isOpen && routePoints.length >= 2 ? (
              <Polyline positions={routePoints} pathOptions={{ color: '#145b66', weight: 4 }} />
            ) : null}
            {pickup ? <Marker position={[pickup.lat, pickup.lng]} icon={pickupIcon} /> : null}
            {!isOpen && dropoff ? (
              <Marker position={[dropoff.lat, dropoff.lng]} icon={dropoffIcon} />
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
            {busy
              ? 'جاري الإنشاء…'
              : isOpen
                ? 'إنشاء رحلة مفتوحة'
                : 'إنشاء رحلة عادية'}
          </button>
        </div>
      </div>
    </div>
  );
}
