import React, { useCallback, useEffect, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import {
  adminAssignTaxiCaptain,
  adminCancelTaxiTrip,
  adminCompleteTaxiTrip,
  adminRematchTaxiTrip,
  loadAdminTaxiCaptainLeaderboard,
  loadAdminTaxiTripById,
  loadAdminTaxiTripsFiltered,
  loadTaxiComplaints,
  loadTaxiDriversPushHealth,
  resolveTaxiComplaint,
} from '../../../admin-api';
import type {
  AdminTaxiCaptainStats,
  AdminTaxiComplaint,
  AdminTaxiTrip,
} from '../../../admin-types';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import { AdminPagination } from '../../components/AdminPagination';
import { formatAdminDateTime, formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';
import { buildWhatsAppUrl } from '../../utils/whatsapp';
import { MapPin, Navigation, Route } from 'lucide-react';
import { AssignTaxiCaptainModal } from './AssignTaxiCaptainModal';
import { CreateTaxiRequestModal } from './CreateTaxiRequestModal';

// الكابتن المستهدف لزر «تحويل مباشر» — يتحول الطلب إليه كمقبول بضغطة واحدة.
const DIRECT_ASSIGN_CAPTAIN = '+9647714520553';

const TRIGGER_LABELS: Record<string, string> = {
  create: 'تكسي تلفوني',
  transfer: 'تحويل الرحلة',
  admin_assign: 'تعيين من الإدارة',
  admin_reassign: 'تحويل كابتن من الإدارة',
  admin_rematch: 'إعادة إرسال من الإدارة',
  reject_rematch: 'بحث بديل بعد الرفض',
};

const TIER_LABELS: Record<string, string> = {
  nearby: 'قريب',
  active_online: 'متصل الآن',
  fallback_type: 'نوع بديل',
};

const DELIVERY_LABELS: Record<string, string> = {
  attempted: 'تم الإرسال',
  no_token: 'بدون توكن',
};

const TAXI_TYPE_LABELS: Record<string, string> = {
  economic: 'اقتصادي',
  starx11: 'ستاركس 11',
  wazz: 'واز',
  tuktuk: 'تكتك',
};

const TRIP_VIEW_CHIPS: Array<{ value: string; label: string }> = [
  { value: 'active', label: 'مباشرة' },
  { value: 'completed', label: 'مكتملة' },
  { value: 'cancelled', label: 'ملغاة' },
  { value: '', label: 'الكل' },
];

type TripStatsPeriod = 'today' | 'yesterday' | 'week' | 'month' | 'all';

const TRIP_PERIOD_CHIPS: Array<{ value: TripStatsPeriod; label: string }> = [
  { value: 'today', label: 'اليوم' },
  { value: 'yesterday', label: 'أمس' },
  { value: 'week', label: 'آخر 7 أيام' },
  { value: 'month', label: 'هذا الشهر' },
  { value: 'all', label: 'الكل' },
];

const PERIOD_LABELS: Record<TripStatsPeriod, string> = {
  today: 'اليوم',
  yesterday: 'أمس',
  week: 'آخر 7 أيام',
  month: 'هذا الشهر',
  all: 'كل الوقت',
};

type TaxiTripStats = {
  period: TripStatsPeriod;
  total: number;
  tripsToday: number;
  tripsYesterday?: number;
  pending: number;
  pendingInPeriod: number;
  active: number;
  activeLive: number;
  completed: number;
  cancelled: number;
  completedFareTotal: number;
  avgCompletedFare: number;
  completionRate: number;
  cancelRate: number;
  cancelledByCustomer: number;
  cancelledByDriver: number;
  cancelledByAdmin: number;
  settled: number;
};

const EMPTY_TRIP_STATS: TaxiTripStats = {
  period: 'today',
  total: 0,
  tripsToday: 0,
  pending: 0,
  pendingInPeriod: 0,
  active: 0,
  activeLive: 0,
  completed: 0,
  cancelled: 0,
  completedFareTotal: 0,
  avgCompletedFare: 0,
  completionRate: 0,
  cancelRate: 0,
  cancelledByCustomer: 0,
  cancelledByDriver: 0,
  cancelledByAdmin: 0,
  settled: 0,
};

const TRIP_STATUS_ACTIVE = new Set([
  'pending',
  'accepted',
  'on_way',
  'arrived',
  'picked_up',
  'in_progress',
  'cancel_requested',
  'return_waiting',
  'return_on_way',
  'return_arrived',
]);

function taxiStatusBadge(statusKey?: string, statusAr?: string) {
  const s = statusKey || '';
  const label = statusAr || s || '—';
  if (s === 'completed' || s === 'done') {
    return <span className="adm-badge adm-badge-success">{label}</span>;
  }
  if (s === 'cancelled' || s === 'cancel_requested') {
    return <span className="adm-badge adm-badge-danger">{label}</span>;
  }
  if (TRIP_STATUS_ACTIVE.has(s)) {
    return <span className="adm-badge adm-badge-warning">{label}</span>;
  }
  return <span className="adm-badge adm-badge-muted">{label}</span>;
}

function phoneDigits(value?: string | null) {
  return String(value || '').replace(/\D/g, '').slice(-10);
}

/** وصف نوع الرحلة: ذهاب فقط / ذهاب وعودة / مفتوحة / توصيل بازار. */
function tripKindLabel(trip: AdminTaxiTrip): string {
  const serviceKind = String(trip.serviceKind || '').trim();
  const tripType = String(trip.tripType || '').trim();
  if (serviceKind === 'taxi_delivery') return 'توصيل بازار';
  if (tripType === 'bazaar_round_trip') return 'ذهاب وعودة';
  if (trip.isRoundTrip === true || tripType === 'round_trip') return 'ذهاب وعودة';
  if (serviceKind === 'open_trip' || tripType === 'open') return 'رحلة مفتوحة';
  return 'ذهاب فقط';
}

function phonesMatch(a?: string | null, b?: string | null) {
  const left = phoneDigits(a);
  const right = phoneDigits(b);
  return Boolean(left && right && left === right);
}

function isValidMapCoord(lat?: number | null, lng?: number | null) {
  const a = Number(lat);
  const b = Number(lng);
  return Number.isFinite(a) && Number.isFinite(b) && Math.abs(a) > 0.0001 && Math.abs(b) > 0.0001;
}

function googleMapsPinUrl(lat: number, lng: number) {
  return `https://www.google.com/maps?q=${lat},${lng}`;
}

function googleMapsDirUrl(
  pickupLat: number,
  pickupLng: number,
  dropoffLat: number,
  dropoffLng: number,
) {
  return `https://www.google.com/maps/dir/?api=1&origin=${pickupLat},${pickupLng}&destination=${dropoffLat},${dropoffLng}&travelmode=driving`;
}

function TripMapsLinks({ trip }: { trip: AdminTaxiTrip }) {
  const pickupOk = isValidMapCoord(trip.pickupLat, trip.pickupLng);
  const dropoffOk = isValidMapCoord(trip.dropoffLat, trip.dropoffLng);
  if (!pickupOk && !dropoffOk) {
    return (
      <span style={{ display: 'block', fontSize: 11, color: 'var(--adm-muted)', marginTop: 4 }}>
        لا توجد إحداثيات محفوظة
      </span>
    );
  }

  const pickupLat = Number(trip.pickupLat);
  const pickupLng = Number(trip.pickupLng);
  const dropoffLat = Number(trip.dropoffLat);
  const dropoffLng = Number(trip.dropoffLng);

  return (
    <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap', marginTop: 6 }}>
      {pickupOk && dropoffOk && (
        <a
          className="adm-btn adm-btn-sm adm-btn-primary"
          href={googleMapsDirUrl(pickupLat, pickupLng, dropoffLat, dropoffLng)}
          target="_blank"
          rel="noopener noreferrer"
          title="فتح نقطة الانطلاق والوصول معاً على خرائط Google"
          style={{ textDecoration: 'none' }}
        >
          <Route size={14} />
          المسار
        </a>
      )}
      {pickupOk && (
        <a
          className="adm-btn adm-btn-sm adm-btn-secondary"
          href={googleMapsPinUrl(pickupLat, pickupLng)}
          target="_blank"
          rel="noopener noreferrer"
          title={`الانطلاق: ${pickupLat.toFixed(6)}, ${pickupLng.toFixed(6)}`}
          style={{ textDecoration: 'none' }}
        >
          <Navigation size={14} />
          الانطلاق
        </a>
      )}
      {dropoffOk && (
        <a
          className="adm-btn adm-btn-sm adm-btn-secondary"
          href={googleMapsPinUrl(dropoffLat, dropoffLng)}
          target="_blank"
          rel="noopener noreferrer"
          title={`الوصول: ${dropoffLat.toFixed(6)}, ${dropoffLng.toFixed(6)}`}
          style={{ textDecoration: 'none' }}
        >
          <MapPin size={14} />
          الوصول
        </a>
      )}
    </div>
  );
}

function whatsappHref(phone?: string | null, requestNumber?: string) {
  const message = requestNumber
    ? `السلام عليكم، بخصوص طلب التكسي ${requestNumber}.`
    : 'السلام عليكم.';
  return buildWhatsAppUrl(phone, message);
}

function WhatsAppButton({
  phone,
  requestNumber,
  label,
  iconOnly = false,
}: {
  phone?: string | null;
  requestNumber?: string;
  label: string;
  iconOnly?: boolean;
}) {
  const href = whatsappHref(phone, requestNumber);
  if (!href) return null;
  return (
    <a
      href={href}
      target="_blank"
      rel="noreferrer"
      title={label}
      style={{
        display: 'inline-flex',
        alignItems: 'center',
        justifyContent: 'center',
        gap: 4,
        padding: iconOnly ? '3px' : '2px 8px',
        borderRadius: 6,
        fontSize: 11,
        fontWeight: 700,
        color: '#fff',
        background: '#25D366',
        textDecoration: 'none',
        whiteSpace: 'nowrap',
      }}
    >
      <svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor" aria-hidden>
        <path d="M17.472 14.382c-.297-.149-1.758-.867-2.03-.967-.273-.099-.471-.148-.67.15-.197.297-.767.966-.94 1.164-.173.199-.347.223-.644.075-.297-.15-1.255-.463-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.297-.347.446-.52.149-.174.198-.298.297-.497.1-.198.05-.371-.025-.52-.075-.149-.669-1.612-.916-2.207-.242-.579-.487-.5-.669-.51-.173-.008-.371-.01-.57-.01-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.096 3.2 5.077 4.487.709.306 1.262.489 1.694.625.712.227 1.36.195 1.871.118.571-.085 1.758-.719 2.006-1.413.248-.694.248-1.289.173-1.413-.074-.124-.272-.198-.57-.347m-5.421 7.403h-.004a9.87 9.87 0 01-5.031-1.378l-.361-.214-3.741.982.998-3.648-.235-.374a9.86 9.86 0 01-1.51-5.26c.001-5.45 4.436-9.884 9.888-9.884 2.64 0 5.122 1.03 6.988 2.898a9.825 9.825 0 012.893 6.994c-.003 5.45-4.437 9.884-9.885 9.884m8.413-18.297A11.815 11.815 0 0012.05 0C5.495 0 .16 5.335.157 11.892c0 2.096.547 4.142 1.588 5.945L.057 24l6.305-1.654a11.882 11.882 0 005.683 1.448h.005c6.554 0 11.89-5.335 11.893-11.893a11.821 11.821 0 00-3.48-8.413z" />
      </svg>
      {!iconOnly && label}
    </a>
  );
}

const TABS = [
  ['trips', 'الرحلات'],
  ['captains', 'أفضل الكباتن'],
  ['complaints', 'الشكاوى'],
  ['push', 'مراقبة الإشعارات'],
] as const;

type TabKey = (typeof TABS)[number][0];

export function TaxiOpsPage() {
  const token = useAdminToken();
  const { role } = useAuth();
  const canOperate =
    role === 'super_admin' || role === 'admin' || role === 'moderator' || role === 'support';
  const [params] = useSearchParams();
  const [tab, setTab] = useState<TabKey>('trips');
  const [trips, setTrips] = useState<AdminTaxiTrip[]>([]);
  const [tripsPage, setTripsPage] = useState(1);
  const [tripsTotal, setTripsTotal] = useState(0);
  const [tripStats, setTripStats] = useState<TaxiTripStats>(EMPTY_TRIP_STATS);
  const TRIPS_PAGE_SIZE = 10;
  const [captains, setCaptains] = useState<AdminTaxiCaptainStats[]>([]);
  const [captainPeriod, setCaptainPeriod] = useState<'today' | 'week' | 'month'>('month');
  const [complaints, setComplaints] = useState<AdminTaxiComplaint[]>([]);
  const [complaintsPage, setComplaintsPage] = useState(1);
  const [complaintsTotal, setComplaintsTotal] = useState(0);
  const [status, setStatus] = useState(() => {
    if (params.get('id')) return '';
    return params.get('status') || 'active';
  });
  const [statsPeriod, setStatsPeriod] = useState<TripStatsPeriod>(() => {
    const raw = params.get('period') || 'today';
    if (
      raw === 'today' ||
      raw === 'yesterday' ||
      raw === 'month' ||
      raw === 'all' ||
      raw === 'week'
    ) {
      return raw;
    }
    return 'today';
  });
  const [phone, setPhone] = useState(params.get('phone') || '');
  const [requestId, setRequestId] = useState(params.get('id') || '');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [busyId, setBusyId] = useState('');
  const [assignTrip, setAssignTrip] = useState<AdminTaxiTrip | null>(null);
  const [showCreateTrip, setShowCreateTrip] = useState(false);
  const [expandedTripId, setExpandedTripId] = useState('');

  const applyTripStatus = useCallback((nextStatus: string) => {
    setStatus(nextStatus);
    setTripsPage(1);
  }, []);

  const applyStatsPeriod = useCallback((nextPeriod: TripStatsPeriod) => {
    setStatsPeriod(nextPeriod);
    setTripsPage(1);
  }, []);
  const [pushHealth, setPushHealth] = useState<{
    onlineCount: number;
    missingPushCount: number;
    missing: Array<{
      phone: string;
      name: string;
      taxiType: string;
      updatedAt: string | null;
      tokenCount: number;
      platforms: string[];
    }>;
    online: Array<{
      phone: string;
      name: string;
      taxiType: string;
      updatedAt: string | null;
      hasPushToken: boolean;
      tokenCount: number;
      platforms: string[];
    }>;
  } | null>(null);

  const [statsLoading, setStatsLoading] = useState(false);
  const tripsLoadGenRef = React.useRef(0);

  const refreshTrips = useCallback(
    async (pageOverride?: number) => {
      if (!token) return;
      const targetPage = pageOverride ?? tripsPage;
      const loadGen = ++tripsLoadGenRef.current;
      setLoading(true);
      setError('');
      const shared = {
        status: status || undefined,
        phone: phone || undefined,
        requestId: requestId || undefined,
        period: statsPeriod,
      };
      try {
        // 1) القائمة أولاً — بدون إحصاءات ولا سجلات إشعارات.
        const listResult = await loadAdminTaxiTripsFiltered(token, {
          ...shared,
          page: targetPage,
          limit: TRIPS_PAGE_SIZE,
          includeStats: false,
        });
        if (loadGen !== tripsLoadGenRef.current) return;
        if (listResult.deferred) {
          setError(
            listResult.message ||
              'الخادم مشغول حالياً وتعذّر جلب رحلات التكسي. حدّث الصفحة بعد لحظات.',
          );
        }
        setTrips(listResult.items || []);
        setTripsTotal(Number(listResult.total) || 0);
        if (listResult.page !== tripsPage) setTripsPage(listResult.page);
        setLoading(false);

        // 2) الإحصاءات في الخلفية — الصفحة تظهر فوراً بعد القائمة.
        setStatsLoading(true);
        try {
          const statsResult = await loadAdminTaxiTripsFiltered(token, {
            ...shared,
            page: 1,
            limit: 1,
            statsOnly: true,
          });
          if (loadGen !== tripsLoadGenRef.current) return;
          if (statsResult.stats) {
            setTripStats({
              ...EMPTY_TRIP_STATS,
              ...statsResult.stats,
              period: (statsResult.stats.period as TripStatsPeriod) || statsPeriod,
            });
          }
        } catch (statsErr: unknown) {
          if (loadGen !== tripsLoadGenRef.current) return;
          console.warn('taxi stats load failed:', statsErr);
        } finally {
          if (loadGen === tripsLoadGenRef.current) setStatsLoading(false);
        }
      } catch (e: unknown) {
        if (loadGen !== tripsLoadGenRef.current) return;
        setError(e instanceof Error ? e.message : 'تعذّر تحميل الرحلات');
        setLoading(false);
        setStatsLoading(false);
      }
    },
    [token, status, phone, requestId, tripsPage, statsPeriod],
  );

  const toggleTripExpand = useCallback(
    async (trip: AdminTaxiTrip) => {
      if (expandedTripId === trip.id) {
        setExpandedTripId('');
        return;
      }
      setExpandedTripId(trip.id);
      const hasAudit =
        Array.isArray(trip.driverPushAudit) && trip.driverPushAudit.length > 0;
      if (hasAudit || !token) return;
      try {
        const full = await loadAdminTaxiTripById(token, trip.id);
        if (!full?.driverPushAudit) return;
        setTrips((prev) =>
          prev.map((row) =>
            row.id === trip.id
              ? { ...row, driverPushAudit: full.driverPushAudit }
              : row,
          ),
        );
      } catch (err) {
        console.warn('taxi push audit load failed:', err);
      }
    },
    [expandedTripId, token],
  );

  const refreshCaptains = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    setError('');
    try {
      const result = await loadAdminTaxiCaptainLeaderboard(token, {
        period: captainPeriod,
        limit: 40,
      });
      setCaptains(result.items);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل ترتيب الكباتن');
    } finally {
      setLoading(false);
    }
  }, [token, captainPeriod]);

  const refreshComplaints = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    setError('');
    try {
      const result = await loadTaxiComplaints(token, complaintsPage, 25);
      setComplaints(result.items);
      setComplaintsTotal(result.total);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل الشكاوى');
    } finally {
      setLoading(false);
    }
  }, [token, complaintsPage]);

  const refreshPushHealth = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    setError('');
    try {
      setPushHealth(await loadTaxiDriversPushHealth(token));
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل مراقبة الإشعارات');
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    if (tab === 'trips') void refreshTrips();
    if (tab === 'captains') void refreshCaptains();
    if (tab === 'complaints') void refreshComplaints();
    if (tab === 'push') void refreshPushHealth();
  }, [tab, refreshTrips, refreshCaptains, refreshComplaints, refreshPushHealth]);

  async function run(tripId: string, fn: () => Promise<unknown>, after: () => Promise<void>) {
    setBusyId(tripId);
    try {
      await fn();
      await after();
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'فشلت العملية');
    } finally {
      setBusyId('');
    }
  }

  return (
    <div>
      <div className="adm-page-header" style={{ display: 'flex', alignItems: 'center', gap: 12, flexWrap: 'wrap' }}>
        <h1 style={{ margin: 0, flex: 1 }}>تشغيل التكسي</h1>
        {canOperate && (
          <button
            type="button"
            className="adm-btn adm-btn-primary"
            onClick={() => setShowCreateTrip(true)}
          >
            طلب باسم زبون
          </button>
        )}
      </div>

      <div
        style={{
          display: 'flex',
          gap: 6,
          marginBottom: 16,
          flexWrap: 'nowrap',
          alignItems: 'center',
          overflowX: 'auto',
          borderBottom: '1px solid var(--adm-border)',
          paddingBottom: 10,
        }}
      >
        {TABS.map(([key, label]) => (
          <button
            key={key}
            type="button"
            className={`adm-btn adm-btn-sm${tab === key ? ' adm-btn-primary' : ''}`}
            style={{ flexShrink: 0 }}
            onClick={() => setTab(key)}
          >
            {label}
          </button>
        ))}
        {tab === 'trips' && (
          <>
            <span
              style={{
                fontSize: 13,
                color: 'var(--adm-muted)',
                marginInlineStart: 8,
                flexShrink: 0,
              }}
            >
              الفترة:
            </span>
            {TRIP_PERIOD_CHIPS.map((chip) => (
              <button
                key={chip.value}
                type="button"
                className={`adm-btn adm-btn-sm${statsPeriod === chip.value ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
                style={{ flexShrink: 0 }}
                onClick={() => applyStatsPeriod(chip.value)}
              >
                {chip.label}
              </button>
            ))}
          </>
        )}
      </div>

      {error && <p className="adm-error">{error}</p>}

      {tab === 'trips' && (
        <>
          <div
            style={{
              display: 'grid',
              gridTemplateColumns: 'repeat(7, minmax(0, 1fr))',
              gap: 8,
              marginBottom: 12,
              overflowX: 'auto',
            }}
          >
            <button
              type="button"
              className="adm-card"
              style={{
                textAlign: 'right',
                cursor: 'pointer',
                minWidth: 0,
                padding: '10px 12px',
                border: status === '' ? '2px solid var(--adm-brand)' : undefined,
              }}
              onClick={() => applyTripStatus('')}
            >
              <div className="adm-stat-value" style={{ fontSize: 22 }}>
                {statsLoading ? '…' : formatAdminNumber(tripStats.total)}
              </div>
              <div className="adm-stat-label" style={{ fontSize: 11, lineHeight: 1.35 }}>
                إجمالي الرحلات — {PERIOD_LABELS[statsPeriod]}
              </div>
            </button>
            <button
              type="button"
              className="adm-card"
              style={{
                textAlign: 'right',
                cursor: 'pointer',
                minWidth: 0,
                padding: '10px 12px',
                border: status === 'completed' ? '2px solid var(--adm-brand)' : undefined,
              }}
              onClick={() => applyTripStatus('completed')}
            >
              <div className="adm-stat-value" style={{ fontSize: 22 }}>
                {statsLoading ? '…' : formatAdminNumber(tripStats.completed)}
              </div>
              <div className="adm-stat-label" style={{ fontSize: 11, lineHeight: 1.35 }}>
                مكتملة — {PERIOD_LABELS[statsPeriod]}
              </div>
            </button>
            <button
              type="button"
              className="adm-card"
              style={{
                textAlign: 'right',
                cursor: 'pointer',
                minWidth: 0,
                padding: '10px 12px',
                border: status === 'cancelled' ? '2px solid var(--adm-brand)' : undefined,
              }}
              onClick={() => applyTripStatus('cancelled')}
            >
              <div className="adm-stat-value" style={{ fontSize: 22 }}>
                {statsLoading ? '…' : formatAdminNumber(tripStats.cancelled)}
              </div>
              <div className="adm-stat-label" style={{ fontSize: 11, lineHeight: 1.35 }}>
                ملغاة — {PERIOD_LABELS[statsPeriod]}
              </div>
            </button>
            <button
              type="button"
              className="adm-card"
              style={{
                textAlign: 'right',
                cursor: 'pointer',
                minWidth: 0,
                padding: '10px 12px',
                border: status === 'active' ? '2px solid var(--adm-brand)' : undefined,
              }}
              onClick={() => applyTripStatus('active')}
            >
              <div className="adm-stat-value" style={{ fontSize: 22 }}>
                {statsLoading
                  ? '…'
                  : formatAdminNumber(tripStats.pending + tripStats.active)}
              </div>
              <div className="adm-stat-label" style={{ fontSize: 11, lineHeight: 1.35 }}>
                نشطة الآن (حية)
              </div>
            </button>
            <button
              type="button"
              className="adm-card"
              style={{
                textAlign: 'right',
                cursor: 'pointer',
                minWidth: 0,
                padding: '10px 12px',
                border: status === 'pending' ? '2px solid var(--adm-brand)' : undefined,
              }}
              onClick={() => applyTripStatus('pending')}
            >
              <div className="adm-stat-value" style={{ fontSize: 22 }}>
                {statsLoading ? '…' : formatAdminNumber(tripStats.pending)}
              </div>
              <div className="adm-stat-label" style={{ fontSize: 11, lineHeight: 1.35 }}>
                بانتظار موافقة
              </div>
            </button>
            <button
              type="button"
              className="adm-card"
              style={{
                textAlign: 'right',
                cursor: 'pointer',
                minWidth: 0,
                padding: '10px 12px',
                border:
                  statsPeriod === 'today' && status === ''
                    ? '2px solid var(--adm-brand)'
                    : undefined,
              }}
              onClick={() => {
                applyStatsPeriod('today');
                applyTripStatus('');
              }}
            >
              <div className="adm-stat-value" style={{ fontSize: 22 }}>
                {statsLoading ? '…' : formatAdminNumber(tripStats.tripsToday)}
              </div>
              <div className="adm-stat-label" style={{ fontSize: 11, lineHeight: 1.35 }}>
                رحلات اليوم
              </div>
            </button>
            <button
              type="button"
              className="adm-card"
              style={{
                textAlign: 'right',
                cursor: 'pointer',
                minWidth: 0,
                padding: '10px 12px',
                border:
                  statsPeriod === 'yesterday' && status === ''
                    ? '2px solid var(--adm-brand)'
                    : undefined,
              }}
              onClick={() => {
                applyStatsPeriod('yesterday');
                applyTripStatus('');
              }}
            >
              <div className="adm-stat-value" style={{ fontSize: 22 }}>
                {statsLoading ? '…' : formatAdminNumber(tripStats.tripsYesterday ?? 0)}
              </div>
              <div className="adm-stat-label" style={{ fontSize: 11, lineHeight: 1.35 }}>
                رحلات أمس
              </div>
            </button>
            <div className="adm-card" style={{ minWidth: 0, padding: '10px 12px' }}>
              <div className="adm-stat-value" style={{ fontSize: 22 }}>
                {statsLoading ? '…' : formatAdminNumber(tripStats.active)}
              </div>
              <div className="adm-stat-label" style={{ fontSize: 11, lineHeight: 1.35 }}>
                قيد التنفيذ الآن
              </div>
            </div>
          </div>

          <div
            style={{
              display: 'flex',
              gap: 6,
              marginBottom: 12,
              flexWrap: 'wrap',
            }}
          >
            {TRIP_VIEW_CHIPS.map((chip) => (
              <button
                key={chip.value || 'all'}
                type="button"
                className={`adm-btn adm-btn-sm${status === chip.value ? ' adm-btn-primary' : ' adm-btn-secondary'}`}
                onClick={() => applyTripStatus(chip.value)}
              >
                {chip.label}
                {chip.value === 'active'
                  ? ` (${formatAdminNumber(tripStats.pending + tripStats.active)})`
                  : ''}
                {chip.value === 'completed' ? ` (${formatAdminNumber(tripStats.completed)})` : ''}
                {chip.value === 'cancelled' ? ` (${formatAdminNumber(tripStats.cancelled)})` : ''}
                {chip.value === '' ? ` (${formatAdminNumber(tripStats.total)})` : ''}
              </button>
            ))}
          </div>

          <div
            className="adm-card"
            style={{
              marginBottom: 16,
              display: 'flex',
              gap: 8,
              flexWrap: 'nowrap',
              alignItems: 'center',
              overflowX: 'auto',
            }}
          >
            <input
              className="adm-input"
              placeholder="هاتف"
              value={phone}
              onChange={(e) => setPhone(e.target.value)}
              dir="ltr"
              style={{ flex: '1 1 0', minWidth: 120 }}
            />
            <input
              className="adm-input"
              placeholder="معرف الرحلة"
              value={requestId}
              onChange={(e) => setRequestId(e.target.value)}
              dir="ltr"
              style={{ flex: '1 1 0', minWidth: 120 }}
            />
            <select
              className="adm-input"
              value={status}
              onChange={(e) => applyTripStatus(e.target.value)}
              style={{ flex: '1 1 0', minWidth: 160 }}
            >
              <option value="active">مباشرة (كل النشطة)</option>
              <option value="">كل الحالات</option>
              <option value="pending">بانتظار</option>
              <option value="accepted">مقبولة</option>
              <option value="on_way">في الطريق</option>
              <option value="arrived">وصل</option>
              <option value="picked_up">في الرحلة</option>
              <option value="completed">مكتملة</option>
              <option value="cancelled">ملغاة</option>
            </select>
            <button
              type="button"
              className="adm-btn adm-btn-primary"
              style={{ flexShrink: 0 }}
              onClick={() => {
                setTripsPage(1);
                void refreshTrips(1);
              }}
            >
              بحث
            </button>
          </div>

          <p style={{ margin: '0 0 12px', color: 'var(--adm-muted)', fontSize: 13 }}>
            الفترة المعتمدة: {PERIOD_LABELS[statsPeriod]} (إنشاء أو تحديث أو إكمال ضمن الفترة).{' '}
            {status === 'active' && 'عرض الرحلات النشطة فقط (بانتظار + قيد التنفيذ).'}
            {status === 'completed' && `عرض الرحلات المكتملة ضمن ${PERIOD_LABELS[statsPeriod]}.`}
            {status === 'cancelled' && `عرض الرحلات الملغاة ضمن ${PERIOD_LABELS[statsPeriod]}.`}
            {status === '' &&
              `عرض كل الحالات ضمن ${PERIOD_LABELS[statsPeriod]}${
                statsPeriod === 'today'
                  ? ' (+ الرحلات الجارية الأقدم، وتُوسم بـ«نشطة — خارج الفترة»)'
                  : ''
              }.`}
            {status === 'pending' && 'عرض الرحلات بانتظار موافقة كابتن.'}
            {status &&
              !['active', 'completed', 'cancelled', 'pending', ''].includes(status) &&
              'تصفية حسب الحالة المحددة.'}
          </p>

          {loading ? (
            <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
          ) : (
            <div className="adm-card adm-table-wrap">
              <table className="adm-table">
                <thead>
                  <tr>
                    <th>الوقت</th>
                    <th>الرحلة</th>
                    <th>الأطراف</th>
                    <th>المسار</th>
                    <th>الحالة</th>
                    <th>الأجرة</th>
                    <th>الإشعارات</th>
                    <th>إجراءات</th>
                  </tr>
                </thead>
                <tbody>
                  {trips.map((t) => {
                    const audit = Array.isArray(t.driverPushAudit) ? t.driverPushAudit : [];
                    const targetTotal = audit.reduce(
                      (sum, wave) => sum + Number(wave.targetCount || 0),
                      0,
                    );
                    const expanded = expandedTripId === t.id;
                    return (
                      <React.Fragment key={t.id}>
                        <tr>
                          <td dir="ltr" style={{ whiteSpace: 'nowrap', fontSize: 12 }}>
                            <div>{formatAdminDateTime(t.createdAt || t.acceptedAt)}</div>
                            {t.updatedAt &&
                              t.createdAt &&
                              t.updatedAt !== t.createdAt && (
                                <div
                                  style={{
                                    marginTop: 2,
                                    fontSize: 11,
                                    color: 'var(--adm-muted)',
                                  }}
                                  title="آخر تحديث للرحلة"
                                >
                                  تحديث: {formatAdminDateTime(t.updatedAt)}
                                </div>
                              )}
                            {t.periodOutside && (
                              <span
                                className="adm-badge adm-badge-muted"
                                style={{
                                  marginTop: 4,
                                  background: 'rgba(245, 160, 29, 0.15)',
                                  color: '#B26A00',
                                }}
                                title="رحلة جارية أقدم من الفترة المحددة — أُبقيت ظاهرة لأنها لم تُغلق بعد"
                              >
                                نشطة — خارج الفترة
                              </span>
                            )}
                          </td>
                          <td>
                            <div dir="ltr">{t.requestNumber || t.id.slice(0, 8)}</div>
                            <span className="adm-badge adm-badge-muted" style={{ marginTop: 4 }}>
                              {TAXI_TYPE_LABELS[t.taxiType] || t.taxiType || '—'}
                            </span>
                            <span
                              className="adm-badge adm-badge-muted"
                              style={{
                                marginTop: 4,
                                marginRight: 4,
                                background: 'rgba(20, 91, 102, 0.1)',
                                color: 'var(--adm-brand)',
                              }}
                            >
                              {tripKindLabel(t)}
                            </span>
                          </td>
                          <td>
                            <div style={{ fontSize: 13, fontWeight: 700, marginBottom: 2 }}>
                              {t.customerName || 'زبون'}
                            </div>
                            <div style={{ display: 'flex', alignItems: 'center', gap: 4 }}>
                              <span dir="ltr" style={{ fontSize: 12 }}>
                                {t.customerPhone || '—'}
                              </span>
                              <WhatsAppButton
                                phone={t.customerPhone}
                                requestNumber={t.requestNumber}
                                label="مراسلة الزبون"
                                iconOnly
                              />
                            </div>
                            <div style={{ display: 'flex', alignItems: 'center', gap: 4, marginTop: 2 }}>
                              <span dir="ltr" style={{ fontSize: 12 }}>
                                {t.driverName || t.driverPhone || '—'}
                              </span>
                              <WhatsAppButton
                                phone={t.driverPhone}
                                requestNumber={t.requestNumber}
                                label="مراسلة الكابتن"
                                iconOnly
                              />
                            </div>
                          </td>
                          <td style={{ maxWidth: 280 }}>
                            <span
                              style={{
                                display: 'block',
                                whiteSpace: 'nowrap',
                                overflow: 'hidden',
                                textOverflow: 'ellipsis',
                              }}
                              title={`${t.pickupAddress} ← ${t.dropoffAddress}`}
                            >
                              {t.pickupAddress} ← {t.dropoffAddress}
                            </span>
                            <TripMapsLinks trip={t} />
                          </td>
                          <td>
                            {taxiStatusBadge(t.statusKey, t.statusAr)}
                            {t.statusKey === 'cancelled' && t.cancelledBy && (
                              <div style={{ fontSize: 11, color: 'var(--adm-danger)', marginTop: 4 }}>
                                {t.cancelledBy === 'driver'
                                  ? 'ألغاها الكابتن'
                                  : t.cancelledBy === 'customer'
                                    ? 'ألغاها الزبون'
                                    : t.cancelledBy === 'admin'
                                      ? 'ألغتها الإدارة'
                                      : 'إلغاء تلقائي'}
                                {t.cancellationReason ? ` — ${t.cancellationReason}` : ''}
                              </div>
                            )}
                          </td>
                          <td style={{ whiteSpace: 'nowrap' }}>{formatAdminMoney(t.fare)}</td>
                          <td>
                            {audit.length > 0 ? (
                              <button
                                type="button"
                                className="adm-btn adm-btn-sm"
                                onClick={() => void toggleTripExpand(t)}
                                title="سجل الإشعارات"
                              >
                                سجل {targetTotal} {expanded ? '▲' : '▼'}
                              </button>
                            ) : (
                              <span style={{ color: 'var(--adm-muted)', fontSize: 12 }}>—</span>
                            )}
                          </td>
                          <td>
                            {canOperate ? (
                              t.statusKey === 'completed' ||
                              t.statusKey === 'done' ||
                              t.statusKey === 'cancelled' ? (
                                <span style={{ color: 'var(--adm-muted)', fontSize: 12 }}>
                                  —
                                </span>
                              ) : (
                            <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap' }}>
                              <button
                                type="button"
                                className="adm-btn adm-btn-sm adm-btn-primary"
                                style={{
                                  background: '#0b6b3a',
                                  borderColor: '#0b6b3a',
                                  color: '#fff',
                                }}
                                disabled={busyId === t.id}
                                onClick={() => {
                                  const ok = window.confirm(
                                    `تحويل الرحلة ${t.requestNumber || t.id.slice(0, 8)} مباشرة إلى الكابتن كاظم (07714520553) كمقبولة؟`,
                                  );
                                  if (!ok) return;
                                  void run(
                                    t.id,
                                    () =>
                                      adminAssignTaxiCaptain(token, t.id, {
                                        driverPhone: DIRECT_ASSIGN_CAPTAIN,
                                      }),
                                    refreshTrips,
                                  );
                                }}
                              >
                                تحويل للكابتن كاظم
                              </button>
                              <button
                                type="button"
                                className="adm-btn adm-btn-sm adm-btn-primary"
                                disabled={busyId === t.id}
                                onClick={() => setAssignTrip(t)}
                              >
                                {t.driverPhone || t.driverName ? 'تغيير الكابتن' : 'تعيين كابتن'}
                              </button>
                              <button
                                type="button"
                                className="adm-btn adm-btn-sm"
                                disabled={busyId === t.id}
                                onClick={() =>
                                  void run(t.id, () => adminCompleteTaxiTrip(token, t.id), refreshTrips)
                                }
                              >
                                إكمال
                              </button>
                              <button
                                type="button"
                                className="adm-btn adm-btn-sm"
                                style={{ color: 'var(--adm-danger)' }}
                                disabled={busyId === t.id}
                                onClick={() => {
                                  const reason = window.prompt('سبب الإلغاء') || '';
                                  if (!reason) return;
                                  void run(
                                    t.id,
                                    () => adminCancelTaxiTrip(token, t.id, reason),
                                    refreshTrips,
                                  );
                                }}
                              >
                                إلغاء
                              </button>
                            </div>
                              )
                            ) : (
                              <span style={{ color: 'var(--adm-muted)', fontSize: 12 }}>عرض فقط</span>
                            )}
                          </td>
                        </tr>
                        {expanded && (
                          <tr>
                            <td colSpan={8} style={{ background: 'rgba(0,0,0,0.02)' }}>
                              <div
                                style={{
                                  marginBottom: 8,
                                  fontSize: 12,
                                  color: 'var(--adm-muted)',
                                  lineHeight: 1.6,
                                }}
                              >
                                المسار: {t.pickupAddress} ← {t.dropoffAddress}
                                {t.customerPhone ? ` · الزبون: ${t.customerName ? t.customerName + ' (' : ''}${t.customerPhone}${t.customerName ? ')' : ''}` : ''}
                                {t.driverPhone ? ` · الكابتن: ${t.driverPhone}` : ''}
                                {isValidMapCoord(t.pickupLat, t.pickupLng) ? (
                                  <>
                                    <br />
                                    الانطلاق: {Number(t.pickupLat).toFixed(6)},{' '}
                                    {Number(t.pickupLng).toFixed(6)}
                                  </>
                                ) : null}
                                {isValidMapCoord(t.dropoffLat, t.dropoffLng) ? (
                                  <>
                                    <br />
                                    الوصول: {Number(t.dropoffLat).toFixed(6)},{' '}
                                    {Number(t.dropoffLng).toFixed(6)}
                                  </>
                                ) : null}
                                <TripMapsLinks trip={t} />
                              </div>
                              {audit.map((wave) => (
                                <div key={wave.id} style={{ marginBottom: 12 }}>
                                  <div style={{ fontWeight: 600, marginBottom: 4 }}>
                                    {TRIGGER_LABELS[wave.trigger] || wave.trigger}
                                    {' — '}
                                    {formatAdminDateTime(wave.at)}
                                    {' · نجح: '}
                                    {wave.fcmSent}
                                    {' · فشل: '}
                                    {wave.fcmFailed}
                                  </div>
                                  <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                                    {(wave.targets || []).map((target) => {
                                      const isAccepter = phonesMatch(t.driverPhone, target.phone);
                                      return (
                                        <span
                                          key={`${wave.id}-${target.phone}`}
                                          dir="ltr"
                                          style={{
                                            padding: '2px 8px',
                                            borderRadius: 6,
                                            fontSize: 12,
                                            background: isAccepter
                                              ? 'rgba(39,174,96,0.15)'
                                              : 'rgba(0,0,0,0.05)',
                                            border: isAccepter
                                              ? '1px solid #27ae60'
                                              : '1px solid transparent',
                                          }}
                                        >
                                          {isAccepter ? 'قبلها · ' : ''}
                                          {target.phone}
                                          {' · '}
                                          {TIER_LABELS[target.tier] || target.tier}
                                          {' · '}
                                          {DELIVERY_LABELS[target.deliveryStatus] ||
                                            target.deliveryStatus}
                                        </span>
                                      );
                                    })}
                                  </div>
                                </div>
                              ))}
                            </td>
                          </tr>
                        )}
                      </React.Fragment>
                    );
                  })}
                  {trips.length === 0 && (
                    <tr>
                      <td colSpan={8} style={{ color: 'var(--adm-muted)' }}>
                        لا توجد رحلات
                      </td>
                    </tr>
                  )}
                </tbody>
              </table>
              <AdminPagination
                page={tripsPage}
                pageSize={TRIPS_PAGE_SIZE}
                total={tripsTotal}
                onPageChange={setTripsPage}
              />
            </div>
          )}
        </>
      )}

      {tab === 'captains' && (
        <>
          <div
            className="adm-card"
            style={{
              marginBottom: 16,
              display: 'flex',
              gap: 8,
              flexWrap: 'wrap',
              alignItems: 'center',
            }}
          >
            <span style={{ color: 'var(--adm-muted)', fontSize: 13 }}>الفترة:</span>
            <select
              className="adm-input"
              value={captainPeriod}
              onChange={(e) =>
                setCaptainPeriod(e.target.value as 'today' | 'week' | 'month')
              }
              style={{ width: 140 }}
            >
              <option value="today">اليوم</option>
              <option value="week">الأسبوع</option>
              <option value="month">الشهر</option>
            </select>
            <button type="button" className="adm-btn" onClick={() => void refreshCaptains()}>
              تحديث
            </button>
            <span style={{ color: 'var(--adm-muted)', fontSize: 12 }}>
              الترتيب حسب أكثر الرحلات المكتملة ثم أعلى مجموع الأجور
            </span>
          </div>

          {loading ? (
            <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
          ) : (
            <div className="adm-card adm-table-wrap">
              <table className="adm-table">
                <thead>
                  <tr>
                    <th>#</th>
                    <th>الكابتن</th>
                    <th>الهاتف</th>
                    <th>مكتملة</th>
                    <th>ملغاة</th>
                    <th>إجمالي الرحلات</th>
                    <th>مجموع الأجور</th>
                  </tr>
                </thead>
                <tbody>
                  {captains.map((c) => (
                    <tr key={c.driverPhone}>
                      <td>{formatAdminNumber(c.rank)}</td>
                      <td style={{ fontWeight: c.rank <= 3 ? 800 : 600 }}>{c.driverName}</td>
                      <td dir="ltr">{c.driverPhone}</td>
                      <td>
                        <span className="adm-badge adm-badge-success">
                          {formatAdminNumber(c.completedCount)}
                        </span>
                      </td>
                      <td>
                        <span className="adm-badge adm-badge-danger">
                          {formatAdminNumber(c.cancelledCount)}
                        </span>
                      </td>
                      <td>{formatAdminNumber(c.totalTrips)}</td>
                      <td>{formatAdminMoney(c.totalFares)}</td>
                    </tr>
                  ))}
                  {captains.length === 0 && (
                    <tr>
                      <td colSpan={7} style={{ color: 'var(--adm-muted)' }}>
                        لا توجد بيانات كباتن في هذه الفترة
                      </td>
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          )}
        </>
      )}

      {tab === 'complaints' &&
        (loading ? (
          <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
        ) : (
          <div className="adm-card adm-table-wrap">
            <div style={{ display: 'flex', gap: 8, alignItems: 'center', marginBottom: 12 }}>
              <span style={{ color: 'var(--adm-muted)', fontSize: 13 }}>
                إجمالي الشكاوى: {complaintsTotal}
              </span>
              <button type="button" className="adm-btn" onClick={() => void refreshComplaints()}>
                تحديث
              </button>
            </div>
            <table className="adm-table">
              <thead>
                <tr>
                  <th>الرقم المرجعي</th>
                  <th>الحالة</th>
                  <th>الزبون</th>
                  <th>الكابتن</th>
                  <th>التقييم</th>
                  <th>الشكوى</th>
                  <th>الوقت</th>
                  <th>إجراء</th>
                </tr>
              </thead>
              <tbody>
                {complaints.map((c) => (
                  <tr key={c.id}>
                    <td dir="ltr">{c.refNo || c.id.slice(0, 8)}</td>
                    <td>
                      {c.status === 'open' ? (
                        <span className="adm-badge adm-badge-danger">مفتوحة</span>
                      ) : (
                        <span className="adm-badge adm-badge-success">محلولة</span>
                      )}
                      {c.status === 'resolved' && c.resolutionNote && (
                        <div style={{ fontSize: 11, color: 'var(--adm-muted)' }}>
                          {c.resolutionNote}
                        </div>
                      )}
                    </td>
                    <td dir="ltr">{c.customerPhone || '—'}</td>
                    <td dir="ltr">{c.driverPhone || '—'}</td>
                    <td>{c.rating || '—'}</td>
                    <td style={{ maxWidth: 260 }}>{c.note || '—'}</td>
                    <td>{c.createdAt ? formatAdminDateTime(c.createdAt) : '—'}</td>
                    <td>
                      {c.status === 'open' && (
                        <button
                          type="button"
                          className="adm-btn adm-btn-primary"
                          disabled={busyId === c.id}
                          onClick={() => {
                            const note = window.prompt('ملاحظة الحل') || '';
                            void run(
                              c.id,
                              () => resolveTaxiComplaint(token, c.id, note),
                              refreshComplaints,
                            );
                          }}
                        >
                          حل الشكوى
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
                {complaints.length === 0 && (
                  <tr>
                    <td colSpan={8} style={{ color: 'var(--adm-muted)' }}>
                      لا توجد شكاوى
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
            {complaintsTotal > 25 && (
              <div style={{ display: 'flex', gap: 8, justifyContent: 'center', marginTop: 12 }}>
                <button
                  type="button"
                  className="adm-btn"
                  disabled={complaintsPage <= 1}
                  onClick={() => setComplaintsPage((p) => Math.max(1, p - 1))}
                >
                  السابق
                </button>
                <span style={{ color: 'var(--adm-muted)' }}>صفحة {complaintsPage}</span>
                <button
                  type="button"
                  className="adm-btn"
                  disabled={complaintsPage * 25 >= complaintsTotal}
                  onClick={() => setComplaintsPage((p) => p + 1)}
                >
                  التالي
                </button>
              </div>
            )}
          </div>
        ))}

      {tab === 'push' && (
        <div className="adm-card">
          <div className="adm-grid adm-grid-3" style={{ marginBottom: 16 }}>
            <div className="adm-card">
              <div className="adm-stat-value">{pushHealth?.onlineCount ?? '—'}</div>
              <div className="adm-stat-label">كباتن متصلون الآن</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-value" style={{ color: 'var(--adm-danger)' }}>
                {pushHealth?.missingPushCount ?? '—'}
              </div>
              <div className="adm-stat-label">بدون توكن إشعارات</div>
            </div>
            <div className="adm-card" style={{ display: 'flex', alignItems: 'center' }}>
              <button type="button" className="adm-btn" onClick={() => void refreshPushHealth()}>
                تحديث
              </button>
            </div>
          </div>
          <p style={{ color: 'var(--adm-muted)', marginBottom: 12 }}>
            الكباتن المتصلون بلا توكن FCM لن يستلموا طلبات الدفع فوراً — أصلح الجهاز أو أعد ربط
            الإشعارات.
          </p>
          <div className="adm-table-wrap">
            <table className="adm-table">
              <thead>
                <tr>
                  <th>الاسم</th>
                  <th>الهاتف</th>
                  <th>النوع</th>
                  <th>التوكنات</th>
                  <th>المنصات</th>
                  <th>آخر تحديث</th>
                  <th>الحالة</th>
                </tr>
              </thead>
              <tbody>
                {(pushHealth?.online ?? []).map((d) => (
                  <tr
                    key={d.phone}
                    style={d.hasPushToken ? undefined : { background: 'rgba(192, 57, 43, 0.08)' }}
                  >
                    <td>{d.name || '—'}</td>
                    <td dir="ltr">{d.phone}</td>
                    <td>{d.taxiType || '—'}</td>
                    <td>{d.tokenCount}</td>
                    <td dir="ltr">{d.platforms?.length ? d.platforms.join(', ') : '—'}</td>
                    <td>{d.updatedAt ? formatAdminDateTime(d.updatedAt) : '—'}</td>
                    <td>
                      {d.hasPushToken ? (
                        <span className="adm-badge adm-badge-success">جاهز</span>
                      ) : (
                        <span className="adm-badge adm-badge-danger">بدون إشعارات</span>
                      )}
                    </td>
                  </tr>
                ))}
                {(pushHealth?.online?.length ?? 0) === 0 && (
                  <tr>
                    <td colSpan={7} style={{ color: 'var(--adm-muted)' }}>
                      لا يوجد كباتن متصلون الآن
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        </div>
      )}
      {assignTrip ? (
        <AssignTaxiCaptainModal
          trip={assignTrip}
          busy={busyId === assignTrip.id}
          rematchBusy={busyId === `rematch:${assignTrip.id}`}
          onClose={() => setAssignTrip(null)}
          onRematch={() => {
            const hasCaptain = Boolean(
              assignTrip.driverName?.trim() || assignTrip.driverPhone?.trim(),
            );
            const ok = window.confirm(
              hasCaptain
                ? `إعادة إرسال الرحلة ${assignTrip.requestNumber || assignTrip.id.slice(0, 8)} لباقي الكباتن؟\nسيتم فك تعيين الكابتن الحالي وإعادة البحث.`
                : `إعادة إرسال الرحلة ${assignTrip.requestNumber || assignTrip.id.slice(0, 8)} للكباتن المتاحين؟`,
            );
            if (!ok) return;
            void run(
              `rematch:${assignTrip.id}`,
              () => adminRematchTaxiTrip(token, assignTrip.id),
              refreshTrips,
            ).then(() => setAssignTrip(null));
          }}
          onAssign={(driver) => {
            const currentLabel =
              assignTrip.driverName?.trim() ||
              assignTrip.driverPhone?.trim() ||
              '';
            const nextLabel = driver.name?.trim() || driver.phone;
            const isChange = Boolean(currentLabel);
            const ok = isChange
              ? window.confirm(
                  `تحويل الرحلة ${assignTrip.requestNumber || assignTrip.id.slice(0, 8)} من «${currentLabel}» إلى «${nextLabel}»؟`,
                )
              : window.confirm(`تعيين ${nextLabel} لهذه الرحلة؟`);
            if (!ok) return;
            void run(
              assignTrip.id,
              () =>
                adminAssignTaxiCaptain(token, assignTrip.id, {
                  driverPhone: driver.phone,
                  driverName: driver.name,
                }),
              refreshTrips,
            ).then(() => setAssignTrip(null));
          }}
        />
      ) : null}
      {showCreateTrip ? (
        <CreateTaxiRequestModal
          onClose={() => setShowCreateTrip(false)}
          onCreated={() => {
            setTab('trips');
            void refreshTrips(1);
          }}
        />
      ) : null}
    </div>
  );
}
