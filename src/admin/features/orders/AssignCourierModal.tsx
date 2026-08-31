import React, { useMemo, useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { loadCouriers } from '../../../admin-api';
import type { AdminOpsOrder, CourierSummary } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';

type Props = {
  order: AdminOpsOrder;
  busy?: boolean;
  onClose: () => void;
  onAssign: (courier: CourierSummary) => void;
  onClear: () => void;
};

export function AssignCourierModal({ order, busy, onClose, onAssign, onClear }: Props) {
  const token = useAdminToken();
  const [query, setQuery] = useState('');
  const { data: couriers = [], isLoading } = useQuery({
    queryKey: ['couriers'],
    queryFn: () => loadCouriers(token),
    enabled: Boolean(token),
  });

  const registered = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return couriers
      .filter((c) => c.isApproved && !c.isSuspended)
      .filter((c) => {
        if (!needle) return true;
        return (
          c.name.toLowerCase().includes(needle) ||
          c.phone.includes(needle) ||
          (c.contactPhone || '').includes(needle)
        );
      })
      .sort((a, b) => {
        if (a.available !== b.available) return a.available ? -1 : 1;
        return String(a.name || a.phone).localeCompare(String(b.name || b.phone), 'ar');
      });
  }, [couriers, query]);

  const currentPhone = (order.courierPhone || '').trim();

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
        style={{ maxWidth: 520, width: '100%', maxHeight: '86vh', overflow: 'hidden', display: 'flex', flexDirection: 'column' }}
        onClick={(e) => e.stopPropagation()}
      >
        <h2 style={{ marginTop: 0, marginBottom: 6 }}>تعيين مندوب توصيل</h2>
        <div style={{ fontSize: 13, color: 'var(--adm-muted)', marginBottom: 12 }}>
          الطلب {order.orderNumber || order.id.slice(0, 8)}
          {(order.courierModeEffective || order.courierMode) === 'private' ? (
            <div style={{ marginTop: 4, color: 'var(--adm-primary, #0b6)' }}>
              وضع التوصيل: مندوب خاص — عيّن من أسطول المتجر أو استخدم تجاوز الإدارة من الواجهة الخلفية.
            </div>
          ) : (
            <div style={{ marginTop: 4 }}>وضع التوصيل: مندوب عام</div>
          )}
          {order.assignedCourierName || currentPhone ? (
            <div style={{ marginTop: 4 }}>
              الحالي: {order.assignedCourierName || currentPhone}
            </div>
          ) : (
            <div style={{ marginTop: 4 }}>لم يُعيَّن مندوب بعد</div>
          )}
        </div>

        <input
          className="adm-input"
          placeholder="بحث بالاسم أو الرقم"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          style={{ marginBottom: 10 }}
        />

        <div style={{ overflowY: 'auto', flex: 1, minHeight: 180, maxHeight: 420 }}>
          {isLoading ? (
            <p style={{ color: 'var(--adm-muted)' }}>جاري تحميل المندوبين...</p>
          ) : registered.length === 0 ? (
            <p style={{ color: 'var(--adm-muted)' }}>لا يوجد مندوبون مسجّلون مطابقون.</p>
          ) : (
            registered.map((courier) => {
              const selected = currentPhone && (
                courier.phone === currentPhone ||
                courier.contactPhone === currentPhone
              );
              return (
                <button
                  key={courier.phone}
                  type="button"
                  className="adm-btn"
                  disabled={busy || Boolean(selected)}
                  onClick={() => onAssign(courier)}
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
                    <strong>{courier.name || 'مندوب'}</strong>
                    <div style={{ fontSize: 12, color: 'var(--adm-muted)' }} dir="ltr">
                      {courier.phone}
                      {courier.contactPhone && courier.contactPhone !== courier.phone
                        ? ` · ${courier.contactPhone}`
                        : ''}
                    </div>
                  </span>
                  <span className={courier.available ? 'adm-badge adm-badge-success' : 'adm-badge adm-badge-muted'}>
                    {selected ? 'المعيَّن حالياً' : courier.available ? 'متاح' : 'غير متاح'}
                  </span>
                </button>
              );
            })
          )}
        </div>

        <div style={{ display: 'flex', gap: 8, marginTop: 12, flexWrap: 'wrap' }}>
          <button type="button" className="adm-btn" disabled={busy} onClick={onClear}>
            إرجاع لقائمة المندوبين
          </button>
          <button type="button" className="adm-btn adm-btn-secondary" onClick={onClose} style={{ marginRight: 'auto' }}>
            إلغاء
          </button>
        </div>
      </div>
    </div>
  );
}
