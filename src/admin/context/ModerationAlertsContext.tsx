import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import { useQuery } from '@tanstack/react-query';
import { Link, useLocation } from 'react-router-dom';
import { Bell, BellOff, X } from 'lucide-react';
import { loadModerationPendingSummary } from '../../admin-api';
import type { ModerationPendingItem } from '../../admin-types';
import { useAdminToken } from './AuthContext';

const POLL_INTERVAL_MS = 20_000;
const DISMISSED_STORAGE_KEY = 'alghaith-admin-moderation-dismissed';

type ModerationAlertsState = {
  total: number;
  summaryLoading: boolean;
  newItems: ModerationPendingItem[];
  browserPermission: NotificationPermission | 'unsupported';
  browserAlertsEnabled: boolean;
  requestBrowserPermission: () => Promise<void>;
  dismissNewItems: () => void;
};

const ModerationAlertsContext = createContext<ModerationAlertsState | null>(null);

function readDismissedSignature(): string {
  try {
    return sessionStorage.getItem(DISMISSED_STORAGE_KEY) || '';
  } catch {
    return '';
  }
}

function writeDismissedSignature(signature: string) {
  try {
    sessionStorage.setItem(DISMISSED_STORAGE_KEY, signature);
  } catch {
    // ignore
  }
}

function showBrowserNotification(items: ModerationPendingItem[], total: number) {
  if (typeof window === 'undefined' || !('Notification' in window)) return;
  if (Notification.permission !== 'granted') return;
  if (document.visibilityState === 'visible') return;

  const body =
    items.length === 1
      ? items[0].label
      : `${items.length} طلبات جديدة — الإجمالي المعلق: ${total}`;

  try {
    const notification = new Notification('طلب موافقة جديد — الغيث', {
      body,
      icon: '/logo.png',
      tag: 'alghaith-admin-moderation',
    });
    notification.onclick = () => {
      window.focus();
      const target = items[0]?.reviewPath || '/admin/moderation';
      window.location.assign(target);
      notification.close();
    };
  } catch {
    // Safari / blocked
  }
}

export function ModerationAlertsProvider({ children }: { children: React.ReactNode }) {
  const token = useAdminToken();
  const location = useLocation();
  const baselineReadyRef = useRef(false);
  const previousSignatureRef = useRef('');
  const [newItems, setNewItems] = useState<ModerationPendingItem[]>([]);
  const [browserPermission, setBrowserPermission] = useState<
    NotificationPermission | 'unsupported'
  >(() =>
    typeof window !== 'undefined' && 'Notification' in window
      ? Notification.permission
      : 'unsupported',
  );
  const [browserAlertsEnabled, setBrowserAlertsEnabled] = useState(() => {
    try {
      return localStorage.getItem('alghaith-admin-browser-alerts') === '1';
    } catch {
      return false;
    }
  });

  const { data, isLoading } = useQuery({
    queryKey: ['moderation-pending-summary', token],
    queryFn: () => loadModerationPendingSummary(token!),
    enabled: Boolean(token),
    refetchInterval: POLL_INTERVAL_MS,
    refetchIntervalInBackground: true,
    refetchOnWindowFocus: true,
  });

  const dismissNewItems = useCallback(() => {
    if (data?.signature) {
      writeDismissedSignature(data.signature);
    }
    setNewItems([]);
  }, [data?.signature]);

  const requestBrowserPermission = useCallback(async () => {
    if (typeof window === 'undefined' || !('Notification' in window)) return;
    const result = await Notification.requestPermission();
    setBrowserPermission(result);
    const enabled = result === 'granted';
    setBrowserAlertsEnabled(enabled);
    try {
      localStorage.setItem('alghaith-admin-browser-alerts', enabled ? '1' : '0');
    } catch {
      // ignore
    }
  }, []);

  useEffect(() => {
    if (!data) return;
    const dismissed = readDismissedSignature();
    if (!baselineReadyRef.current) {
      baselineReadyRef.current = true;
      previousSignatureRef.current = data.signature;
      if (dismissed !== data.signature && data.total > 0) {
        setNewItems(data.items);
      }
      return;
    }

    const previousKeys = new Set(
      previousSignatureRef.current.split('|').filter(Boolean),
    );
    const freshItems = data.items.filter((item) => !previousKeys.has(item.key));

    if (freshItems.length > 0) {
      setNewItems(freshItems);
      writeDismissedSignature('');
      const onModerationPage = location.pathname.startsWith('/admin/moderation');
      if (
        browserAlertsEnabled &&
        browserPermission === 'granted' &&
        !onModerationPage
      ) {
        showBrowserNotification(freshItems, data.total);
      }
    } else if (data.signature === dismissed) {
      setNewItems([]);
    }

    previousSignatureRef.current = data.signature;
  }, [data, browserAlertsEnabled, browserPermission, location.pathname]);

  useEffect(() => {
    const total = data?.total ?? 0;
    const baseTitle = 'الغيث — الإدارة';
    document.title = total > 0 ? `(${total}) ${baseTitle}` : baseTitle;
    return () => {
      document.title = baseTitle;
    };
  }, [data?.total]);

  const value = useMemo<ModerationAlertsState>(
    () => ({
      total: data?.total ?? 0,
      summaryLoading: isLoading,
      newItems,
      browserPermission,
      browserAlertsEnabled,
      requestBrowserPermission,
      dismissNewItems,
    }),
    [
      data?.total,
      isLoading,
      newItems,
      browserPermission,
      browserAlertsEnabled,
      requestBrowserPermission,
      dismissNewItems,
    ],
  );

  return (
    <ModerationAlertsContext.Provider value={value}>
      {children}
    </ModerationAlertsContext.Provider>
  );
}

export function ModerationAlertsBanner() {
  const {
    newItems,
    total,
    browserPermission,
    browserAlertsEnabled,
    requestBrowserPermission,
    dismissNewItems,
  } = useModerationAlerts();

  const showPermissionPrompt =
    browserPermission === 'default' ||
    (browserPermission === 'denied' && !browserAlertsEnabled);

  return (
    <>
      {showPermissionPrompt && (
        <div className="adm-moderation-permission">
          <div className="adm-moderation-permission-text">
            <Bell size={18} />
            <span>فعّل إشعارات المتصفح لتنبيهك فور وصول طلبات موافقة جديدة.</span>
          </div>
          <button
            type="button"
            className="adm-btn adm-btn-primary adm-btn-sm"
            onClick={() => void requestBrowserPermission()}
          >
            تفعيل الإشعارات
          </button>
        </div>
      )}

      {browserPermission === 'denied' && browserAlertsEnabled === false && (
        <div className="adm-moderation-permission adm-moderation-permission-muted">
          <BellOff size={18} />
          <span>إشعارات المتصفح محظورة — فعّلها من إعدادات المتصفح لهذا الموقع.</span>
        </div>
      )}

      {newItems.length > 0 && (
        <div className="adm-moderation-alert" role="status">
          <div className="adm-moderation-alert-head">
            <strong>
              {newItems.length === 1
                ? 'طلب موافقة جديد'
                : `${newItems.length} طلبات موافقة جديدة`}
            </strong>
            <span className="adm-moderation-alert-meta">
              الإجمالي المعلق: {total}
            </span>
            <button
              type="button"
              className="adm-moderation-alert-close"
              aria-label="إخفاء"
              onClick={dismissNewItems}
            >
              <X size={16} />
            </button>
          </div>
          <ul className="adm-moderation-alert-list">
            {newItems.slice(0, 5).map((item) => (
              <li key={item.key}>
                <Link to={item.reviewPath} onClick={dismissNewItems}>
                  {item.label}
                </Link>
              </li>
            ))}
          </ul>
          {newItems.length > 5 && (
            <Link
              to="/admin/moderation"
              className="adm-moderation-alert-more"
              onClick={dismissNewItems}
            >
              عرض كل الطلبات المعلقة
            </Link>
          )}
        </div>
      )}
    </>
  );
}

export function useModerationAlerts(): ModerationAlertsState {
  const ctx = useContext(ModerationAlertsContext);
  if (!ctx) {
    throw new Error('useModerationAlerts must be used within ModerationAlertsProvider');
  }
  return ctx;
}
