import React, { useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { loadCouriers, loadDrivers } from '../../../admin-api';
import type { CourierSummary, DriverSummary } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { formatAdminDateTime } from '../../utils/formatNumbers';
import { googleMapsPinUrl, isValidMapCoord } from '../../utils/googleMaps';
import { AdminPagination } from '../../components/AdminPagination';
import {
  ApprovalStatusBadge,
  OperatorAvatar,
  type OperatorFilter,
  type OperatorKind,
  matchesOperatorFilter,
} from './operatorUtils';

function OperatorLocationButton({
  lat,
  lng,
  mapsUrl,
  updatedAt,
  label = 'الموقع الحالي',
}: {
  lat?: number | null;
  lng?: number | null;
  mapsUrl?: string | null;
  updatedAt?: string | null;
  label?: string;
}) {
  if (!isValidMapCoord(lat, lng) || lat == null || lng == null) {
    return (
      <span style={{ fontSize: 12, color: 'var(--adm-muted)' }}>لا موقع حديث</span>
    );
  }
  return (
    <a
      className="adm-btn adm-btn-sm adm-btn-primary"
      href={mapsUrl || googleMapsPinUrl(lat, lng)}
      target="_blank"
      rel="noopener noreferrer"
      style={{ textDecoration: 'none' }}
      title={updatedAt ? `آخر تحديث: ${formatAdminDateTime(updatedAt)}` : label}
    >
      {label}
    </a>
  );
}

const FILTERS: Array<{ key: OperatorFilter; label: string }> = [
  { key: 'all', label: 'الكل' },
  { key: 'pending', label: 'معلق' },
  { key: 'approved', label: 'معتمد' },
  { key: 'rejected', label: 'مرفوض' },
  { key: 'suspended', label: 'موقوف' },
];

type Props = {
  kind: OperatorKind;
};

export function OperatorsListPage({ kind }: Props) {
  const token = useAdminToken();
  const [q, setQ] = useState('');
  const [filter, setFilter] = useState<OperatorFilter>('all');
  const [page, setPage] = useState(1);
  const PAGE_SIZE = 15;
  const isDriver = kind === 'driver';

  const { data = [], isLoading } = useQuery<DriverSummary[] | CourierSummary[]>({
    queryKey: [isDriver ? 'drivers' : 'couriers'],
    queryFn: () => (isDriver ? loadDrivers(token) : loadCouriers(token)),
    refetchOnMount: 'always',
    refetchInterval: 15_000,
  });

  const filtered = useMemo(() => {
    let base = data.filter((row) => matchesOperatorFilter(row, filter));
    const hay = q.trim().toLowerCase();
    if (!hay) return base;
    return base.filter((row) => {
      const driver = row as DriverSummary;
      const courier = row as CourierSummary;
      const extra = isDriver
        ? `${driver.vehicle} ${driver.plate} ${driver.area}`
        : `${courier.homeAddress}`;
      return `${row.phone} ${row.name} ${extra}`.toLowerCase().includes(hay);
    });
  }, [data, filter, q, isDriver]);

  const pageRows = useMemo(() => {
    const offset = (page - 1) * PAGE_SIZE;
    return filtered.slice(offset, offset + PAGE_SIZE);
  }, [filtered, page]);

  const basePath = isDriver ? '/admin/drivers' : '/admin/couriers';
  const title = isDriver ? 'السائقون' : 'المندوبون';
  const registerLabel = isDriver ? 'تسجيل سائق' : 'تسجيل مندوب';

  return (
    <div>
      <div className="adm-page-header">
        <h1>{title}</h1>
        <Link to={`${basePath}/new`} className="adm-btn adm-btn-primary">
          + {registerLabel}
        </Link>
      </div>

      <div className="adm-card" style={{ marginBottom: 16 }}>
        <p style={{ margin: '0 0 12px', color: 'var(--adm-muted)', lineHeight: 1.7 }}>
          إدارة كاملة لكل {isDriver ? 'السائقين' : 'المندوبين'} — معلقين ومعتمدين ومرفوضين.
          للمعلقين فقط يمكنك أيضاً استخدام{' '}
          <Link to={`/admin/moderation/${kind === 'driver' ? 'drivers' : 'couriers'}`}>
            قسم الموافقات
          </Link>
          .
        </p>
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
          {FILTERS.map((item) => (
            <button
              key={item.key}
              type="button"
              className={`adm-btn ${filter === item.key ? 'adm-btn-primary' : 'adm-btn-secondary'}`}
              onClick={() => {
                setFilter(item.key);
                setPage(1);
              }}
            >
              {item.label}
            </button>
          ))}
        </div>
        <input
          className="adm-input"
          placeholder="بحث بالاسم أو الهاتف..."
          value={q}
          onChange={(e) => {
            setQ(e.target.value);
            setPage(1);
          }}
        />
      </div>

      {isLoading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : filtered.length === 0 ? (
        <div className="adm-card">
          <p style={{ margin: 0, color: 'var(--adm-muted)' }}>لا توجد نتائج.</p>
        </div>
      ) : (
        <div className="adm-table-wrap">
          <table className="adm-table">
            <thead>
              <tr>
                <th>الصورة</th>
                <th>الاسم</th>
                <th>الهاتف</th>
                <th>{isDriver ? 'المركبة / اللوحة' : 'العنوان'}</th>
                <th>الموقع</th>
                <th>الحالة</th>
                {!isDriver && <th>التقييم</th>}
                <th>تواصل</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              {pageRows.map((row) => (
                <tr key={row.phone}>
                  <td>
                    <OperatorAvatar row={row} />
                  </td>
                  <td>{row.name || '—'}</td>
                  <td dir="ltr">{row.phone}</td>
                  <td style={{ fontSize: '0.88rem', color: 'var(--adm-muted)' }}>
                    {isDriver ? (
                      <>
                        {(row as DriverSummary).vehicle || '—'} · {(row as DriverSummary).plate || '—'}
                      </>
                    ) : (
                      (row as CourierSummary).homeAddress || '—'
                    )}
                  </td>
                  <td>
                    {isDriver ? (
                      <OperatorLocationButton
                        lat={(row as DriverSummary).lastLat}
                        lng={(row as DriverSummary).lastLng}
                        mapsUrl={(row as DriverSummary).mapsUrl}
                        updatedAt={(row as DriverSummary).locationUpdatedAt}
                      />
                    ) : (
                      <OperatorLocationButton
                        lat={(row as CourierSummary).lastLat}
                        lng={(row as CourierSummary).lastLng}
                        mapsUrl={(row as CourierSummary).mapsUrl}
                        updatedAt={(row as CourierSummary).locationUpdatedAt}
                      />
                    )}
                  </td>
                  <td>
                    <ApprovalStatusBadge row={row} />
                  </td>
                  {!isDriver && (
                    <td>
                      {(row as CourierSummary).rating
                        ? `${(row as CourierSummary).rating?.toFixed(1) ?? '—'} (${(row as CourierSummary).ratingCount ?? 0})`
                        : '—'}
                    </td>
                  )}
                  <td>
                    <WhatsAppButton
                      phones={[row.contactPhone, row.phone]}
                      role={isDriver ? 'driver' : 'courier'}
                      displayName={row.name}
                    />
                  </td>
                  <td>
                    <Link
                      to={`${basePath}/${encodeURIComponent(row.phone)}`}
                      className="adm-btn adm-btn-secondary adm-btn-sm"
                    >
                      التفاصيل
                    </Link>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          <AdminPagination page={page} pageSize={PAGE_SIZE} total={filtered.length} onPageChange={setPage} />
        </div>
      )}
    </div>
  );
}
