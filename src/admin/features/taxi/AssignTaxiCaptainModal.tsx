import React, { useMemo, useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { loadDrivers, loadTaxiDriversPushHealth } from '../../../admin-api';
import type { AdminTaxiTrip, DriverSummary } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';

const TAXI_TYPE_LABELS: Record<string, string> = {
  economic: 'اقتصادي',
  six_seater: 'سيارة 6 مقعد',
  starx11: 'سيارة 11 راكب',
};

type Props = {
  trip: AdminTaxiTrip;
  busy?: boolean;
  rematchBusy?: boolean;
  onClose: () => void;
  onAssign: (driver: DriverSummary) => void;
  onRematch: () => void;
};

function phoneTail(value?: string | null) {
  return String(value || '').replace(/\D/g, '').slice(-10);
}

function phonesMatch(a?: string | null, b?: string | null) {
  const left = phoneTail(a);
  const right = phoneTail(b);
  return Boolean(left && right && left === right);
}

export function AssignTaxiCaptainModal({
  trip,
  busy,
  rematchBusy,
  onClose,
  onAssign,
  onRematch,
}: Props) {
  const token = useAdminToken();
  const [query, setQuery] = useState('');
  const [onlineOnly, setOnlineOnly] = useState(false);

  const { data: drivers = [], isLoading } = useQuery({
    queryKey: ['drivers'],
    queryFn: () => loadDrivers(token),
    enabled: Boolean(token),
  });

  const { data: pushHealth, isLoading: healthLoading } = useQuery({
    queryKey: ['taxi-drivers-push-health'],
    queryFn: () => loadTaxiDriversPushHealth(token),
    enabled: Boolean(token),
    refetchInterval: 20_000,
  });

  const tripType = String(trip.taxiType || 'economic').trim();
  const currentPhone = (trip.driverPhone || '').trim();
  const hasCaptain = Boolean(trip.driverName?.trim() || currentPhone);

  const onlineSet = useMemo(() => {
    const set = new Set<string>();
    for (const row of pushHealth?.online || []) {
      const tail = phoneTail(row.phone);
      if (tail) set.add(tail);
    }
    return set;
  }, [pushHealth]);

  const onlineCountForType = useMemo(() => {
    return (pushHealth?.online || []).filter(
      (row) => String(row.taxiType || 'economic').trim() === tripType,
    ).length;
  }, [pushHealth, tripType]);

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
      .filter((d) => {
        if (!onlineOnly) return true;
        return onlineSet.has(phoneTail(d.phone)) || onlineSet.has(phoneTail(d.contactPhone));
      })
      .sort((a, b) => {
        const aOnline =
          onlineSet.has(phoneTail(a.phone)) || onlineSet.has(phoneTail(a.contactPhone));
        const bOnline =
          onlineSet.has(phoneTail(b.phone)) || onlineSet.has(phoneTail(b.contactPhone));
        if (aOnline !== bOnline) return aOnline ? -1 : 1;
        if (a.available !== b.available) return a.available ? -1 : 1;
        return String(a.name || a.phone).localeCompare(String(b.name || b.phone), 'ar');
      });
  }, [drivers, query, tripType, onlineOnly, onlineSet]);

  const canRematch = ['pending', 'accepted', 'on_way', 'arrived'].includes(
    String(trip.statusKey || '').trim(),
  );
  const actionBusy = Boolean(busy || rematchBusy);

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
          maxWidth: 560,
          width: '100%',
          maxHeight: '90vh',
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
                اختر كابتاً متصلاً يدوياً، أو أعد إرسال الطلب لباقي الكباتن المتاحين.
              </div>
            </>
          ) : (
            <div style={{ marginTop: 4 }}>لم يُعيَّن كابتن بعد — يمكنك التعيين أو إعادة الإرسال.</div>
          )}
          <div style={{ marginTop: 6, fontWeight: 700, color: '#145b66' }}>
            متصلون الآن (نفس النوع):{' '}
            {healthLoading ? '…' : onlineCountForType}
          </div>
        </div>

        {canRematch && (
          <button
            type="button"
            className="adm-btn adm-btn-primary"
            disabled={actionBusy}
            onClick={onRematch}
            style={{ marginBottom: 12, width: '100%' }}
          >
            {rematchBusy
              ? 'جاري إعادة الإرسال…'
              : 'إعادة إرسال للكباتن المتاحين'}
          </button>
        )}

        <div
          style={{
            display: 'flex',
            gap: 8,
            flexWrap: 'wrap',
            marginBottom: 10,
            alignItems: 'center',
          }}
        >
          <input
            className="adm-input"
            placeholder="بحث بالاسم أو الرقم أو اللوحة"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            style={{ flex: 1, minWidth: 160 }}
          />
          <label
            style={{
              display: 'inline-flex',
              alignItems: 'center',
              gap: 6,
              fontSize: 13,
              fontWeight: 700,
              whiteSpace: 'nowrap',
            }}
          >
            <input
              type="checkbox"
              checked={onlineOnly}
              onChange={(e) => setOnlineOnly(e.target.checked)}
            />
            المتصلون فقط
          </label>
        </div>

        <div style={{ overflowY: 'auto', flex: 1, minHeight: 180, maxHeight: 420 }}>
          {isLoading ? (
            <p style={{ color: 'var(--adm-muted)' }}>جاري تحميل الكباتن...</p>
          ) : registered.length === 0 ? (
            <p style={{ color: 'var(--adm-muted)' }}>
              {onlineOnly
                ? 'لا يوجد كباتن متصلون مطابقون حالياً.'
                : 'لا يوجد كباتن مسجّلون مطابقون لنوع هذه الرحلة.'}
            </p>
          ) : (
            registered.map((driver) => {
              const selected = phonesMatch(driver.phone, currentPhone)
                || phonesMatch(driver.contactPhone, currentPhone);
              const isOnline =
                onlineSet.has(phoneTail(driver.phone))
                || onlineSet.has(phoneTail(driver.contactPhone));
              return (
                <button
                  key={driver.phone}
                  type="button"
                  className="adm-btn"
                  disabled={actionBusy || Boolean(selected)}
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
                    borderColor: isOnline ? 'rgba(20,91,102,0.35)' : undefined,
                  }}
                >
                  <span>
                    <strong>{driver.name || 'كابتن'}</strong>
                    <div style={{ fontSize: 12, color: 'var(--adm-muted)' }} dir="ltr">
                      {driver.phone}
                      {driver.plate ? ` · ${driver.plate}` : ''}
                    </div>
                  </span>
                  <span style={{ display: 'flex', gap: 6, flexWrap: 'wrap', justifyContent: 'flex-end' }}>
                    {selected ? (
                      <span className="adm-badge adm-badge-muted">المعيَّن حالياً</span>
                    ) : isOnline ? (
                      <span className="adm-badge adm-badge-success">متصل</span>
                    ) : (
                      <span className="adm-badge adm-badge-muted">غير متصل</span>
                    )}
                    {!selected && (
                      <span className="adm-badge adm-badge-muted">تعيين</span>
                    )}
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
            disabled={actionBusy}
            style={{ marginRight: 'auto' }}
          >
            إلغاء
          </button>
        </div>
      </div>
    </div>
  );
}
