import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { MapContainer, Marker, Polyline, TileLayer, useMap, useMapEvents } from 'react-leaflet';
import L from 'leaflet';
import 'leaflet/dist/leaflet.css';
import {
  adminAssignTaxiCaptain,
  adminCreateTaxiTrip,
  estimateTaxiFaresMulti,
  fetchDrivingRoute,
  loadDrivers,
  loadMapDefaults,
  loadTaxiPlaces,
  loadTaxiStopWaitOptions,
  reverseGeocodePoint,
  type DrivingRoutePoint,
  type TaxiStopWaitOption,
  type TaxiStopWaitOptionsConfig,
} from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import type { DriverSummary, TaxiSavedPlace } from '../../../admin-types';
import { SavedPlaceInput } from './SavedPlaceInput';

type Props = {
  onClose: () => void;
  onCreated: () => void;
};

type TripMode = 'route' | 'open';
type PickTarget = 'pickup' | 'dropoff';

type MapPoint = { lat: number; lng: number; address: string };

const TAXI_TYPES: Array<{ value: 'economic' | 'six_seater' | 'starx11'; label: string }> = [
  { value: 'economic', label: 'اقتصادي (تكسي)' },
  { value: 'six_seater', label: 'سيارة 6 مقعد' },
  { value: 'starx11', label: 'سيارة 11 راكب' },
];

const DEFAULT_CENTER: [number, number] = [32.9256, 44.7766];
const DEFAULT_ZOOM = 12;
const MIN_TRIP_KM = 0.1;
const MAX_STOPS_FALLBACK = 3;

function haversineKm(a: MapPoint, b: MapPoint) {
  const R = 6371;
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const dLat = toRad(b.lat - a.lat);
  const dLng = toRad(b.lng - a.lng);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(a.lat)) * Math.cos(toRad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
}

function pointIcon(label: string, color: string) {
  return L.divIcon({
    className: 'adm-fleet-marker',
    html: `<div style="
      width:30px;height:30px;border-radius:50%;
      background:${color};color:#fff;font-weight:800;font-size:13px;
      display:flex;align-items:center;justify-content:center;
      box-shadow:0 1px 6px rgba(0,0,0,0.35);border:2px solid #fff;
      font-family:Cairo,sans-serif;
    ">${label}</div>`,
    iconSize: [30, 30],
    iconAnchor: [15, 15],
  });
}

const PICKUP_ICON = pointIcon('1', '#145b66');
const DROPOFF_ICON = pointIcon('2', '#b3261e');

function MapClickCatcher({ onPick }: { onPick: (lat: number, lng: number) => void }) {
  useMapEvents({
    click(event) {
      onPick(event.latlng.lat, event.latlng.lng);
    },
  });
  return null;
}

/** يُظهر النقاط المختارة من القائمة — نقر الخريطة لا يحرّكها. */
function MapFocus({ points, trigger }: { points: MapPoint[]; trigger: number }) {
  const map = useMap();
  useEffect(() => {
    if (trigger === 0 || points.length === 0) return;
    if (points.length === 1) {
      map.setView([points[0].lat, points[0].lng], Math.max(map.getZoom(), 15));
      return;
    }
    map.fitBounds(
      points.map((point) => [point.lat, point.lng] as [number, number]),
      { padding: [40, 40], maxZoom: 16 },
    );
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [trigger]);
  return null;
}

function readNumber(value: unknown, fallback: number) {
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

export function CreateTaxiRequestModal({ onClose, onCreated }: Props) {
  const token = useAdminToken();

  const [mode, setMode] = useState<TripMode>('route');
  const [customerPhone, setCustomerPhone] = useState('');
  const [customerName, setCustomerName] = useState('');
  const [taxiType, setTaxiType] = useState<'economic' | 'six_seater' | 'starx11'>('economic');
  const [pickup, setPickup] = useState<MapPoint | null>(null);
  const [dropoff, setDropoff] = useState<MapPoint | null>(null);
  const [pickTarget, setPickTarget] = useState<PickTarget>('pickup');
  const [withStop, setWithStop] = useState(false);
  const [stopMinutes, setStopMinutes] = useState<number | null>(null);

  const [center, setCenter] = useState<[number, number]>(DEFAULT_CENTER);
  const [zoom, setZoom] = useState(DEFAULT_ZOOM);
  const [routePoints, setRoutePoints] = useState<DrivingRoutePoint[]>([]);
  const [distanceKm, setDistanceKm] = useState(0);
  const [distanceLoading, setDistanceLoading] = useState(false);
  const [fares, setFares] = useState<Record<string, number>>({});
  const [stopConfig, setStopConfig] = useState<TaxiStopWaitOptionsConfig | null>(null);
  const [geoLoading, setGeoLoading] = useState(false);
  const [places, setPlaces] = useState<TaxiSavedPlace[]>([]);
  const [placesLoading, setPlacesLoading] = useState(false);
  const [placesError, setPlacesError] = useState('');
  const [focusTrigger, setFocusTrigger] = useState(0);
  /** يُبطل جلب اسم مكان قديم إذا تغيّرت النقطة قبل وصوله. */
  const pointVersion = useRef<Record<PickTarget, number>>({ pickup: 0, dropoff: 0 });

  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [targetMode, setTargetMode] = useState<'general' | 'specific'>('general');
  const [drivers, setDrivers] = useState<DriverSummary[]>([]);
  const [selectedDriver, setSelectedDriver] = useState('');
  const [driversLoading, setDriversLoading] = useState(false);

  // ── إعدادات: مركز الخريطة + جدول مدد التوقف ──────────────────────
  useEffect(() => {
    if (!token) return;
    let cancelled = false;
    void (async () => {
      try {
        const cfg = await loadMapDefaults(token);
        if (cancelled || !cfg) return;
        setCenter([
          readNumber(cfg.centerLat, DEFAULT_CENTER[0]),
          readNumber(cfg.centerLng, DEFAULT_CENTER[1]),
        ]);
        setZoom(readNumber(cfg.defaultZoom, DEFAULT_ZOOM));
      } catch {
        /* نبقى على المركز الافتراضي */
      }
    })();
    void (async () => {
      try {
        const cfg = await loadTaxiStopWaitOptions(token);
        if (!cancelled) setStopConfig(cfg);
      } catch {
        if (!cancelled) setStopConfig(null);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [token]);

  // ── الأماكن المحفوظة للبحث بالكتابة ─────────────────────────────
  useEffect(() => {
    if (!token) return;
    let cancelled = false;
    setPlacesLoading(true);
    setPlacesError('');
    void (async () => {
      try {
        const result = await loadTaxiPlaces(token);
        if (cancelled) return;
        setPlaces(
          result.places.filter(
            (place) =>
              place.enabled !== false &&
              Number.isFinite(place.latitude) &&
              Number.isFinite(place.longitude),
          ),
        );
      } catch {
        if (!cancelled) setPlacesError('تعذّر تحميل الأماكن المحفوظة — حدّد النقطة على الخريطة.');
      } finally {
        if (!cancelled) setPlacesLoading(false);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [token]);

  // ── قائمة السائقين عند اختيار سائق محدد ─────────────────────────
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

  // ── المسافة على الطرق (نفس مسار التطبيق: Mapbox) ────────────────
  useEffect(() => {
    if (mode !== 'route' || !pickup || !dropoff) {
      setRoutePoints([]);
      setDistanceKm(0);
      return;
    }
    let cancelled = false;
    const timer = window.setTimeout(() => {
      setDistanceLoading(true);
      void (async () => {
        try {
          if (token) {
            const route = await fetchDrivingRoute({
              pickupLat: pickup.lat,
              pickupLng: pickup.lng,
              dropoffLat: dropoff.lat,
              dropoffLng: dropoff.lng,
              token,
            });
            if (cancelled) return;
            if (route.distanceKm > 0) {
              setRoutePoints(route.points || []);
              setDistanceKm(route.distanceKm);
              return;
            }
          }
          if (cancelled) return;
          setRoutePoints([]);
          setDistanceKm(haversineKm(pickup, dropoff));
        } catch {
          if (!cancelled) {
            setRoutePoints([]);
            setDistanceKm(haversineKm(pickup, dropoff));
          }
        } finally {
          if (!cancelled) setDistanceLoading(false);
        }
      })();
    }, 350);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [mode, pickup, dropoff, token]);

  // ── تقدير الأجرة لكل الأنواع من الخادم ──────────────────────────
  useEffect(() => {
    if (mode !== 'route' || !token || distanceKm < MIN_TRIP_KM) {
      setFares({});
      return;
    }
    let cancelled = false;
    void (async () => {
      try {
        const result = await estimateTaxiFaresMulti(token, {
          distanceKm,
          taxiTypes: TAXI_TYPES.map((t) => t.value),
          pickupLat: pickup?.lat,
          pickupLng: pickup?.lng,
          dropoffLat: dropoff?.lat,
          dropoffLng: dropoff?.lng,
          pickupAddress: pickup?.address,
          dropoffAddress: dropoff?.address,
        });
        if (!cancelled) setFares(result.fares);
      } catch {
        if (!cancelled) setFares({});
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [mode, token, distanceKm, pickup, dropoff]);

  // ── خيارات مدة التوقف حسب المسافة (مدينة ↔ رحلة طويلة) ─────────
  const stopOptions: TaxiStopWaitOption[] = useMemo(() => {
    if (!stopConfig) return [];
    const longTrip = distanceKm >= readNumber(stopConfig.longTripWaitMinKm, 20);
    return (longTrip ? stopConfig.longTripOptions : stopConfig.cityOptions) || [];
  }, [stopConfig, distanceKm]);

  useEffect(() => {
    if (stopMinutes == null) return;
    if (!stopOptions.some((option) => option.minutes === stopMinutes)) {
      setStopMinutes(null);
    }
  }, [stopOptions, stopMinutes]);

  const stopOption = useMemo(
    () => stopOptions.find((option) => option.minutes === stopMinutes) || null,
    [stopOptions, stopMinutes],
  );
  const stopFee = withStop && stopOption ? stopOption.extraFare : 0;
  const estimatedFare = fares[taxiType] || fares.economic || 0;
  const longTripFare = distanceKm > 10;

  const setPointAt = useCallback(
    async (target: PickTarget, lat: number, lng: number) => {
      const round = (value: number) => Math.round(value * 1e6) / 1e6;
      const point: MapPoint = {
        lat: round(lat),
        lng: round(lng),
        address: `${round(lat)}, ${round(lng)}`,
      };
      const version = ++pointVersion.current[target];
      if (target === 'pickup') setPickup(point);
      else setDropoff(point);

      if (!token) return;
      setGeoLoading(true);
      try {
        const geo = await reverseGeocodePoint(token, { lat: point.lat, lng: point.lng });
        const label = geo.name || geo.address;
        if (!label || version !== pointVersion.current[target]) return;
        const withLabel = { ...point, address: label };
        if (target === 'pickup') setPickup(withLabel);
        else setDropoff(withLabel);
      } catch {
        /* نُبقي الإحداثيات كنص */
      } finally {
        setGeoLoading(false);
      }
    },
    [token],
  );

  function handleMapPick(lat: number, lng: number) {
    void setPointAt(pickTarget, lat, lng);
  }

  function selectSavedPlace(target: PickTarget, place: TaxiSavedPlace) {
    pointVersion.current[target] += 1;
    const point: MapPoint = { lat: place.latitude, lng: place.longitude, address: place.name };
    if (target === 'pickup') {
      setPickup(point);
      if (!dropoff) setPickTarget('dropoff');
    } else {
      setDropoff(point);
    }
    setError('');
    setFocusTrigger((count) => count + 1);
  }

  function switchMode(next: TripMode) {
    setMode(next);
    setError('');
    if (next === 'open') {
      pointVersion.current.dropoff += 1;
      setDropoff(null);
      setWithStop(false);
      setStopMinutes(null);
      setPickTarget('pickup');
    }
  }

  function resetPoints() {
    pointVersion.current.pickup += 1;
    pointVersion.current.dropoff += 1;
    setPickup(null);
    setDropoff(null);
    setPickTarget('pickup');
    setRoutePoints([]);
    setDistanceKm(0);
    setFares({});
  }

  async function submit() {
    if (!token) return;
    setError('');
    if (!customerPhone.trim()) {
      setError('أدخل رقم الزبون.');
      return;
    }
    if (mode === 'route') {
      if (!pickup) {
        setError('اختر نقطة الانطلاق من الأماكن المحفوظة أو حدّدها على الخريطة.');
        return;
      }
      if (!dropoff) {
        setError('اختر نقطة الوصول من الأماكن المحفوظة أو حدّدها على الخريطة.');
        return;
      }
      if (distanceKm < MIN_TRIP_KM) {
        setError('المسافة قصيرة جداً (أقل من 100 متر). حدّد نقطة وصول أبعد.');
        return;
      }
      if (withStop && !stopMinutes) {
        setError('اختر مدة التوقف، أو أطفئ خيار نقطة التوقف.');
        return;
      }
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
        taxiType: mode === 'route' ? taxiType : 'economic',
        tripMode: mode === 'route' ? 'normal' : 'open',
        ...(pickup
          ? { pickupLat: pickup.lat, pickupLng: pickup.lng, pickupAddress: pickup.address }
          : {}),
        ...(mode === 'route' && dropoff
          ? {
              dropoffLat: dropoff.lat,
              dropoffLng: dropoff.lng,
              dropoffAddress: dropoff.address,
              distanceKm: Math.round(distanceKm * 100) / 100,
              waitingMinutes: withStop ? stopMinutes : null,
            }
          : {}),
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

  const hintText =
    pickTarget === 'pickup'
      ? 'اضغط على الخريطة لتحديد نقطة الانطلاق'
      : 'اضغط على الخريطة لتحديد نقطة الوصول';
  const maxStops = MAX_STOPS_FALLBACK;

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
          maxWidth: 720,
          width: '100%',
          maxHeight: '96vh',
          overflow: 'auto',
        }}
      >
        <div style={{ display: 'flex', alignItems: 'flex-start', justifyContent: 'space-between', gap: 10 }}>
          <div>
            <h2 style={{ marginTop: 0, marginBottom: 6 }}>إنشاء رحلة زبون</h2>
            <p style={{ margin: '0 0 12px', fontSize: 13, color: 'var(--adm-muted)' }}>
              رحلة عادية بنقطة انطلاق ووصول من الأماكن المحفوظة أو الخريطة، أو رحلة مفتوحة بالعداد. نقطة التوقف
              اختيارية وتزيد الأجرة حسب جدول الخادم.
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

        {/* نوع الرحلة */}
        <div
          style={{
            display: 'flex',
            gap: 8,
            flexWrap: 'wrap',
            marginBottom: 12,
          }}
        >
          <button
            type="button"
            className={`adm-btn${mode === 'route' ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
            onClick={() => switchMode('route')}
          >
            رحلة عادية (انطلاق ← وصول)
          </button>
          <button
            type="button"
            className={`adm-btn${mode === 'open' ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
            onClick={() => switchMode('open')}
          >
            رحلة مفتوحة (عداد)
          </button>
        </div>

        {/* الخريطة */}
        <div className="adm-taxi-pick-map" style={{ marginBottom: 10 }}>
          <MapContainer center={center} zoom={zoom} scrollWheelZoom className="adm-taxi-pick-leaflet">
            <TileLayer
              attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OSM</a>'
              url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
            />
            <MapClickCatcher onPick={handleMapPick} />
            <MapFocus
              points={[pickup, dropoff].filter((point): point is MapPoint => point !== null)}
              trigger={focusTrigger}
            />
            {routePoints.length > 1 ? (
              <Polyline
                positions={routePoints.map((point) => [point.latitude, point.longitude] as [number, number])}
                pathOptions={{ color: '#145b66', weight: 4, opacity: 0.75 }}
              />
            ) : null}
            {pickup ? <Marker position={[pickup.lat, pickup.lng]} icon={PICKUP_ICON} /> : null}
            {mode === 'route' && dropoff ? (
              <Marker position={[dropoff.lat, dropoff.lng]} icon={DROPOFF_ICON} />
            ) : null}
          </MapContainer>
        </div>

        <div
          style={{
            display: 'flex',
            gap: 8,
            flexWrap: 'wrap',
            alignItems: 'center',
            marginBottom: 10,
            fontSize: 12,
          }}
        >
          <button
            type="button"
            className={`adm-btn${pickTarget === 'pickup' ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
            onClick={() => setPickTarget('pickup')}
            disabled={mode === 'open'}
            title={mode === 'open' ? 'الرحلة المفتوحة تحتاج نقطة انطلاق فقط' : undefined}
          >
            1 — تحديد الانطلاق
          </button>
          <button
            type="button"
            className={`adm-btn${pickTarget === 'dropoff' ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
            onClick={() => setPickTarget('dropoff')}
            disabled={mode === 'open'}
          >
            2 — تحديد الوصول
          </button>
          <button type="button" className="adm-btn adm-btn-secondary" onClick={resetPoints}>
            مسح النقاط
          </button>
          <span style={{ color: 'var(--adm-muted)' }}>
            {geoLoading ? 'جاري جلب اسم المكان…' : hintText}
          </span>
        </div>

        {/* الحقول */}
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
            <span style={{ fontSize: 12, fontWeight: 700 }}>نوع التكسي</span>
            {mode === 'route' ? (
              <select
                className="adm-input"
                value={taxiType}
                onChange={(e) => setTaxiType(e.target.value as 'economic' | 'six_seater' | 'starx11')}
              >
                {TAXI_TYPES.map((type) => (
                  <option key={type.value} value={type.value}>
                    {type.label}
                    {fares[type.value] ? ` — ${fares[type.value].toLocaleString('en-US')} د.ع` : ''}
                  </option>
                ))}
              </select>
            ) : (
              <span style={{ fontSize: 12, color: 'var(--adm-muted)', paddingTop: 8 }}>
                اقتصادي فقط — الرحلة المفتوحة تُسعّر بالعداد.
              </span>
            )}
          </label>
          {mode === 'route' ? (
            <>
              <SavedPlaceInput
                label="نقطة الانطلاق *"
                value={pickup?.address || ''}
                places={places}
                loading={placesLoading}
                loadError={placesError}
                placeholder="اكتب اسم مكان محفوظ أو اضغط على الخريطة"
                onFocus={() => setPickTarget('pickup')}
                onSelect={(place) => selectSavedPlace('pickup', place)}
              />
              <SavedPlaceInput
                label="نقطة الوصول *"
                value={dropoff?.address || ''}
                places={places}
                loading={placesLoading}
                loadError={placesError}
                placeholder="اكتب اسم مكان محفوظ أو اضغط على الخريطة"
                onFocus={() => setPickTarget('dropoff')}
                onSelect={(place) => selectSavedPlace('dropoff', place)}
              />
            </>
          ) : (
            <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
              <span style={{ fontSize: 12, fontWeight: 700 }}>نقطة الانطلاق (من الخريطة)</span>
              <input
                className="adm-input"
                value={pickup?.address || ''}
                readOnly
                placeholder="اختياري — يساعد الكابتن على الوصول"
              />
            </label>
          )}
        </div>

        {/* نقطة التوقف / الانتظار — اختيارية */}
        {mode === 'route' ? (
          <div
            className="adm-card"
            style={{
              marginBottom: 12,
              padding: '12px 14px',
              background: 'rgba(20, 91, 102, 0.06)',
              border: '1px solid rgba(20, 91, 102, 0.18)',
            }}
          >
            <label style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 13, fontWeight: 700 }}>
              <input
                type="checkbox"
                checked={withStop}
                onChange={(e) => {
                  const checked = e.target.checked;
                  setWithStop(checked);
                  if (!checked) setStopMinutes(null);
                }}
              />
              إضافة نقطة توقف / انتظار (اختياري)
            </label>
            {withStop ? (
              <div style={{ marginTop: 8, display: 'flex', flexDirection: 'column', gap: 4 }}>
                <select
                  className="adm-input"
                  value={stopMinutes ?? ''}
                  onChange={(e) => setStopMinutes(e.target.value ? Number(e.target.value) : null)}
                >
                  <option value="">— اختر مدة التوقف —</option>
                  {stopOptions.map((option) => (
                    <option key={option.minutes} value={option.minutes}>
                      {option.labelAr}
                      {option.extraFare > 0
                        ? ` — +${option.extraFare.toLocaleString('en-US')} د.ع`
                        : ' — مجاناً'}
                    </option>
                  ))}
                </select>
                <span style={{ fontSize: 11, color: 'var(--adm-muted)' }}>
                  {distanceKm >= readNumber(stopConfig?.longTripWaitMinKm, 20)
                    ? `رحلة طويلة: أول ${readNumber(stopConfig?.longTripWaitFreeHours, 4)} ساعات مجانية ثم ${readNumber(stopConfig?.longTripWaitHourlyFee, 4000).toLocaleString('en-US')} د.ع لكل ساعة.`
                    : 'رسوم التوقف للرحلات القصيرة تُضاف إلى الأجرة.'}
                </span>
              </div>
            ) : (
              <p style={{ margin: '6px 0 0', fontSize: 12, color: 'var(--adm-muted)' }}>
                بدون توقف: نقطة انطلاق ونقطة وصول فقط.
              </p>
            )}
          </div>
        ) : (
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
              بدون وجهة. الأجرة تبدأ بعد ضغط الكابتن «صعد زبون» (2,000 د.ع + 340 د.ع/كم + 100 د.ع/دقيقة
              بعد أول 1.2 كم).
            </div>
          </div>
        )}

        {/* ملخص التقدير */}
        {mode === 'route' ? (
          <div
            className="adm-card"
            style={{ marginBottom: 12, padding: '12px 14px', fontSize: 13 }}
          >
            <div style={{ display: 'flex', gap: 14, flexWrap: 'wrap' }}>
              <span>
                <strong>المسافة:</strong>{' '}
                {distanceLoading ? '…' : `${distanceKm.toFixed(2)} كم`}
              </span>
              <span>
                <strong>أجرة {TAXI_TYPES.find((t) => t.value === taxiType)?.label}:</strong>{' '}
                {estimatedFare > 0 ? `${estimatedFare.toLocaleString('en-US')} د.ع` : '—'}
              </span>
              <span>
                <strong>رسوم التوقف:</strong>{' '}
                {stopFee > 0 ? `${stopFee.toLocaleString('en-US')} د.ع` : 'بدون'}
              </span>
              <span>
                <strong>الإجمالي التقديري:</strong>{' '}
                {estimatedFare > 0
                  ? `${(estimatedFare + stopFee).toLocaleString('en-US')} د.ع`
                  : '—'}
              </span>
            </div>
            {longTripFare ? (
              <p style={{ margin: '8px 0 0', fontSize: 12, color: 'var(--adm-muted)' }}>
                المسافة أكبر من 10 كم — يُخدم الطلب بنوع «اقتصادي» فقط وفق سياسة التسعير.
              </p>
            ) : null}
            <p style={{ margin: '8px 0 0', fontSize: 11, color: 'var(--adm-muted)' }}>
              الأجرة نهائية من الخادم عند الإنشاء — التقدير للمعاينة فقط. أقصى عدد نقاط توقف مدعوم:{' '}
              {maxStops}.
            </p>
          </div>
        ) : null}

        {/* توجيه الطلب */}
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
            {busy ? 'جاري الإنشاء…' : mode === 'route' ? 'إنشاء رحلة عادية' : 'إنشاء رحلة مفتوحة'}
          </button>
        </div>
      </div>
    </div>
  );
}
