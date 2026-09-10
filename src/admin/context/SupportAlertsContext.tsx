import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import { Link, NavLink } from 'react-router-dom';
import { Headphones, Ticket, X } from 'lucide-react';
import { loadSupportThreads, loadSupportTickets } from '../../admin-api';
import { canAccessAdminPage } from '../access';
import { useAdminToken, useAuth } from './AuthContext';
import { useAdminOpsRealtime } from './AdminOpsRealtimeContext';
import {
  getNotificationPermission,
  isBrowserAlertsEnabled,
  playAlertSound,
  showDesktopNotification,
} from '../utils/browserNotifications';

const POLL_MS = 30_000;

type SupportChatAlert = {
  key: string;
  title: string;
  body: string;
  href: string;
};

type SupportAlertsState = {
  unreadChatCount: number;
  openTicketCount: number;
  recentChatAlerts: SupportChatAlert[];
  dismissChatAlerts: () => void;
  /** استدعِها عند فتح محادثة وقراءة رسائلها لتصفير العداد فوراً دون انتظار الاستطلاع. */
  notifyThreadRead: (threadId: string, clearedUnread: number) => void;
  refreshUnreadNow: () => Promise<void>;
};

const SupportAlertsContext = createContext<SupportAlertsState | null>(null);

function announceSupportChat(alert: SupportChatAlert) {
  const permission = getNotificationPermission();
  const enabled = isBrowserAlertsEnabled();
  playAlertSound();
  if (permission === 'granted' && enabled) {
    showDesktopNotification({
      title: alert.title,
      body: alert.body,
      tag: alert.key,
      href: alert.href,
    });
  }
}

export function SupportAlertsProvider({ children }: { children: React.ReactNode }) {
  const token = useAdminToken();
  const { role } = useAuth();
  const { subscribe } = useAdminOpsRealtime();
  const canChat = canAccessAdminPage(role, 'supportChat');
  const canTickets = canAccessAdminPage(role, 'tickets');

  const [unreadChatCount, setUnreadChatCount] = useState(0);
  const [openTicketCount, setOpenTicketCount] = useState(0);
  const [recentChatAlerts, setRecentChatAlerts] = useState<SupportChatAlert[]>([]);
  const ticketBaselineRef = useRef(false);
  const chatBaselineRef = useRef(false);
  const seenTicketIdsRef = useRef(new Set<string>());
  const seenChatKeysRef = useRef(new Set<string>());
  const previousUnreadRef = useRef(0);

  const pushChatAlert = useCallback((alert: SupportChatAlert, dedupeId: string) => {
    if (seenChatKeysRef.current.has(dedupeId)) return;
    seenChatKeysRef.current.add(dedupeId);
    if (seenChatKeysRef.current.size > 200) {
      const first = seenChatKeysRef.current.values().next().value;
      if (first) seenChatKeysRef.current.delete(first);
    }
    setRecentChatAlerts((prev) => [alert, ...prev].slice(0, 6));
    announceSupportChat(alert);
  }, []);

  const dismissChatAlerts = useCallback(() => setRecentChatAlerts([]), []);

  const notifyThreadRead = useCallback((threadId: string, clearedUnread: number) => {
    const phone = String(threadId || '').trim();
    const cleared = Math.max(0, Number(clearedUnread) || 0);
    if (cleared > 0) {
      setUnreadChatCount((n) => Math.max(0, n - cleared));
      previousUnreadRef.current = Math.max(0, previousUnreadRef.current - cleared);
    }
    if (phone) {
      setRecentChatAlerts((prev) =>
        prev.filter((item) => {
          try {
            return !item.href.includes(encodeURIComponent(phone)) && !item.href.includes(phone);
          } catch {
            return !item.href.includes(phone);
          }
        }),
      );
    }
  }, []);

  const poll = useCallback(async () => {
    if (!token) return;
    try {
      if (canChat) {
        const threads = await loadSupportThreads(token, { lite: true });
        const unread = threads.reduce((sum, row) => sum + (Number(row.unread_count) || 0), 0);
        if (!chatBaselineRef.current) {
          chatBaselineRef.current = true;
          previousUnreadRef.current = unread;
        } else if (unread > previousUnreadRef.current) {
          const delta = unread - previousUnreadRef.current;
          const top = threads.find((row) => Number(row.unread_count) > 0);
          const phone = String(top?.thread_id || '').trim();
          pushChatAlert(
            {
              key: `support-poll:${phone || 'all'}:${Date.now()}`,
              title: 'رسالة دعم جديدة — الغيث',
              body:
                delta === 1
                  ? top?.last_message || 'وصلت رسالة جديدة في محادثة الدعم'
                  : `${delta} رسائل دعم جديدة غير مقروءة`,
              href: phone
                ? `/admin/support-chat?phone=${encodeURIComponent(phone)}`
                : '/admin/support-chat',
            },
            `support-poll:${phone}:${unread}`,
          );
        }
        previousUnreadRef.current = unread;
        setUnreadChatCount(unread);
      }
      if (canTickets) {
        const tickets = await loadSupportTickets(token, 'pending', { limit: 25 });
        if (!ticketBaselineRef.current) {
          tickets.forEach((t) => seenTicketIdsRef.current.add(t.id));
          ticketBaselineRef.current = true;
        } else {
          const fresh = tickets.filter((t) => !seenTicketIdsRef.current.has(t.id));
          if (fresh.length > 0) {
            const permission = getNotificationPermission();
            const enabled = isBrowserAlertsEnabled();
            if (permission === 'granted' && enabled) {
              showDesktopNotification({
                title: 'تذكرة دعم جديدة — الغيث',
                body:
                  fresh.length === 1
                    ? fresh[0].subject || 'تذكرة دعم جديدة'
                    : `${fresh.length} تذاكر دعم جديدة`,
                tag: `support-ticket:${fresh[0].id}`,
                href: '/admin/tickets',
              });
              playAlertSound();
            }
            fresh.forEach((t) => seenTicketIdsRef.current.add(t.id));
          }
        }
        setOpenTicketCount(tickets.length);
      }
    } catch {
      // ignore
    }
  }, [canChat, canTickets, pushChatAlert, token]);

  useEffect(() => {
    if (!token || (!canChat && !canTickets)) return undefined;
    void poll();
    const timer = window.setInterval(() => void poll(), POLL_MS);
    return () => window.clearInterval(timer);
  }, [canChat, canTickets, poll, token]);

  useEffect(() => {
    if (!canTickets && !canChat) return undefined;
    return subscribe((event) => {
      const type = String(event.type || '').trim();
      if (type === 'support_ticket') {
        if (!canTickets) return;
        const id = String(event.id || '').trim();
        if (id && !seenTicketIdsRef.current.has(id)) {
          seenTicketIdsRef.current.add(id);
          const permission = getNotificationPermission();
          const enabled = isBrowserAlertsEnabled();
          if (permission === 'granted' && enabled) {
            showDesktopNotification({
              title: 'تذكرة دعم جديدة — الغيث',
              body: 'وصلت تذكرة دعم جديدة — راجع قسم التذاكر',
              tag: `support-ticket:${id}`,
              href: '/admin/tickets',
            });
            playAlertSound();
          }
          setOpenTicketCount((n) => n + 1);
        }
        return;
      }
      if (type === 'support_message') {
        if (!canChat) return;
        const threadId = String(event.threadId || event.id || '').trim();
        const title = String(event.title || 'رسالة دعم جديدة — الغيث').trim();
        const body = String(event.body || event.preview || 'وصلت رسالة جديدة في محادثة الدعم').trim();
        const messageId = String(event.id || '').trim();
        pushChatAlert(
          {
            key: `support-msg:${messageId || threadId}:${Date.now()}`,
            title,
            body,
            href: threadId
              ? `/admin/support-chat?phone=${encodeURIComponent(threadId)}`
              : '/admin/support-chat',
          },
          `support-msg:${messageId || threadId}`,
        );
        setUnreadChatCount((n) => Math.max(n + 1, 1));
        previousUnreadRef.current += 1;
        void poll();
      }
    });
  }, [canChat, canTickets, poll, pushChatAlert, subscribe]);

  const value = useMemo(
    () => ({
      unreadChatCount,
      openTicketCount,
      recentChatAlerts,
      dismissChatAlerts,
      notifyThreadRead,
      refreshUnreadNow: poll,
    }),
    [
      unreadChatCount,
      openTicketCount,
      recentChatAlerts,
      dismissChatAlerts,
      notifyThreadRead,
      poll,
    ],
  );

  return <SupportAlertsContext.Provider value={value}>{children}</SupportAlertsContext.Provider>;
}

export function useSupportAlerts(): SupportAlertsState {
  const ctx = useContext(SupportAlertsContext);
  if (!ctx) {
    throw new Error('useSupportAlerts must be used within SupportAlertsProvider');
  }
  return ctx;
}

export function SupportAlertsTopbarLinks() {
  const { role } = useAuth();
  const { unreadChatCount, openTicketCount } = useSupportAlerts();
  const canChat = canAccessAdminPage(role, 'supportChat');
  const canTickets = canAccessAdminPage(role, 'tickets');

  if (!canChat && !canTickets) return null;

  return (
    <>
      {canTickets && openTicketCount > 0 && (
        <NavLink to="/admin/tickets" className="adm-topbar-pending">
          <Ticket size={16} />
          {openTicketCount} تذكرة
        </NavLink>
      )}
      {canChat && unreadChatCount > 0 && (
        <NavLink to="/admin/support-chat" className="adm-topbar-pending">
          <Headphones size={16} />
          {unreadChatCount} رسالة
        </NavLink>
      )}
    </>
  );
}

export function SupportChatAlertsBanner() {
  const { role } = useAuth();
  const { recentChatAlerts, dismissChatAlerts } = useSupportAlerts();
  if (!canAccessAdminPage(role, 'supportChat')) return null;
  if (recentChatAlerts.length === 0) return null;

  return (
    <div className="adm-moderation-alert" role="status">
      <div className="adm-moderation-alert-head">
        <strong>
          {recentChatAlerts.length === 1
            ? 'رسالة دعم جديدة'
            : `${recentChatAlerts.length} رسائل دعم جديدة`}
        </strong>
        <button
          type="button"
          className="adm-moderation-alert-close"
          aria-label="إخفاء"
          onClick={dismissChatAlerts}
        >
          <X size={16} />
        </button>
      </div>
      <ul className="adm-moderation-alert-list">
        {recentChatAlerts.slice(0, 5).map((item) => (
          <li key={item.key}>
            <Link to={item.href} onClick={dismissChatAlerts}>
              {item.body}
            </Link>
          </li>
        ))}
      </ul>
    </div>
  );
}
