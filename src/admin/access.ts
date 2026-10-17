import type { AdminPermissions } from '../admin-types';

export const ADMIN_ACCESS_KEYS = [
  'dashboard',
  'live',
  'search',
  'orders',
  'opsSettings',
  'taxi',
  'taxiPlaces',
  'taxiDelivery',
  'phoneTaxi',
  'kashier',
  'tickets',
  'supportChat',
  'moderation',
  'accounts',
  'merchants',
  'merchantRegister',
  'drivers',
  'driverRegister',
  'couriers',
  'courierRegister',
  'customerRegister',
  'admins',
  'professionals',
  'professionalRegister',
  'professionalCategories',
  'healthBeauty',
  'pharmacyRegister',
  'labRegister',
  'doctorRegister',
  'notifications',
  'maintenance',
  'featureFlags',
  'homeCategories',
  'audit',
] as const;

export type AdminAccessKey = (typeof ADMIN_ACCESS_KEYS)[number];

const ALL = new Set<AdminAccessKey>(ADMIN_ACCESS_KEYS);

const MODERATOR_KEYS = new Set<AdminAccessKey>([
  'dashboard',
  'live',
  'search',
  'orders',
  'opsSettings',
  'taxi',
  'kashier',
  'tickets',
  'supportChat',
  'moderation',
  'accounts',
  'merchants',
  'merchantRegister',
  'drivers',
  'driverRegister',
  'couriers',
  'courierRegister',
  'customerRegister',
  'professionals',
  'professionalRegister',
  'professionalCategories',
  'healthBeauty',
  'pharmacyRegister',
  'labRegister',
  'doctorRegister',
  'audit',
]);

const SUPPORT_KEYS = new Set<AdminAccessKey>([
  'dashboard',
  'live',
  'search',
  'orders',
  'opsSettings',
  'taxi',
  'tickets',
  'supportChat',
  'accounts',
  'audit',
]);

const FINANCE_KEYS = new Set<AdminAccessKey>([
  'dashboard',
  'live',
  'search',
  'orders',
  'opsSettings',
  'taxi',
  'kashier',
]);

const CONTENT_KEYS = new Set<AdminAccessKey>([
  'dashboard',
  'search',
  'merchants',
  'moderation',
  'professionals',
  'professionalCategories',
  'healthBeauty',
  'audit',
]);

const ROLE_KEYS: Record<string, ReadonlySet<AdminAccessKey>> = {
  super_admin: ALL,
  admin: ALL,
  moderator: MODERATOR_KEYS,
  support: SUPPORT_KEYS,
  finance_viewer: FINANCE_KEYS,
  content_manager: CONTENT_KEYS,
};

export const ADMIN_ROLE_LABELS: Record<string, string> = {
  super_admin: 'مدير المنصة',
  admin: 'مدير',
  moderator: 'مشرف موافقات',
  support: 'دعم',
  finance_viewer: 'مالية (عرض)',
  content_manager: 'محتوى',
};

export function canAccessAdminPage(role: string | null | undefined, key: AdminAccessKey): boolean {
  if (!role) return key === 'dashboard';
  const keys = ROLE_KEYS[role] || SUPPORT_KEYS;
  return keys.has(key);
}

export function accessKeyForPath(pathname: string): AdminAccessKey | null {
  const p = pathname.replace(/\/+$/, '') || '/admin';
  if (p === '/admin') return 'dashboard';
  if (p.startsWith('/admin/live')) return 'live';
  if (p.startsWith('/admin/search')) return 'search';
  if (p.startsWith('/admin/orders')) return 'orders';
  if (p.startsWith('/admin/ops-settings')) return 'opsSettings';
  if (p.startsWith('/admin/kashier')) return 'kashier';
  if (p.startsWith('/admin/taxi-places')) return 'taxiPlaces';
  if (p.startsWith('/admin/taxi-delivery')) return 'taxiDelivery';
  if (p.startsWith('/admin/phone-taxi')) return 'phoneTaxi';
  if (p.startsWith('/admin/taxi-ratings')) return 'taxi';
  if (p.startsWith('/admin/taxi-cancellations')) return 'taxi';
  if (p.startsWith('/admin/taxi')) return 'taxi';
  if (p.startsWith('/admin/tickets')) return 'tickets';
  if (p.startsWith('/admin/support-chat')) return 'supportChat';
  if (p.startsWith('/admin/moderation')) return 'moderation';
  if (p.startsWith('/admin/accounts')) return 'accounts';
  if (p.startsWith('/admin/restaurants/new')) return 'merchantRegister';
  if (p.startsWith('/admin/merchants/new')) return 'merchantRegister';
  if (p.startsWith('/admin/merchants')) return 'merchants';
  if (p.startsWith('/admin/drivers/new')) return 'driverRegister';
  if (p.startsWith('/admin/drivers')) return 'drivers';
  if (p.startsWith('/admin/car-services')) return 'driverRegister';
  if (p.startsWith('/admin/couriers/new')) return 'courierRegister';
  if (p.startsWith('/admin/couriers')) return 'couriers';
  if (p.startsWith('/admin/customers/new')) return 'customerRegister';
  if (p.startsWith('/admin/admins')) return 'admins';
  if (p.startsWith('/admin/professionals/categories')) return 'professionalCategories';
  if (p.startsWith('/admin/professionals/new')) return 'professionalRegister';
  if (p.startsWith('/admin/professionals')) return 'professionals';
  if (p.startsWith('/admin/health-beauty/pharmacies/new')) return 'pharmacyRegister';
  if (p.startsWith('/admin/health-beauty/labs/new')) return 'labRegister';
  if (p.startsWith('/admin/health-beauty/doctors/new')) return 'doctorRegister';
  if (p.startsWith('/admin/health-beauty')) return 'healthBeauty';
  if (p.startsWith('/admin/notifications')) return 'notifications';
  if (p.startsWith('/admin/maintenance')) return 'maintenance';
  if (p.startsWith('/admin/app-update')) return 'maintenance';
  if (p.startsWith('/admin/feature-flags')) return 'featureFlags';
  if (p.startsWith('/admin/home-categories')) return 'homeCategories';
  if (p.startsWith('/admin/audit')) return 'audit';
  return null;
}

export function canAccessAdminPath(
  pathname: string,
  role: string | null | undefined,
  _permissions?: AdminPermissions | null,
): boolean {
  const key = accessKeyForPath(pathname);
  if (!key) return canAccessAdminPage(role, 'dashboard');
  return canAccessAdminPage(role, key);
}
