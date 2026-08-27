export type HealthBeautySubCategoryId =
  | 'صيدلية'
  | 'أطباء وعيادات'
  | 'مختبرات طبية'
  | 'صالون رجالي'
  | 'صالون نسائي';

export const HEALTH_BEAUTY_SERVICE_ID = 'beauty';

export const HEALTH_BEAUTY_NAV: { id: string; to: string; end?: boolean; label: string }[] = [
  { id: 'overview', to: '/admin/health-beauty', end: true, label: 'نظرة عامة' },
  { id: 'pharmacies', to: '/admin/health-beauty/pharmacies', end: true, label: 'الصيدليات' },
  { id: 'pharmacies-new', to: '/admin/health-beauty/pharmacies/new', label: 'تسجيل صيدلية' },
  { id: 'labs', to: '/admin/health-beauty/labs', end: true, label: 'مختبرات طبية' },
  { id: 'labs-new', to: '/admin/health-beauty/labs/new', label: 'تسجيل مختبر' },
  { id: 'doctors', to: '/admin/health-beauty/doctors', end: true, label: 'الأطباء' },
  { id: 'doctors-new', to: '/admin/health-beauty/doctors/new', label: 'تسجيل طبيب' },
] as const;

export const HEALTH_BEAUTY_CATEGORIES: {
  id: HealthBeautySubCategoryId;
  label: string;
  listPath: string;
  registerPath: string;
  registerLabel: string;
}[] = [
  {
    id: 'صيدلية',
    label: 'الصيدليات',
    listPath: '/admin/health-beauty/pharmacies',
    registerPath: '/admin/health-beauty/pharmacies/new',
    registerLabel: 'تسجيل صيدلية',
  },
  {
    id: 'مختبرات طبية',
    label: 'مختبرات طبية',
    listPath: '/admin/health-beauty/labs',
    registerPath: '/admin/health-beauty/labs/new',
    registerLabel: 'تسجيل مختبر',
  },
  {
    id: 'أطباء وعيادات',
    label: 'الأطباء',
    listPath: '/admin/health-beauty/doctors',
    registerPath: '/admin/health-beauty/doctors/new',
    registerLabel: 'تسجيل دكتور',
  },
];

export function isPharmacyMerchant(
  merchant: { primaryServiceId?: string; serviceSubCategory?: string },
): boolean {
  const sub = String(merchant.serviceSubCategory ?? '').trim();
  if (sub !== 'صيدلية') return false;
  const primary = String(merchant.primaryServiceId ?? '').trim();
  return primary === 'beauty' || primary === 'pharmacy';
}

export function isLabMerchant(
  merchant: { primaryServiceId?: string; serviceSubCategory?: string },
): boolean {
  const sub = String(merchant.serviceSubCategory ?? '').trim();
  if (sub !== 'مختبرات طبية') return false;
  const primary = String(merchant.primaryServiceId ?? '').trim();
  return primary === 'beauty' || primary === '' || primary === 'lab';
}

/** صيدلية أو مختبر — نفس نمط التواصل وأوقات الدوام. */
export function isPharmacyLikeMerchant(
  merchant: { primaryServiceId?: string; serviceSubCategory?: string },
): boolean {
  return isPharmacyMerchant(merchant) || isLabMerchant(merchant);
}

export function isHealthBeautyMerchant(
  merchant: { primaryServiceId?: string; serviceSubCategory?: string },
): boolean {
  if (merchant.primaryServiceId === HEALTH_BEAUTY_SERVICE_ID) return true;
  const sub = String(merchant.serviceSubCategory ?? '').trim();
  return ['صيدلية', 'أطباء وعيادات', 'مختبرات طبية', 'صالون رجالي', 'صالون نسائي'].includes(sub);
}

export function matchesHealthBeautySubCategory(
  merchant: { serviceSubCategory?: string },
  subCategoryId: HealthBeautySubCategoryId | HealthBeautySubCategoryId[],
): boolean {
  const sub = String(merchant.serviceSubCategory ?? '').trim();
  const ids = Array.isArray(subCategoryId) ? subCategoryId : [subCategoryId];
  return ids.includes(sub as HealthBeautySubCategoryId);
}
