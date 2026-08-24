import React, { useEffect, useMemo, useState } from 'react';
import { MapContainer, Marker, Popup, TileLayer, useMap } from 'react-leaflet';
import L from 'leaflet';
import type { AdminLiveOverview } from '../../../admin-types';
import { formatAdminDateTime } from '../../utils/formatNumbers';
import { googleMapsPinUrl, isValidMapCoord } from '../../utils/googleMaps';
import 'leaflet/dist/leaflet.css';

type FleetFilter = 'all' | 'taxi' | 'courier';

type FleetPerson = {
  key: string;
  kind: 'taxi' | 'courier';
  name: string;
  phone: string;
  lat: number | null;
  lng: number | null;
  mapsUrl?: string | null;
  subtitle: string;
  updatedAt?: string | null;
  hasPush?: boolean;
  liveNow?: boolean;
};

const DEFAULT_CENTER: [number, number] = [32.925, 44.78];
const DEFAULT_ZOOM = 12;

function makeMarkerIcon(kind: 'taxi' | 'courier', selected: boolean) {
  const color = kind === 'taxi' ? '#145b66' : '#1d4ed8';
  const ring = selected ? '0 0 0 3px rgba(245, 160, 29, 0.85)' : '0 1px 4px rgba(0,0,0,0.35)';
  const label = kind === 'taxi' ? 'ك' : 'م';
  return L.divIcon({
    className: 'adm-fleet-marker',
    html: `<div style="
      width:28px;height:28px;border-radius:50%;
      background:${color};color:#fff;font-weight:800;font-size:12px;
      display:flex;align-items:center;justify-content:center;
      box-shadow:${ring};border:2px solid #fff;
      font-family:Cairo,sans-serif;
    ">${label}</div>`,
    iconSize: [28, 28],
    iconAnchor: [14, 14],
    popupAnchor: [0, -14],
  });
}

function FitBounds({
  points,
  fitKey,
}: {
  points: Array<{ lat: number; lng: number }>;
  fitKey: string;
}) {
  const map = useMap();
  useEffect(() => {
    if (!points.length) {
      map.setView(DEFAULT_CENTER, DEFAULT_ZOOM);
      return;
    }
    if (points.length === 1) {
      map.setView([points[0].lat, points[0].lng], 14);
      return;
    }
    const bounds = L.latLngBounds(points.map((p) => [p.lat, p.lng] as [number, number]));
    map.fitBounds(bounds.pad(0.18), { animate: true, maxZoom: 15 });
    // fitKey يغيّر الإطار عند تبديل الفلتر فقط، لا عند كل تحديث دوري.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [map, fitKey]);
  return null;
}

function FocusSelected({
  person,
}: {
  person: FleetPerson | null;
}) {
  const map = useMap();
  useEffect(() => {
    if (!person || !isValidMapCoord(person.lat, person.lng)) return;
    map.flyTo([Number(person.lat), Number(person.lng)], Math.max(map.getZoom(), 14), {
      duration: 0.6,
    });
  }, [map, person]);
  return null;
}

function buildFleetPeople(data: AdminLiveOverview): FleetPerson[] {
  const drivers: FleetPerson[] = (data.drivers || []).map((d) => {
    const hasCoord = isValidMapCoord(d.lat, d.lng);
    return {
      key: `taxi:${d.phone}`,
      kind: 'taxi' as const,
      name: d.name || 'كابتن',
      phone: d.phone,
      lat: hasCoord ? Number(d.lat) : null,
      lng: hasCoord ? Number(d.lng) : null,
      mapsUrl: d.mapsUrl || (hasCoord ? googleMapsPinUrl(Number(d.lat), Number(d.lng)) : null),
      subtitle: d.taxiType || 'تكسي',
      updatedAt: d.updatedAt,
      hasPush: d.hasPushToken,
    };
  });

  const couriers: FleetPerson[] = (data.couriers || []).map((c) => {
    const hasCoord = Boolean(c.liveNow) && isValidMapCoord(c.lat, c.lng);
    return {
      key: `courier:${c.phone}`,
      kind: 'courier' as const,
      name: c.name || 'مندوب',
      phone: c.phone,
      lat: hasCoord ? Number(c.lat) : null,
      lng: hasCoord ? Number(c.lng) : null,
      mapsUrl: c.mapsUrl || (hasCoord ? googleMapsPinUrl(Number(c.lat), Number(c.lng)) : null),
      subtitle: c.liveNow ? 'موقع حي' : 'بدون موقع حي',
      updatedAt: c.liveUpdatedAt || c.updatedAt,
      hasPush: c.hasPushToken,
      liveNow: Boolean(c.liveNow),
    };
  });

  return [...drivers, ...couriers];
}

export function LiveFleetMapPanel({ data }: { data: AdminLiveOverview }) {
  const [filter, setFilter] = useState<FleetFilter>('all');
  const [selectedKey, setSelectedKey] = useState<string | null>(null);

  const people = useMemo(() => buildFleetPeople(data), [data]);

  const filtered = useMemo(() => {
    if (filter === 'taxi') return people.filter((p) => p.kind === 'taxi');
    if (filter === 'courier') return people.filter((p) => p.kind === 'courier');
    return people;
  }, [people, filter]);

  const mapped = useMemo(
    () => filtered.filter((p) => isValidMapCoord(p.lat, p.lng)),
    [filtered],
  );

  const selected = useMemo(
    () => filtered.find((p) => p.key === selectedKey) || null,
    [filtered, selectedKey],
  );

  const mapPoints = useMemo(
    () => mapped.map((p) => ({ lat: Number(p.lat), lng: Number(p.lng) })),
    [mapped],
  );

  const taxiCount = people.filter((p) => p.kind === 'taxi').length;
  const courierCount = people.filter((p) => p.kind === 'courier').length;
  const mappedCount = mapped.length;

  return (
    <div className="adm-card adm-live-map-card">
      <div className="adm-live-map-header">
        <div>
          <h3 style={{ margin: 0 }}>خريطة المواقع الحية</h3>
          <p className="adm-live-map-meta">
            على الخريطة: {mappedCount} · كباتن: {taxiCount} · مندوبون: {courierCount}
          </p>
        </div>
        <div className="adm-live-map-filters" role="group" aria-label="فلتر الخريطة">
          {(
            [
              ['all', 'الكل'],
              ['taxi', 'تكسي'],
              ['courier', 'مندوبون'],
            ] as const
          ).map(([id, label]) => (
            <button
              key={id}
              type="button"
              className={`adm-btn adm-btn-sm${filter === id ? ' adm-btn-primary' : ''}`}
              onClick={() => setFilter(id)}
            >
              {label}
            </button>
          ))}
        </div>
      </div>

      <div className="adm-live-map-shell">
        <aside className="adm-live-map-list">
          {filtered.length === 0 ? (
            <p className="adm-live-map-empty">لا يوجد متصلون في هذا الفلتر حالياً.</p>
          ) : (
            filtered.map((person) => {
              const onMap = isValidMapCoord(person.lat, person.lng);
              const active = selectedKey === person.key;
              return (
                <button
                  key={person.key}
                  type="button"
                  className={`adm-live-map-row${active ? ' active' : ''}${!onMap ? ' no-loc' : ''}`}
                  onClick={() => setSelectedKey(person.key)}
                >
                  <span className={`adm-live-map-dot ${person.kind}`} aria-hidden />
                  <span className="adm-live-map-row-body">
                    <strong>{person.name}</strong>
                    <span dir="ltr">{person.phone}</span>
                    <span className="adm-live-map-row-sub">
                      {person.subtitle}
                      {!onMap ? ' · بدون موقع' : ''}
                      {person.hasPush === false ? ' · بلا إشعار' : ''}
                    </span>
                  </span>
                </button>
              );
            })
          )}
        </aside>

        <div className="adm-live-map-canvas">
          <MapContainer
            center={DEFAULT_CENTER}
            zoom={DEFAULT_ZOOM}
            scrollWheelZoom
            className="adm-live-leaflet"
          >
            <TileLayer
              attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OSM</a>'
              url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png"
            />
            <FitBounds points={mapPoints} fitKey={`${filter}:${mapped.length}`} />
            <FocusSelected person={selected} />
            {mapped.map((person) => (
              <Marker
                key={person.key}
                position={[Number(person.lat), Number(person.lng)]}
                icon={makeMarkerIcon(person.kind, selectedKey === person.key)}
                eventHandlers={{
                  click: () => setSelectedKey(person.key),
                }}
              >
                <Popup>
                  <div className="adm-live-map-popup" dir="rtl">
                    <strong>{person.name}</strong>
                    <div dir="ltr">{person.phone}</div>
                    <div>{person.kind === 'taxi' ? 'كابتن تكسي' : 'مندوب توصيل'} · {person.subtitle}</div>
                    {person.updatedAt ? (
                      <div>آخر تحديث: {formatAdminDateTime(person.updatedAt)}</div>
                    ) : null}
                    {person.mapsUrl ? (
                      <a href={person.mapsUrl} target="_blank" rel="noreferrer">
                        فتح في خرائط Google
                      </a>
                    ) : null}
                  </div>
                </Popup>
              </Marker>
            ))}
          </MapContainer>
        </div>
      </div>
    </div>
  );
}
