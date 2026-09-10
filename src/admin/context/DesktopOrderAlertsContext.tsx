import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import { Link } from 'react-router-dom';
import { Bell, BellOff, X } from 'lucide-react';
import { loadAdminOrders, loadAdminTaxiTripsFiltered } from '../../admin-api';
import { canAccessAdminPage } from '../access';
import {
  getNotificationPermission,
  isBrowserAlertsEnabled,
  isLikelyMobileBrowser,
  isOrderAlertsMuted,
  playAlertSound,
  playTaxiAlertSound,
  requestBrowserNotificationPermission,
  setOrderAlertsMuted,
  showDesktopNotification,
  syncNativeNotificationPermission,
  unlockAlertAudio,
  vibrateAlert,
} from '../utils/browserNotifications';
import { useAdminOpsRealtime, type AdminLiveOpsEvent } from './AdminOpsRealtimeContext';
import { useAdminToken, useAuth } from './AuthContext';

const POLL_MS = 30_000;
const POLL_FAST_MS = 8_000;
const MAX_SEEN = 200;

type IncomingOrderAlert = {
  key: string;
  kind: 'order' | 'taxi' | 'taxi_complaint' | 'support_ticket';
  title: string;
  body: string;
  href: string;
};

type DesktopOrderAlertsState = {
  available: boolean;
  connected: boolean;
  permission: NotificationPermission | 'unsupported';
  enabled: boolean;
  muted: boolean;
  recent: IncomingOrderAlert[];
  requestPermission: () => Promise<void>;
  toggleMuted: () => void;
  dismissRecent: () => void;
};

const DesktopOrderAlertsContext = createContext<DesktopOrderAlertsState | null>(null);

function eventToAlert(event: AdminLiveOpsEvent): IncomingOrderAlert | null {
  const type = String(event.type || '').trim();
  if (type === 'order') {
    const id = String(event.orderId || event.id || '').trim();
    const number = String(event.orderNumber || id || '').trim() || '—';
    return {
      key: `order:${id || number}:${Date.now()}`,
      kind: 'order',
      title: 'طلب جديد — الغيث',
      body: `وصل طلب رقم ${number}`,
      href: '/admin/orders',
    };
  }
  if (type === 'taxi_request') {
    const id = String(event.orderId || event.id || '').trim();
    const number = String(event.requestNumber || id || '').trim() || '—';
    const pickup = String(event.pickupAddress || '').trim();
    const dropoff = String(event.dropoffAddress || '').trim();
    const route =
      pickup || dropoff
        ? ` — ${[pickup, dropoff].filter(Boolean).join(' ← ')}`
        : '';
    return {
      key: `taxi:${id || number}:${Date.now()}`,
      kind: 'taxi',
      title: '🚕 طلب تكسي جديد — الغيث',
      body: `وصل طلب تكسي رقم ${number}${route}`,
      href: '/admin/taxi',
    };
  }
  if (type === 'taxi_complaint') {
    const id = String(event.id || event.orderId || '').trim();
    return {
      key: `complaint:${id || Date.now()}`,
      kind: 'taxi_complaint',
      title: 'شكوى تكسي — الغيث',
      body: 'وصلت شكوى جديدة على كابتن — راجع قسم التكسي',
      href: '/admin/taxi',
    };
  }
  if (type === 'support_ticket') {
    const id = String(event.id || '').trim();
    const subject = String(event.subject || event.title || '').trim();
    return {
      key: `ticket:${id || Date.now()}`,
      kind: 'support_ticket',
      title: 'تذكرة دعم جديدة — الغيث',
      body: subject || 'وصلت تذكرة دعم جديدة',
      href: '/admin/tickets',
    };
  }
  return null;
}

export function DesktopOrderAlertsProvider({ children }: { children: React.ReactNode }) {
  const token = useAdminToken();
  const { role } = useAuth();
  const { connected, subscribe } = useAdminOpsRealtime();
  const canWatchOrders = canAccessAdminPage(role, 'orders') || canAccessAdminPage(role, 'live');
  const canWatchTaxi = canAccessAdminPage(role, 'taxi') || canAccessAdminPage(role, 'live');
  const canWatch = canWatchOrders || canWatchTaxi;

  const [permission, setPermission] = useState(getNotificationPermission);
  const [enabled, setEnabled] = useState(isBrowserAlertsEnabled);
  const [muted, setMuted] = useState(isOrderAlertsMuted);
  const [recent, setRecent] = useState<IncomingOrderAlert[]>([]);
  const seenIdsRef = useRef(new Set<string>());
  const orderBaselineReadyRef = useRef(false);
  const taxiBaselineReadyRef = useRef(false);
  const orderBaselineCreatedAtRef = useRef(0);
  const taxiBaselineCreatedAtRef = useRef(0);

  const announce = useCallback(
    (alert: IncomingOrderAlert, dedupeId: string) => {
      if (seenIdsRef.current.has(dedupeId)) return;
      seenIdsRef.current.add(dedupeId);
      if (seenIdsRef.current.size > MAX_SEEN) {
        const first = seenIdsRef.current.values().next().value;
        if (first) seenIdsRef.current.delete(first);
      }
      setRecent((prev) => [alert, ...prev].slice(0, 8));

      // طلبات التكسي: صوت إجباري + بانر داخل اللوحة حتى لو كتم تنبيهات الطلبات العادية.
      if (alert.kind === 'taxi') {
        unlockAlertAudio();
        playTaxiAlertSound();
        vibrateAlert([260, 100, 260, 100, 420]);
        if (permission === 'granted' && enabled) {
          showDesktopNotification({
            title: alert.title,
            body: alert.body,
            tag: dedupeId,
            href: alert.href,
          });
        }
        return;
      }

      if (alert.kind === 'taxi_complaint' || alert.kind === 'support_ticket') {
        unlockAlertAudio();
        playAlertSound();
        vibrateAlert();
        if (permission === 'granted' && enabled) {
          showDesktopNotification({
            title: alert.title,
            body: alert.body,
            tag: dedupeId,
            href: alert.href,
          });
        }
        return;
      }

      if (!muted && enabled && permission === 'granted') {
        showDesktopNotification({
          title: alert.title,
          body: alert.body,
          tag: dedupeId,
          href: alert.href,
        });
        playAlertSound();
        vibrateAlert();
      }
    },
    [enabled, muted, permission],
  );

  const requestPermission = useCallback(async () => {
    const result = await requestBrowserNotificationPermission();
    setPermission(result);
    setEnabled(result === 'granted');
    setMuted(false);
    unlockAlertAudio();
  }, []);

  const toggleMuted = useCallback(() => {
    setMuted((prev) => {
      const next = !prev;
      setOrderAlertsMuted(next);
      if (!next) unlockAlertAudio();
      return next;
    });
  }, []);

  const dismissRecent = useCallback(() => setRecent([]), []);

  useEffect(() => {
    void syncNativeNotificationPermission().then((result) => {
      setPermission(result);
      setEnabled(isBrowserAlertsEnabled());
    });
  }, []);

  useEffect(() => {
    if (!canWatch) return undefined;
    return subscribe((event) => {
      const alert = eventToAlert(event);
      if (!alert) return;
      const dedupeId =
        alert.kind === 'taxi'
          ? `taxi:${String(event.orderId || event.id || event.requestNumber || '')}`
          : alert.kind === 'taxi_complaint'
            ? `complaint:${String(event.id || event.orderId || '')}`
            : alert.kind === 'support_ticket'
              ? `ticket:${String(event.id || '')}`
              : `order:${String(event.orderId || event.id || event.orderNumber || '')}`;
      announce(alert, dedupeId);
    });
  }, [announce, canWatch, subscribe]);

  useEffect(() => {
    if (!token || !canWatch) return undefined;
    let cancelled = false;

    const pollOrders = async () => {
      if (!canWatchOrders) return;
      const rows = await loadAdminOrders(token, { limit: '25', lite: '1' });
      if (cancelled) return;
      const ids = rows.map((row) => String(row.id || '').trim()).filter(Boolean);
      if (!orderBaselineReadyRef.current) {
        ids.forEach((id) => seenIdsRef.current.add(`order:${id}`));
        orderBaselineCreatedAtRef.current = rows.reduce((max, row) => {
          const ts = Date.parse(String(row.createdAt || '')) || 0;
          return ts > max ? ts : max;
        }, 0);
        orderBaselineReadyRef.current = true;
        return;
      }
      for (const row of rows) {
        const id = String(row.id || '').trim();
        if (!id) continue;
        const created = Date.parse(String(row.createdAt || '')) || 0;
        if (created && created <= orderBaselineCreatedAtRef.current) continue;
        const dedupeId = `order:${id}`;
        if (seenIdsRef.current.has(dedupeId)) continue;
        if (created > orderBaselineCreatedAtRef.current) {
          orderBaselineCreatedAtRef.current = created;
        }
        announce(
          {
            key: `${dedupeId}:${Date.now()}`,
            kind: 'order',
            title: 'طلب جديد — الغيث',
            body: `وصل طلب رقم ${row.orderNumber || id}`,
            href: '/admin/orders',
          },
          dedupeId,
        );
      }
    };

    const pollTaxi = async () => {
      if (!canWatchTaxi) return;
      const result = await loadAdminTaxiTripsFiltered(token, {
        status: 'pending',
        limit: 25,
        lite: true,
      });
      if (cancelled) return;
      const rows = result.items || [];
      if (!taxiBaselineReadyRef.current) {
        rows.forEach((row) => {
          const id = String(row.id || '').trim();
          if (id) seenIdsRef.current.add(`taxi:${id}`);
        });
        taxiBaselineCreatedAtRef.current = rows.reduce((max, row) => {
          const ts = Date.parse(String(row.createdAt || '')) || 0;
          return ts > max ? ts : max;
        }, 0);
        taxiBaselineReadyRef.current = true;
        return;
      }
      for (const row of rows) {
        const id = String(row.id || '').trim();
        if (!id) continue;
        const created = Date.parse(String(row.createdAt || '')) || 0;
        if (created && created <= taxiBaselineCreatedAtRef.current) continue;
        const dedupeId = `taxi:${id}`;
        if (seenIdsRef.current.has(dedupeId)) continue;
        if (created > taxiBaselineCreatedAtRef.current) {
          taxiBaselineCreatedAtRef.current = created;
        }
        announce(
          {
            key: `${dedupeId}:${Date.now()}`,
            kind: 'taxi',
            title: 'طلب تكسي جديد — الغيث',
            body: `وصل طلب تكسي رقم ${row.requestNumber || id}`,
            href: '/admin/taxi',
          },
          dedupeId,
        );
      }
    };

    // Socket للإشعارات الفورية + استطلاع HTTP احتياطي أبطأ عند الاتصال
    // حتى لا تُفقد الطلبات إن انقطع البث أو تأخر.
    const poll = async () => {
      await Promise.allSettled([pollOrders(), pollTaxi()]);
    };

    void poll();
    const interval = connected ? POLL_MS : POLL_FAST_MS;
    const timer = window.setInterval(() => void poll(), interval);
    return () => {
      cancelled = true;
      window.clearInterval(timer);
    };
  }, [announce, canWatch, canWatchOrders, canWatchTaxi, connected, token]);

  const value = useMemo<DesktopOrderAlertsState>(
    () => ({
      available: canWatch,
      connected,
      permission,
      enabled,
      muted,
      recent,
      requestPermission,
      toggleMuted,
      dismissRecent,
    }),
    [
      canWatch,
      connected,
      permission,
      enabled,
      muted,
      recent,
      requestPermission,
      toggleMuted,
      dismissRecent,
    ],
  );

  return (
    <DesktopOrderAlertsContext.Provider value={value}>{children}</DesktopOrderAlertsContext.Provider>
  );
}

export function useDesktopOrderAlerts(): DesktopOrderAlertsState {
  const ctx = useContext(DesktopOrderAlertsContext);
  if (!ctx) {
    throw new Error('useDesktopOrderAlerts must be used within DesktopOrderAlertsProvider');
  }
  return ctx;
}

export function DesktopOrderAlertsBanner() {
  const {
    available,
    permission,
    enabled,
    recent,
    requestPermission,
    dismissRecent,
  } = useDesktopOrderAlerts();

  if (!available) return null;

  const showPermissionPrompt = permission === 'default';
  const mobile = isLikelyMobileBrowser();

  return (
    <>
      {showPermissionPrompt && (
        <div className="adm-moderation-permission">
          <div className="adm-moderation-permission-text">
            <Bell size={18} />
            <span>
              {mobile
                ? 'فعّل إشعارات الهاتف ليصلك تنبيه طلب جديد. على آيفون: أضف الموقع للشاشة الرئيسية ثم افتحه من الأيقونة وفعّل الإذن. أبقِ اللوحة مفتوحة أثناء المراقبة.'
                : 'فعّل إشعارات المتصفح ليصلك تنبيه في شريط الإشعارات حتى لو صغّرت النافذة. أبقِ لوحة الإدارة مفتوحة.'}
            </span>
          </div>
          <button
            type="button"
            className="adm-btn adm-btn-primary adm-btn-sm"
            onClick={() => void requestPermission()}
          >
            {mobile ? 'تفعيل إشعارات الهاتف' : 'تفعيل إشعارات المتصفح'}
          </button>
        </div>
      )}

      {permission === 'denied' && (
        <div className="adm-moderation-permission adm-moderation-permission-muted">
          <BellOff size={18} />
          <span>
            {mobile
              ? 'إشعارات الموقع محظورة. اسمح بها من إعدادات المتصفح (أو من إعدادات التطبيق إن أضفته للشاشة الرئيسية) ثم أعد تحميل الصفحة.'
              : 'إشعارات المتصفح محظورة لهذا الموقع. اسمح بها من إعدادات Chrome أو Edge ثم أعد تحميل الصفحة.'}
          </span>
        </div>
      )}

      {recent.length > 0 && (
        <div className="adm-moderation-alert" role="status">
          <div className="adm-moderation-alert-head">
            <strong>
              {recent.some((r) => r.kind === 'taxi')
                ? recent.length === 1
                  ? '🚕 طلب تكسي جديد'
                  : `🚕 ${recent.length} تنبيهات جديدة`
                : recent.some((r) => r.kind === 'taxi_complaint')
                  ? recent.length === 1
                    ? 'شكوى تكسي جديدة'
                    : `${recent.length} شكاوى تكسي`
                  : recent.some((r) => r.kind === 'support_ticket')
                    ? recent.length === 1
                      ? 'تذكرة دعم جديدة'
                      : `${recent.length} تذاكر دعم`
                    : recent.length === 1
                      ? 'طلب جديد'
                      : `${recent.length} طلبات جديدة`}
            </strong>
            <button
              type="button"
              className="adm-moderation-alert-close"
              aria-label="إخفاء"
              onClick={dismissRecent}
            >
              <X size={16} />
            </button>
          </div>
          <ul className="adm-moderation-alert-list">
            {recent.slice(0, 5).map((item) => (
              <li key={item.key}>
                <Link to={item.href} onClick={dismissRecent}>
                  {item.body}
                </Link>
              </li>
            ))}
          </ul>
        </div>
      )}
    </>
  );
}

export function OrderAlertsTopbarToggle() {
  const { available, permission, enabled, muted, connected, requestPermission, toggleMuted } =
    useDesktopOrderAlerts();

  if (!available || permission === 'unsupported') return null;

  if (permission !== 'granted' || !enabled) {
    return (
      <button
        type="button"
        className="adm-topbar-pending"
        onClick={() => void requestPermission()}
        title="تفعيل إشعارات الطلبات"
      >
        <BellOff size={16} />
        <span className="adm-topbar-label">تفعيل الإشعارات</span>
      </button>
    );
  }

  return (
    <button
      type="button"
      className={`adm-topbar-alerts${muted ? ' muted' : ''}`}
      onClick={toggleMuted}
      title={muted ? 'الإشعارات مكتومة — اضغط للتشغيل' : 'إشعارات الطلبات تعمل — اضغط للكتم'}
    >
      {muted ? <BellOff size={16} /> : <Bell size={16} />}
      <span className="adm-topbar-label">
        {muted ? 'مكتوم' : connected ? 'إشعارات الطلبات' : 'إشعارات (احتياطي)'}
      </span>
    </button>
  );
}
