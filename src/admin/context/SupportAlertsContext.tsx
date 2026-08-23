import React, {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import { NavLink } from 'react-router-dom';
import { Headphones, Ticket } from 'lucide-react';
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

const POLL_MS = 20_000;

type SupportAlertsState = {
  unreadChatCount: number;
  openTicketCount: number;
};

const SupportAlertsContext = createContext<SupportAlertsState | null>(null);

export function SupportAlertsProvider({ children }: { children: React.ReactNode }) {
  const token = useAdminToken();
  const { role } = useAuth();
  const { subscribe } = useAdminOpsRealtime();
  const canChat = canAccessAdminPage(role, 'supportChat');
  const canTickets = canAccessAdminPage(role, 'tickets');

  const [unreadChatCount, setUnreadChatCount] = useState(0);
  const [openTicketCount, setOpenTicketCount] = useState(0);
  const ticketBaselineRef = useRef(false);
  const seenTicketIdsRef = useRef(new Set<string>());

  const poll = useCallback(async () => {
    if (!token) return;
    try {
      if (canChat) {
        const threads = await loadSupportThreads(token);
        const unread = threads.reduce((sum, row) => sum + (row.unread_count || 0), 0);
        setUnreadChatCount(unread);
      }
      if (canTickets) {
        const tickets = await loadSupportTickets(token, 'pending');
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
  }, [canChat, canTickets, token]);

  useEffect(() => {
    if (!token || (!canChat && !canTickets)) return undefined;
    void poll();
    const timer = window.setInterval(() => void poll(), POLL_MS);
    return () => window.clearInterval(timer);
  }, [canChat, canTickets, poll, token]);

  useEffect(() => {
    if (!canTickets) return undefined;
    return subscribe((event) => {
      if (String(event.type || '').trim() !== 'support_ticket') return;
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
    });
  }, [canTickets, subscribe]);

  const value = useMemo(
    () => ({ unreadChatCount, openTicketCount }),
    [unreadChatCount, openTicketCount],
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
