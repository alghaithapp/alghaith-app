import React, { useMemo, useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { loadDrivers } from '../../../admin-api';
import type { AdminTaxiTrip, DriverSummary } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';

const TAXI_TYPE_LABELS: Record<string, string> = {
  economic: 'اقتصادي',
  wazz: 'واز',
  tuktuk: 'تكتك',
};

type Props = {
  trip: AdminTaxiTrip;
  busy?: boolean;
  onClose: () => void;
  onAssign: (driver: DriverSummary) => void;
};

export function AssignTaxiCaptainModal({ trip, busy, onClose, onAssign }: Props) {
  const token = useAdminToken();
  const [query, setQuery] = useState('');
  const { data: drivers = [], isLoading } = useQuery({
    queryKey: ['drivers'],
    queryFn: () => loadDrivers(token),
    enabled: Boolean(token),
  });

  const tripType = String(trip.taxiType || 'economic').trim();

  const registered = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return drivers
      .filter((d) => d.isApproved && !d.isSuspended)
      .filter((d) => String(d.taxiType || 'economic').trim() === tripType)
      .filter((d) => {
        if (!needle) return true;
        return (
          d.name.toLowerCase().includes(needle) ||
          d.phone.includes(needle) ||
          (d.contactPhone || '').includes(needle) ||
          (d.plate || '').toLowerCase().includes(needle)
        );
      })
      .sort((a, b) => {
        if (a.available !== b.available) return a.available ? -1 : 1;
        return String(a.name || a.phone).localeCompare(String(b.name || b.phone), 'ar');
      });
  }, [drivers, query, tripType]);

  const currentPhone = (trip.driverPhone || '').trim();
  const hasCaptain = Boolean(trip.driverName?.trim() || currentPhone);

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
          maxWidth: 520,
          width: '100%',
          maxHeight: '86vh',
          overflow: 'hidden',
          display: 'flex',
          flexDirection: 'column',
        }}
        onClick={(e) => e.stopPropagation()}
      >
        <h2 style={{ marginTop: 0, marginBottom: 6 }}>
          {hasCaptain ? 'تحويل الرحلة لكابتن آخر' : 'تعيين كابتن للرحلة'}
        </h2>
        <div style={{ fontSize: 13, color: 'var(--adm-muted)', marginBottom: 12 }}>
          الرحلة {trip.requestNumber || trip.id.slice(0, 8)}
          {' · '}
          {TAXI_TYPE_LABELS[tripType] || tripType}
          {hasCaptain ? (
            <>
              <div style={{ marginTop: 4 }}>
                الكابتن الحالي: {trip.driverName || currentPhone}
              </div>
              <div style={{ marginTop: 4, color: 'var(--adm-brand)' }}>
                اختر كابتاً آخر إذا لم يتوفر الحالي — سيُبلَّغ الزبون والكابتنان
                تلقائياً.
              </div>
            </>
          ) : (
            <div style={{ marginTop: 4 }}>لم يُعيَّن كابتن بعد</div>
          )}
        </div>

        <input
          className="adm-input"
          placeholder="بحث بالاسم أو الرقم أو اللوحة"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          style={{ marginBottom: 10 }}
        />

        <div style={{ overflowY: 'auto', flex: 1, minHeight: 180, maxHeight: 420 }}>
          {isLoading ? (
            <p style={{ color: 'var(--adm-muted)' }}>جاري تحميل الكباتن...</p>
          ) : registered.length === 0 ? (
            <p style={{ color: 'var(--adm-muted)' }}>
              لا يوجد كباتن مسجّلون مطابقون لنوع هذه الرحلة.
            </p>
          ) : (
            registered.map((driver) => {
              const selected =
                currentPhone &&
                (driver.phone === currentPhone || driver.contactPhone === currentPhone);
              return (
                <button
                  key={driver.phone}
                  type="button"
                  className="adm-btn"
                  disabled={busy || Boolean(selected)}
                  onClick={() => onAssign(driver)}
                  style={{
                    width: '100%',
                    textAlign: 'right',
                    marginBottom: 8,
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    gap: 10,
                    opacity: selected ? 0.65 : 1,
                  }}
                >
                  <span>
                    <strong>{driver.name || 'كابتن'}</strong>
                    <div style={{ fontSize: 12, color: 'var(--adm-muted)' }} dir="ltr">
                      {driver.phone}
                      {driver.plate ? ` · ${driver.plate}` : ''}
                    </div>
                  </span>
                  <span
                    className={
                      driver.available
                        ? 'adm-badge adm-badge-success'
                        : 'adm-badge adm-badge-muted'
                    }
                  >
                    {selected ? 'المعيَّن حالياً' : driver.available ? 'اختيار' : 'اختيار (غير متاح)'}
                  </span>
                </button>
              );
            })
          )}
        </div>

        <div style={{ display: 'flex', gap: 8, marginTop: 12, flexWrap: 'wrap' }}>
          <button
            type="button"
            className="adm-btn adm-btn-secondary"
            onClick={onClose}
            style={{ marginRight: 'auto' }}
          >
            إلغاء
          </button>
        </div>
      </div>
    </div>
  );
}
