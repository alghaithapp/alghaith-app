import React, { Suspense, useEffect, useMemo, useState } from 'react';
import { NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom';
import type { LucideIcon } from 'lucide-react';
import {
  LayoutDashboard,
  Users,
  Store,
  UserPlus,
  Shield,
  LogOut,
  HeartPulse,
  ChevronDown,
  HardHat,
  ClipboardCheck,
  Bell,
  Headphones,
  Car,
  Truck,
  MapPin,
  Construction,
  Flag,
  LayoutGrid,
  Search,
  Radio,
  Ticket,
  ShoppingBag,
  LifeBuoy,
  Settings,
  Menu,
  History,
  Star,
  Ban,
  Smartphone,
  Phone,
  X,
  UtensilsCrossed,
} from 'lucide-react';
import { useAuth } from '../context/AuthContext';
import {
  ADMIN_ROLE_LABELS,
  canAccessAdminPage,
  canAccessAdminPath,
  type AdminAccessKey,
} from '../access';
import { AdminOpsRealtimeProvider } from '../context/AdminOpsRealtimeContext';
import {
  DesktopOrderAlertsBanner,
  DesktopOrderAlertsProvider,
  OrderAlertsTopbarToggle,
} from '../context/DesktopOrderAlertsContext';
import {
  AdminInboxNotificationsProvider,
  AdminInboxTopbarButton,
} from '../context/AdminInboxNotificationsContext';
import {
  SupportAlertsProvider,
  SupportAlertsTopbarLinks,
  SupportChatAlertsBanner,
  useSupportAlerts,
} from '../context/SupportAlertsContext';
import {
  ModerationAlertsBanner,
  ModerationAlertsProvider,
  useModerationAlerts,
} from '../context/ModerationAlertsContext';
import { ensureAdminServiceWorker } from '../utils/browserNotifications';

type NavLeaf = {
  to: string;
  label: string;
  icon: LucideIcon;
  end?: boolean;
  badge?: 'moderation' | 'supportChat' | 'orders';
  access: AdminAccessKey;
};

type NavSection = {
  id: string;
  label: string;
  icon: LucideIcon;
  defaultOpen?: boolean;
  items: NavLeaf[];
};

const navSections: NavSection[] = [
  {
    id: 'ops',
    label: 'غرفة العمليات',
    icon: Radio,
    defaultOpen: true,
    items: [
      { to: '/admin', end: true, label: 'الإحصائيات', icon: LayoutDashboard, access: 'dashboard' },
      { to: '/admin/live', label: 'المراقبة اللحظية', icon: Radio, access: 'live' },
      { to: '/admin/search', label: 'بحث موحّد', icon: Search, access: 'search' },
      { to: '/admin/orders', label: 'الطلبات', icon: ShoppingBag, access: 'orders', badge: 'orders' },
      { to: '/admin/ops-settings', label: 'إعدادات التشغيل', icon: Settings, access: 'opsSettings' },
    ],
  },
  {
    id: 'taxi',
    label: 'التكسي',
    icon: Car,
    items: [
      { to: '/admin/taxi', label: 'تشغيل التكسي', icon: Car, access: 'taxi' },
      { to: '/admin/taxi-cancellations', label: 'إلغاءات الكباتن', icon: Ban, access: 'taxi' },
      { to: '/admin/taxi-ratings', label: 'تقييمات التكسي', icon: Star, access: 'taxi' },
      { to: '/admin/taxi-places', label: 'أماكن التكسي', icon: MapPin, access: 'taxiPlaces' },
      { to: '/admin/taxi-delivery', label: 'تكسي البازار', icon: Car, access: 'taxiDelivery' },
      { to: '/admin/phone-taxi', label: 'طلب سيارة هاتفياً', icon: Phone, access: 'phoneTaxi' },
    ],
  },
  {
    id: 'kashier',
    label: 'كاشير الغيث',
    icon: Store,
    items: [
      { to: '/admin/kashier', label: 'إدارة الكاشير', icon: Store, access: 'kashier' },
    ],
  },
  {
    id: 'support',
    label: 'الدعم',
    icon: LifeBuoy,
    items: [
      { to: '/admin/tickets', label: 'تذاكر الدعم', icon: Ticket, access: 'tickets' },
      {
        to: '/admin/support-chat',
        label: 'محادثات الدعم',
        icon: Headphones,
        badge: 'supportChat',
        access: 'supportChat',
      },
    ],
  },
  {
    id: 'moderation',
    label: 'الموافقات',
    icon: ClipboardCheck,
    items: [
      {
        to: '/admin/moderation',
        end: true,
        label: 'الموافقات',
        icon: ClipboardCheck,
        badge: 'moderation',
        access: 'moderation',
      },
      {
        to: '/admin/moderation/global-store-verifications',
        label: 'توثيق الأرقام والأكواد',
        icon: Shield,
        access: 'moderation',
      },
    ],
  },
  {
    id: 'people',
    label: 'الحسابات',
    icon: Users,
    items: [
      { to: '/admin/accounts', label: 'الحسابات', icon: Users, access: 'accounts' },
      { to: '/admin/merchants', end: true, label: 'التجار', icon: Store, access: 'merchants' },
      { to: '/admin/drivers', end: true, label: 'السائقون', icon: Car, access: 'drivers' },
      { to: '/admin/couriers', end: true, label: 'المندوبون', icon: Truck, access: 'couriers' },
      { to: '/admin/admins', label: 'المشرفين', icon: Shield, access: 'admins' },
    ],
  },
  {
    id: 'people-register',
    label: 'تسجيل حسابات',
    icon: UserPlus,
    items: [
      { to: '/admin/merchants/new', label: 'تسجيل تاجر', icon: UserPlus, access: 'merchantRegister' },
      { to: '/admin/restaurants/new', label: 'تسجيل مطعم', icon: UtensilsCrossed, access: 'merchantRegister' },
      { to: '/admin/drivers/new', label: 'تسجيل سائق', icon: UserPlus, access: 'driverRegister' },
      { to: '/admin/car-services/new', label: 'تسجيل حمل ومعدات', icon: Truck, access: 'driverRegister' },
      { to: '/admin/couriers/new', label: 'تسجيل مندوب', icon: UserPlus, access: 'courierRegister' },
      { to: '/admin/customers/new', label: 'تسجيل زبون', icon: UserPlus, access: 'customerRegister' },
    ],
  },
  {
    id: 'professionals',
    label: 'المهنيين',
    icon: HardHat,
    items: [
      { to: '/admin/professionals', end: true, label: 'إدارة المهنيين', icon: HardHat, access: 'professionals' },
    ],
  },
  {
    id: 'health',
    label: 'الصحة والجمال',
    icon: HeartPulse,
    items: [
      { to: '/admin/health-beauty', end: true, label: 'الصحة والجمال', icon: HeartPulse, access: 'healthBeauty' },
    ],
  },
  {
    id: 'system',
    label: 'النظام',
    icon: Settings,
    items: [
      { to: '/admin/notifications', label: 'رسائل المستخدمين', icon: Bell, access: 'notifications' },
      { to: '/admin/feature-flags', label: 'أعلام الميزات', icon: Flag, access: 'featureFlags' },
      { to: '/admin/home-categories', label: 'أقسام الرئيسية', icon: LayoutGrid, access: 'homeCategories' },
      { to: '/admin/maintenance', label: 'وضع الصيانة', icon: Construction, access: 'maintenance' },
      { to: '/admin/app-update', label: 'تحديث التطبيق', icon: Smartphone, access: 'maintenance' },
      { to: '/admin/audit', label: 'سجل التدقيق', icon: History, access: 'audit' },
    ],
  },
];

function pathMatchesLeaf(pathname: string, item: NavLeaf) {
  // Exact dashboard only — avoid treating every /admin/* page as "ops"
  if (item.to === '/admin' && item.end) {
    return pathname === '/admin' || pathname === '/admin/';
  }
  // Section open detection uses prefix so detail routes keep the parent group open
  return pathname === item.to || pathname.startsWith(`${item.to}/`);
}

function sectionMatchesPath(section: NavSection, pathname: string) {
  return section.items.some((item) => pathMatchesLeaf(pathname, item));
}

function initialOpenState(pathname: string): Record<string, boolean> {
  const open: Record<string, boolean> = {};
  for (const section of navSections) {
    open[section.id] = Boolean(section.defaultOpen) || sectionMatchesPath(section, pathname);
  }
  return open;
}

export function AdminShell() {
  const { role, setToken } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const [openSections, setOpenSections] = useState(() => initialOpenState(location.pathname));
  const [mobileNavOpen, setMobileNavOpen] = useState(false);

  // إغلاق درج الجوال عند تغيير الصفحة
  useEffect(() => {
    setMobileNavOpen(false);
  }, [location.pathname]);

  // أرقام لاتينية في كل لوحة الأدمن (حتى مع نظام ويندوز عربي)
  useEffect(() => {
    document.documentElement.setAttribute('lang', 'ar-IQ-u-nu-latn');
  }, []);

  // Service Worker لإشعارات النظام على الهاتف + فتح الرابط عند الضغط على الإشعار
  useEffect(() => {
    void ensureAdminServiceWorker();
    if (!('serviceWorker' in navigator)) return undefined;
    const onMessage = (event: MessageEvent) => {
      const data = event.data && typeof event.data === 'object' ? event.data : null;
      if (!data || data.type !== 'ADMIN_NOTIFICATION_CLICK') return;
      const href = String(data.href || '/admin/').trim() || '/admin/';
      navigate(href.startsWith('/admin') ? href : '/admin/');
    };
    navigator.serviceWorker.addEventListener('message', onMessage);
    return () => navigator.serviceWorker.removeEventListener('message', onMessage);
  }, [navigate]);

  useEffect(() => {
    if (!mobileNavOpen) return;
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.body.style.overflow = prev;
    };
  }, [mobileNavOpen]);

  useEffect(() => {
    setOpenSections((prev) => {
      const next = { ...prev };
      let changed = false;
      for (const section of navSections) {
        if (sectionMatchesPath(section, location.pathname) && !next[section.id]) {
          next[section.id] = true;
          changed = true;
        }
      }
      return changed ? next : prev;
    });
  }, [location.pathname]);

  const logout = () => {
    setToken(null);
    navigate('/admin/login');
  };

  const toggleSection = (id: string) => {
    setOpenSections((prev) => ({ ...prev, [id]: !prev[id] }));
  };

  return (
    <ModerationAlertsProvider>
      <AdminOpsRealtimeProvider>
        <DesktopOrderAlertsProvider>
          <SupportAlertsProvider>
            <AdminInboxNotificationsProvider>
      <div className="admin-v2 adm-shell">
        {mobileNavOpen && (
          <button
            type="button"
            className="adm-drawer-backdrop"
            aria-label="إغلاق القائمة"
            onClick={() => setMobileNavOpen(false)}
          />
        )}
        <aside className={`adm-sidebar${mobileNavOpen ? ' open' : ''}`}>
          <div className="adm-sidebar-brand">
            <span>الغيث — الإدارة</span>
            <button
              type="button"
              className="adm-mobile-menu adm-sidebar-close"
              aria-label="إغلاق القائمة"
              onClick={() => setMobileNavOpen(false)}
            >
              <X size={20} />
            </button>
          </div>
          <nav className="adm-nav">
            <SidebarNavSections openSections={openSections} onToggle={toggleSection} pathname={location.pathname} />
          </nav>
          <div className="adm-sidebar-footer">
            <button type="button" className="adm-btn adm-btn-secondary" style={{ width: '100%' }} onClick={logout}>
              <LogOut size={16} />
              تسجيل الخروج
            </button>
          </div>
        </aside>
        <div className="adm-main">
          <header className="adm-topbar">
            <div className="adm-topbar-start">
              <button
                type="button"
                className="adm-mobile-menu"
                aria-label="فتح القائمة"
                onClick={() => setMobileNavOpen(true)}
              >
                <Menu size={20} />
              </button>
              <span className="adm-topbar-title">لوحة التحكم</span>
            </div>
            <div className="adm-topbar-actions">
              <AdminInboxTopbarButton />
              <SupportAlertsTopbarLinks />
              <OrderAlertsTopbarToggle />
              <ModerationTopbarBadge />
              {role && (
                <span className="adm-badge adm-badge-muted adm-topbar-role">
                  {ADMIN_ROLE_LABELS[role] || role}
                </span>
              )}
            </div>
          </header>
          <main className="adm-content">
            <DesktopOrderAlertsBanner />
            <SupportChatAlertsBanner />
            {canAccessAdminPage(role, 'moderation') ? <ModerationAlertsBanner /> : null}
            {canAccessAdminPath(location.pathname, role) ? (
              <Suspense
                fallback={
                  <p style={{ color: 'var(--adm-muted)', padding: 16 }}>
                    جاري تحميل الصفحة...
                  </p>
                }
              >
                <Outlet />
              </Suspense>
            ) : (
              <p className="adm-error">ليست لديك صلاحية لعرض هذه الصفحة حسب دورك.</p>
            )}
          </main>
        </div>
      </div>
            </AdminInboxNotificationsProvider>
          </SupportAlertsProvider>
        </DesktopOrderAlertsProvider>
      </AdminOpsRealtimeProvider>
    </ModerationAlertsProvider>
  );
}

function SidebarNavSections({
  openSections,
  onToggle,
  pathname,
}: {
  openSections: Record<string, boolean>;
  onToggle: (id: string) => void;
  pathname: string;
}) {
  const { total, counts } = useModerationAlerts();
  const { unreadChatCount } = useSupportAlerts();
  const { role } = useAuth();
  const sections = useMemo(
    () =>
      navSections
        .map((section) => ({
          ...section,
          items: section.items.filter((item) => canAccessAdminPage(role, item.access)),
        }))
        .filter((section) => section.items.length > 0),
    [role],
  );

  return (
    <>
      {sections.map((section) => {
        const isOpen = Boolean(openSections[section.id]);
        const isActive = sectionMatchesPath(section, pathname);
        const SectionIcon = section.icon;

        return (
          <div key={section.id} className="adm-nav-group">
            <button
              type="button"
              className={`adm-nav-group-toggle${isOpen ? ' open' : ''}${isActive ? ' active' : ''}`}
              onClick={() => onToggle(section.id)}
              aria-expanded={isOpen}
            >
              <span className="adm-nav-group-label">
                <SectionIcon size={18} />
                {section.label}
              </span>
              <ChevronDown size={16} className="adm-nav-chevron" />
            </button>
            {isOpen && (
              <div className="adm-nav-sub">
                {section.items.map(({ to, end, label, icon: Icon, badge }) => (
                  <NavLink key={to} to={to} end={end} className={({ isActive }) => (isActive ? 'active' : '')}>
                    <Icon size={16} />
                    <span className="adm-nav-label">{label}</span>
                    {badge === 'moderation' && total > 0 ? (
                      <span className="adm-nav-badge">{total > 99 ? '99+' : total}</span>
                    ) : null}
                    {badge === 'orders' && (counts?.orders ?? 0) > 0 ? (
                      <span className="adm-nav-badge">
                        {(counts?.orders ?? 0) > 99 ? '99+' : counts?.orders}
                      </span>
                    ) : null}
                    {badge === 'supportChat' && unreadChatCount > 0 ? (
                      <span className="adm-nav-badge">
                        {unreadChatCount > 99 ? '99+' : unreadChatCount}
                      </span>
                    ) : null}
                  </NavLink>
                ))}
              </div>
            )}
          </div>
        );
      })}
    </>
  );
}

function ModerationTopbarBadge() {
  const { total, summaryLoading } = useModerationAlerts();
  const { role } = useAuth();
  if (!canAccessAdminPage(role, 'moderation')) return null;
  if (summaryLoading || total <= 0) return null;
  return (
    <NavLink to="/admin/moderation" className="adm-topbar-pending">
      <ClipboardCheck size={16} />
      {total} معلّق
    </NavLink>
  );
}
