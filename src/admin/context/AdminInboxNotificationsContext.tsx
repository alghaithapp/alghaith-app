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
import { Bell, CheckCheck, X } from 'lucide-react';
import {
  loadAdminNotifications,
  markAdminNotificationsRead,
  type AdminNotification,
} from '../../admin-api';
import { useAdminToken } from './AuthContext';
import {
  getNotificationPermission,
  isBrowserAlertsEnabled,
  playAlertSound,
  showDesktopNotification,
} from '../utils/browserNotifications';

const POLL_MS = 25_000;

type AdminInboxState = {
  unread: AdminNotification[];
  unreadCount: number;
  loading: boolean;
  markAllRead: () => Promise<void>;
  markRead: (ids: string[]) => Promise<void>;
};

const AdminInboxContext = createContext<AdminInboxState | null>(null);

function inboxHref(notification: AdminNotification): string {
  const data = notification.data || {};
  const phone = String(data.phone || data.merchantPhone || data.driverPhone || data.courierPhone || data.senderPhone || data.threadId || '').trim();
  if (notification.type === 'support_message') {
    const threadId = String(data.threadId || data.senderPhone || phone).trim();
    if (threadId) return `/admin/support-chat?phone=${encodeURIComponent(threadId)}`;
    return '/admin/support-chat';
  }
  if (notification.type === 'new_driver' && phone) return `/admin/drivers/${encodeURIComponent(phone)}`;
  if (notification.type === 'new_courier' && phone) return `/admin/couriers/${encodeURIComponent(phone)}`;
  if (notification.type === 'new_merchant' && phone) return `/admin/merchants/${encodeURIComponent(phone)}`;
  if (notification.type === 'taxi_request') {
    const href = String(data.href || '').trim();
    if (href) return href;
    const id = String(data.id || data.requestId || '').trim();
    if (id) return `/admin/taxi?id=${encodeURIComponent(id)}`;
    return '/admin/taxi';
  }
  return '/admin/accounts';
}

export function AdminInboxNotificationsProvider({ children }: { children: React.ReactNode }) {
  const token = useAdminToken();
  const [unread, setUnread] = useState<AdminNotification[]>([]);
  const [loading, setLoading] = useState(false);
  const seenIdsRef = useRef(new Set<string>());
  const baselineReadyRef = useRef(false);

  const poll = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    try {
      const rows = await loadAdminNotifications(token, true);
      if (!baselineReadyRef.current) {
        rows.forEach((row) => seenIdsRef.current.add(row.id));
        baselineReadyRef.current = true;
        setUnread(rows);
        return;
      }

      const fresh = rows.filter((row) => !seenIdsRef.current.has(row.id));
      if (fresh.length > 0) {
        const permission = getNotificationPermission();
        const enabled = isBrowserAlertsEnabled();
        if (permission === 'granted' && enabled) {
          const first = fresh[0];
          showDesktopNotification({
            title: first.title || 'إشعار إدارة — الغيث',
            body:
              fresh.length === 1
                ? first.body
                : `${fresh.length} إشعارات جديدة في صندوق الإدارة`,
            tag: `admin-inbox:${first.id}`,
            href: inboxHref(first),
          });
          playAlertSound();
        }
        fresh.forEach((row) => seenIdsRef.current.add(row.id));
      }
      setUnread(rows);
    } catch {
      // ignore poll errors
    } finally {
      setLoading(false);
    }
  }, [token]);

  useEffect(() => {
    if (!token) {
      setUnread([]);
      seenIdsRef.current.clear();
      baselineReadyRef.current = false;
      return undefined;
    }
    void poll();
    const timer = window.setInterval(() => void poll(), POLL_MS);
    return () => window.clearInterval(timer);
  }, [poll, token]);

  const markRead = useCallback(
    async (ids: string[]) => {
      if (!token || ids.length === 0) return;
      await markAdminNotificationsRead(token, ids);
      setUnread((prev) => prev.filter((row) => !ids.includes(row.id)));
    },
    [token],
  );

  const markAllRead = useCallback(async () => {
    if (!token) return;
    await markAdminNotificationsRead(token);
    setUnread([]);
  }, [token]);

  const value = useMemo<AdminInboxState>(
    () => ({
      unread,
      unreadCount: unread.length,
      loading,
      markAllRead,
      markRead,
    }),
    [unread, loading, markAllRead, markRead],
  );

  return <AdminInboxContext.Provider value={value}>{children}</AdminInboxContext.Provider>;
}

export function useAdminInboxNotifications(): AdminInboxState {
  const ctx = useContext(AdminInboxContext);
  if (!ctx) {
    throw new Error('useAdminInboxNotifications must be used within AdminInboxNotificationsProvider');
  }
  return ctx;
}

export function AdminInboxTopbarButton() {
  const { unread, unreadCount, loading, markAllRead, markRead } = useAdminInboxNotifications();
  const [open, setOpen] = useState(false);

  return (
    <div className="adm-inbox-wrap">
      <button
        type="button"
        className={`adm-topbar-pending${unreadCount > 0 ? ' has-count' : ''}`}
        onClick={() => setOpen((v) => !v)}
        title="صندوق إشعارات الإدارة"
      >
        <Bell size={16} />
        <span className="adm-topbar-label">الإشعارات</span>
        {unreadCount > 0 ? (
          <span className="adm-inbox-count">{unreadCount > 99 ? '99+' : unreadCount}</span>
        ) : null}
      </button>
      {open && (
        <>
          <button
            type="button"
            className="adm-inbox-backdrop"
            aria-label="إغلاق"
            onClick={() => setOpen(false)}
          />
          <div className="adm-inbox-panel">
            <div className="adm-inbox-head">
              <strong>إشعارات الإدارة</strong>
              <div className="adm-inbox-head-actions">
                {unreadCount > 0 && (
                  <button
                    type="button"
                    className="adm-btn adm-btn-secondary adm-btn-sm"
                    onClick={() => void markAllRead()}
                  >
                    <CheckCheck size={14} />
                    تعيين كمقروء
                  </button>
                )}
                <button
                  type="button"
                  className="adm-moderation-alert-close"
                  aria-label="إغلاق"
                  onClick={() => setOpen(false)}
                >
                  <X size={16} />
                </button>
              </div>
            </div>
            {loading && unread.length === 0 ? (
              <p className="adm-inbox-empty">جاري التحميل…</p>
            ) : unread.length === 0 ? (
              <p className="adm-inbox-empty">لا توجد إشعارات غير مقروءة.</p>
            ) : (
              <ul className="adm-inbox-list">
                {unread.slice(0, 12).map((row) => (
                  <li key={row.id}>
                    <Link
                      to={inboxHref(row)}
                      className="adm-inbox-item"
                      onClick={() => {
                        void markRead([row.id]);
                        setOpen(false);
                      }}
                    >
                      <span className="adm-inbox-item-title">{row.title}</span>
                      <span className="adm-inbox-item-body">{row.body}</span>
                    </Link>
                  </li>
                ))}
              </ul>
            )}
          </div>
        </>
      )}
    </div>
  );
}
