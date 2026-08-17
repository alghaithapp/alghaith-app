import React, { useEffect, useMemo, useState } from 'react';
import { NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom';
import type { LucideIcon } from 'lucide-react';
import {
  LayoutDashboard,
  Users,
  Store,
  UserPlus,
  Wrench,
  Shield,
  LogOut,
  HeartPulse,
  ChevronDown,
  Pill,
  Stethoscope,
  UserRound,
  HardHat,
  ClipboardCheck,
  Bell,
  Headphones,
  Car,
  Truck,
  MapPin,
  Construction,
  Search,
  Radio,
  Ticket,
  ShoppingBag,
  LifeBuoy,
  Settings,
  Menu,
} from 'lucide-react';
import { useAuth } from '../context/AuthContext';
import {
  ModerationAlertsBanner,
  ModerationAlertsProvider,
  useModerationAlerts,
} from '../context/ModerationAlertsContext';

type NavLeaf = {
  to: string;
  label: string;
  icon: LucideIcon;
  end?: boolean;
  badge?: 'moderation';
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
      { to: '/admin', end: true, label: 'الإحصائيات', icon: LayoutDashboard },
      { to: '/admin/live', label: 'المراقبة اللحظية', icon: Radio },
      { to: '/admin/search', label: 'بحث موحّد', icon: Search },
      { to: '/admin/orders', label: 'الطلبات', icon: ShoppingBag },
      { to: '/admin/taxi', label: 'تشغيل التكسي', icon: Car },
      { to: '/admin/taxi-places', label: 'أماكن التكسي', icon: MapPin },
      { to: '/admin/taxi-delivery', label: 'تكسي البازار', icon: Car },
    ],
  },
  {
    id: 'support',
    label: 'الدعم',
    icon: LifeBuoy,
    items: [
      { to: '/admin/tickets', label: 'تذاكر الدعم', icon: Ticket },
      { to: '/admin/support-chat', label: 'محادثات الدعم', icon: Headphones },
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
      },
    ],
  },
  {
    id: 'people',
    label: 'الحسابات والتشغيل',
    icon: Users,
    items: [
      { to: '/admin/accounts', label: 'الحسابات', icon: Users },
      { to: '/admin/merchants', end: true, label: 'التجار', icon: Store },
      { to: '/admin/merchants/new', label: 'تسجيل تاجر', icon: UserPlus },
      { to: '/admin/drivers', end: true, label: 'السائقون', icon: Car },
      { to: '/admin/drivers/new', label: 'تسجيل سائق', icon: UserPlus },
      { to: '/admin/couriers', end: true, label: 'المندوبون', icon: Truck },
      { to: '/admin/couriers/new', label: 'تسجيل مندوب', icon: UserPlus },
      { to: '/admin/customers/new', label: 'تسجيل زبون', icon: UserPlus },
      { to: '/admin/admins', label: 'المشرفين', icon: Shield },
    ],
  },
  {
    id: 'professionals',
    label: 'المهنيين',
    icon: HardHat,
    items: [
      { to: '/admin/professionals', end: true, label: 'نظرة عامة', icon: HardHat },
      { to: '/admin/professionals/list', end: true, label: 'كل المهنيين', icon: Wrench },
      { to: '/admin/professionals/pending', end: true, label: 'طلبات الموافقة', icon: UserRound },
      { to: '/admin/professionals/categories', label: 'التصنيفات', icon: Wrench },
      { to: '/admin/professionals/new', label: 'تسجيل مهني', icon: UserPlus },
    ],
  },
  {
    id: 'health',
    label: 'الصحة والجمال',
    icon: HeartPulse,
    items: [
      { to: '/admin/health-beauty', end: true, label: 'نظرة عامة', icon: HeartPulse },
      { to: '/admin/health-beauty/pharmacies', end: true, label: 'الصيدليات', icon: Pill },
      { to: '/admin/health-beauty/pharmacies/new', label: 'تسجيل صيدلية', icon: UserPlus },
      { to: '/admin/health-beauty/doctors', end: true, label: 'الأطباء', icon: Stethoscope },
      { to: '/admin/health-beauty/doctors/new', label: 'تسجيل طبيب', icon: UserRound },
    ],
  },
  {
    id: 'system',
    label: 'النظام',
    icon: Settings,
    items: [
      { to: '/admin/notifications', label: 'رسائل المستخدمين', icon: Bell },
      { to: '/admin/maintenance', label: 'وضع الصيانة', icon: Construction },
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
          <div className="adm-sidebar-brand">الغيث — الإدارة</div>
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
            <button
              type="button"
              className="adm-mobile-menu"
              aria-label="فتح القائمة"
              onClick={() => setMobileNavOpen(true)}
            >
              <Menu size={20} />
            </button>
            <span style={{ color: 'var(--adm-muted)', fontSize: '0.9rem' }}>لوحة التحكم</span>
            <div className="adm-topbar-actions">
              <ModerationTopbarBadge />
              {role && <span className="adm-badge adm-badge-muted">{role}</span>}
            </div>
          </header>
          <main className="adm-content">
            <ModerationAlertsBanner />
            <Outlet />
          </main>
        </div>
      </div>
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
  const { total } = useModerationAlerts();
  const sections = useMemo(() => navSections, []);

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
  if (summaryLoading || total <= 0) return null;
  return (
    <NavLink to="/admin/moderation" className="adm-topbar-pending">
      <ClipboardCheck size={16} />
      {total} معلّق
    </NavLink>
  );
}
