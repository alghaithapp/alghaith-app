import type {
  AdminAccountSummary,
  AdminAccountsPage,
  AdminAuditLog,
  AdminLiveOverview,
  AdminOpsOrder,
  AdminPermissions,
  AdminReports,
  AdminSearchResult,
  AdminSession,
  AdminSummary,
  AdminTaxiComplaint,
  AdminTaxiCaptainStats,
  AdminTaxiTrip,
  AdminTaxiDriverCancellation,
  AdminDeliveryAssigneeCancellation,
  AdminMerchantReview,
  AppUpdatePolicy,
  LiveStoreVersionInfo,
  MaintenancePolicy,
  CourierSummary,
  DriverSummary,
  DriverPreRegisterPayload,
  DriverPreRegisterResponse,
  HomeCategoriesConfig,
  HomeCategoryPlatformOverride,
  MerchantDetails,
  MerchantPreRegisterPayload,
  MerchantPreRegisterResponse,
  MerchantSummary,
  ModerationPendingSummary,
  PendingProductSummary,
  GlobalStorePhoneVerificationRequest,
  UnverifiedGlobalStore,
  AuthPhoneVerificationRequest,
  ProductPlacementPayload,
  ProfessionalPreRegisterPayload,
  ProfessionalPreRegisterResponse,
  ProfessionalCategoriesConfig,
  ProfessionalCategoryItem,
  ProfessionalSummary,
  ProfessionalDetails,
  CourierPreRegisterPayload,
  CourierPreRegisterResponse,
  DoctorPharmacyPreRegisterPayload,
  DoctorPharmacyPreRegisterResponse,
  CustomerPreRegisterPayload,
  CustomerPreRegisterResponse,
  SupportTicket,
  ToggleBazaarResponse,
  TaxiPlacesListResponse,
  TaxiSavedPlace,
  FeatureFlagsConfig,
  TaxiDeliveryConfig,
  PhoneTaxiConfig,
} from './admin-types';

const DEFAULT_DATABASE_API_BASE = 'https://alghaith-app-production.up.railway.app';

function normalizeBaseUrl(input: string | undefined, fallback: string) {
  const raw = String(input || '').trim();
  if (!raw) return fallback;
  return raw.replace(/\/+$/, '');
}

function resolveApiBaseUrl(envValue: string | undefined, fallback: string) {
  if (!import.meta.env.DEV) {
    return fallback;
  }
  return normalizeBaseUrl(envValue, fallback);
}

export const DATABASE_API_BASE_URL = resolveApiBaseUrl(
  import.meta.env.VITE_BACKEND_URL,
  DEFAULT_DATABASE_API_BASE,
);
// لوحة الإدارة تستخدم نفس Railway لإرسال/تحقق OTP حتى تكون الجلسة متوافقة.
export const PHONE_AUTH_BASE_URL = resolveApiBaseUrl(
  import.meta.env.VITE_PHONE_AUTH_URL,
  DEFAULT_DATABASE_API_BASE,
);

let tauriInvoke: ((cmd: string, args?: Record<string, unknown>) => Promise<unknown>) | null = null;
let tauriProbeDone = false;

async function getTauriInvoke() {
  if (tauriProbeDone) return tauriInvoke;
  tauriProbeDone = true;
  try {
    const isTauriRuntime =
      typeof window !== 'undefined' &&
      Boolean((window as Window & { isTauri?: boolean }).isTauri);
    if (!isTauriRuntime) {
      tauriInvoke = null;
      return null;
    }
    const mod = await import('@tauri-apps/api/core');
    if (typeof mod?.invoke === 'function') {
      tauriInvoke = mod.invoke;
    }
  } catch {
    tauriInvoke = null;
  }
  return tauriInvoke;
}

export class ApiError extends Error {
  status: number;
  code?: string;

  constructor(message: string, status = 500, code?: string) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
    this.code = code;
  }
}

function throwHttpError(status: number, payload: unknown, fallback: string): never {
  const record = payload && typeof payload === 'object' ? (payload as Record<string, unknown>) : null;
  let msg =
    record && typeof record.message === 'string' && record.message.trim()
      ? record.message
      : fallback;
  if (/aborted|AbortError|timeout|مهلة/i.test(msg)) {
    msg = 'الخادم مشغول أو بطيء حالياً. حدّث الصفحة وحاول مرة أخرى.';
  }
  if (status === 429 || /too many requests/i.test(msg)) {
    msg = 'الخادم مشغول مؤقتاً (طلبات كثيرة). انتظر لحظات ثم أعد المحاولة.';
  }
  const code = record && typeof record.code === 'string' ? record.code : undefined;
  throw new ApiError(msg, status, code);
}

async function request<T>(
  baseUrl: string,
  path: string,
  options: RequestInit & { token?: string; timeoutMs?: number } = {},
): Promise<T> {
  const url = `${baseUrl}${path}`;
  const headers: Record<string, string> = {
    Accept: 'application/json, text/plain, */*',
    'Content-Type': 'application/json',
  };
  if (options.token) {
    headers['Authorization'] = `Bearer ${options.token}`;
  }

  const invoke = await getTauriInvoke();
  const rawBody =
    options.body == null
      ? undefined
      : typeof options.body === 'string'
        ? options.body
        : JSON.stringify(options.body);

  if (invoke) {
    // Use Rust backend via Tauri IPC — no CORS issues
    const raw = await invoke('api_request', {
      url,
      method: options.method || 'GET',
      headers,
      body: rawBody ?? null,
    }) as string;

    const newlineIdx = raw.indexOf('\n');
    const statusCode = parseInt(raw.substring(0, newlineIdx), 10);
    const body = raw.substring(newlineIdx + 1);

    if (!body) {
      if (statusCode >= 400) throwHttpError(statusCode, null, `Request failed (${statusCode})`);
      return null as T;
    }

    if (/^\s*</.test(body)) {
      throw new ApiError('الخادم أعاد صفحة HTML بدل JSON.', statusCode || 500);
    }

    let payload: unknown;
    try {
      payload = JSON.parse(body);
    } catch {
      throw new ApiError('استجابة غير متوقعة من الخادم.', statusCode || 500);
    }

    if (statusCode >= 400) {
      throwHttpError(statusCode, payload, `Request failed (${statusCode})`);
    }

    return payload as T;
  }

  // Browser fallback — use native fetch (with timeout so login never hangs forever)
  const timeoutMs = options.timeoutMs ?? 20000;
  const controller = new AbortController();
  const externalSignal = options.signal;
  const onExternalAbort = () => controller.abort();
  if (externalSignal) {
    if (externalSignal.aborted) controller.abort();
    else externalSignal.addEventListener('abort', onExternalAbort, { once: true });
  }
  const timeoutId = window.setTimeout(() => controller.abort(), timeoutMs);

  let response: Response;
  try {
    const { token: _token, signal: _signal, timeoutMs: _timeoutMs, ...fetchInit } = options;
    response = await fetch(url, {
      ...fetchInit,
      method: options.method || 'GET',
      headers,
      body: rawBody,
      signal: controller.signal,
    });
  } catch (error) {
    if (
      (error instanceof DOMException && error.name === 'AbortError') ||
      (error instanceof Error && /aborted|AbortError/i.test(error.message))
    ) {
      throw new ApiError('الخادم مشغول أو بطيء حالياً. حدّث الصفحة وحاول مرة أخرى.', 0);
    }
    throw error;
  } finally {
    window.clearTimeout(timeoutId);
    if (externalSignal) externalSignal.removeEventListener('abort', onExternalAbort);
  }

  const text = await response.text();

  if (!text) {
    if (!response.ok) throwHttpError(response.status, null, `Request failed (${response.status})`);
    return null as T;
  }

  if (/^\s*</.test(text)) {
    throw new ApiError('الخادم أعاد صفحة HTML بدل JSON.', response.status || 500);
  }

  let payload: unknown;
  try {
    payload = JSON.parse(text);
  } catch {
    throw new ApiError('استجابة غير متوقعة من الخادم.', response.status || 500);
  }

  if (!response.ok) {
    throwHttpError(response.status, payload, `Request failed (${response.status})`);
  }

  return payload as T;
}

export async function sendCode(phone: string, channel = 'sms') {
  await request(PHONE_AUTH_BASE_URL, '/auth/send-code', {
    method: 'POST',
    body: JSON.stringify({ phone, channel }),
  });
}

export async function verifyCode(phone: string, code: string): Promise<AdminSession> {
  return request<AdminSession>(PHONE_AUTH_BASE_URL, '/auth/verify-code', {
    method: 'POST',
    body: JSON.stringify({ phone, code }),
  });
}

export async function loadAdminReports(
  token: string,
  mode: 'lite' | 'full' = 'full',
): Promise<AdminReports> {
  return request<AdminReports>(
    DATABASE_API_BASE_URL,
    `/db/admin/reports?mode=${mode === 'lite' ? 'lite' : 'full'}`,
    {
      token,
      timeoutMs: mode === 'lite' ? 12000 : 30000,
    },
  );
}

export async function loadMerchants(
  token: string,
  opts: { lite?: boolean } = {},
): Promise<MerchantSummary[]> {
  const qs = opts.lite ? '?lite=1' : '';
  return request<MerchantSummary[]>(DATABASE_API_BASE_URL, `/db/admin/merchants${qs}`, {
    token,
    timeoutMs: opts.lite ? 20000 : 45000,
  });
}

export async function loadProfessionals(token: string): Promise<ProfessionalSummary[]> {
  return request<ProfessionalSummary[]>(DATABASE_API_BASE_URL, '/db/admin/professionals', { token });
}

export async function loadProfessionalDetails(
  token: string,
  professionalPhone: string,
  professionId?: string,
): Promise<ProfessionalDetails> {
  const q = new URLSearchParams({ professionalPhone });
  const pid = professionId?.trim();
  if (pid) q.set('professionId', pid);
  return request<ProfessionalDetails>(
    DATABASE_API_BASE_URL,
    `/db/admin/professional-details?${q.toString()}`,
    { token },
  );
}

export async function toggleMerchantApproval(
  token: string,
  merchantPhone: string,
  isApproved: boolean,
  professionId?: string,
) {
  const body: Record<string, unknown> = { merchantPhone, isApproved };
  const pid = professionId?.trim();
  if (pid) body.professionId = pid;
  return request(DATABASE_API_BASE_URL, '/db/admin/merchant-approval', {
    token, method: 'PUT', body: JSON.stringify(body),
  });
}

export async function loadCouriers(token: string): Promise<CourierSummary[]> {
  return request<CourierSummary[]>(DATABASE_API_BASE_URL, '/db/admin/couriers', { token });
}

export async function loadDrivers(token: string): Promise<DriverSummary[]> {
  return request<DriverSummary[]>(DATABASE_API_BASE_URL, '/db/admin/drivers', { token });
}

export async function loadAdminAccounts(token: string): Promise<AdminAccountSummary[]> {
  return request<AdminAccountSummary[]>(DATABASE_API_BASE_URL, '/db/admin/accounts', { token });
}

export async function loadAdminAccountsPage(
  token: string,
  options: { page?: number; limit?: number; q?: string; kind?: string } = {},
): Promise<AdminAccountsPage> {
  const params = new URLSearchParams();
  params.set('page', String(Math.max(1, options.page || 1)));
  params.set('limit', String(Math.min(100, Math.max(1, options.limit || 25))));
  if (options.q?.trim()) params.set('q', options.q.trim());
  if (options.kind && options.kind !== 'all') params.set('kind', options.kind);
  return request<AdminAccountsPage>(
    DATABASE_API_BASE_URL,
    `/db/admin/accounts?${params}`,
    { token },
  );
}

export async function suspendAdminAccount(
  token: string,
  accountPhone: string,
  isSuspended: boolean,
  options?: { reason?: string; scope?: 'all' | 'taxi' },
) {
  return request(DATABASE_API_BASE_URL, '/db/admin/account-suspend', {
    method: 'PUT',
    token,
    body: JSON.stringify({
      accountPhone,
      isSuspended,
      reason: options?.reason,
      scope: options?.scope,
    }),
  });
}

export type BlockedOperatorPhone = {
  phone: string;
  reason?: string;
  blockedAt?: string;
  blockedBy?: string;
};

/** أرقام محظورة من التسجيل كسائق تكسي أو مندوب توصيل. */
export async function loadBlockedOperatorPhones(token: string): Promise<BlockedOperatorPhone[]> {
  const result = await request<{ items?: BlockedOperatorPhone[] }>(
    DATABASE_API_BASE_URL,
    '/db/admin/blocked-operator-phones',
    { token },
  );
  return Array.isArray(result?.items) ? result.items : [];
}

export async function setOperatorPhoneBlocked(
  token: string,
  accountPhone: string,
  blocked: boolean,
  reason?: string,
) {
  return request(DATABASE_API_BASE_URL, '/db/admin/blocked-operator-phones', {
    method: 'PUT',
    token,
    body: JSON.stringify({ accountPhone, blocked, reason }),
  });
}

export async function updateAdminAccountRole(token: string, accountPhone: string, role: string) {
  return request(DATABASE_API_BASE_URL, '/db/admin/account-role', {
    method: 'PUT', token, body: JSON.stringify({ accountPhone, role }),
  });
}

export async function deleteAdminAccount(token: string, accountPhone: string) {
  return request(DATABASE_API_BASE_URL, '/db/admin/account', {
    method: 'DELETE', token, body: JSON.stringify({ accountPhone }),
  });
}

export async function deleteDriverAccount(token: string, driverPhone: string) {
  const params = new URLSearchParams({ driverPhone });
  return request(DATABASE_API_BASE_URL, `/db/admin/driver?${params}`, {
    method: 'DELETE',
    token,
  });
}

export async function toggleCourierApproval(token: string, courierPhone: string, isApproved: boolean) {
  return request(DATABASE_API_BASE_URL, '/db/admin/courier-approval', {
    method: 'PUT', token, body: JSON.stringify({ courierPhone, isApproved }),
  });
}

export async function rejectCourierApplication(token: string, courierPhone: string, rejectionMessageAr: string, reasonKey = 'custom') {
  return request(DATABASE_API_BASE_URL, '/db/admin/courier-rejection', {
    method: 'PUT', token, body: JSON.stringify({ courierPhone, reasonKey, rejectionMessageAr }),
  });
}

export async function toggleDriverApproval(token: string, driverPhone: string, isApproved: boolean) {
  return request(DATABASE_API_BASE_URL, '/db/admin/driver-approval', {
    method: 'PUT', token, body: JSON.stringify({ driverPhone, isApproved }),
  });
}

export async function rejectDriverApplication(token: string, driverPhone: string, rejectionMessageAr: string, reasonKey = 'custom') {
  return request(DATABASE_API_BASE_URL, '/db/admin/driver-rejection', {
    method: 'PUT', token, body: JSON.stringify({ driverPhone, reasonKey, rejectionMessageAr }),
  });
}

export async function loadMerchantDetails(token: string, merchantPhone: string): Promise<MerchantDetails> {
  return request<MerchantDetails>(DATABASE_API_BASE_URL, `/db/admin/merchant-details?${new URLSearchParams({ merchantPhone })}`, { token });
}

// -- Admin Merchant Products Management --
export async function loadAdminMerchantProducts(token: string, merchantPhone: string) {
  const q = new URLSearchParams({ merchantPhone });
  return request(DATABASE_API_BASE_URL, `/db/admin/merchant-products?${q.toString()}`, { token });
}

export async function saveAdminMerchantProduct(token: string, merchantPhone: string, productData: any) {
  return request(DATABASE_API_BASE_URL, '/db/admin/merchant-product', {
    method: 'PUT', token, body: JSON.stringify({ merchantPhone, ...productData }),
  });
}

export async function deleteAdminMerchantProduct(token: string, merchantPhone: string, id: string) {
  const q = new URLSearchParams({ merchantPhone, id });
  return request(DATABASE_API_BASE_URL, `/db/admin/merchant-product?${q.toString()}`, {
    method: 'DELETE', token,
  });
}

export async function loadPendingProducts(token: string, category?: string): Promise<PendingProductSummary[]> {
  const q = new URLSearchParams();
  if (category) q.set('category', category);
  const suffix = q.toString() ? `?${q.toString()}` : '';
  return request<PendingProductSummary[]>(DATABASE_API_BASE_URL, `/db/admin/pending-products${suffix}`, { token });
}

export async function loadPendingGlobalStoreProducts(token: string): Promise<PendingProductSummary[]> {
  return request<PendingProductSummary[]>(
    DATABASE_API_BASE_URL,
    '/db/admin/global-store-products/pending',
    { token },
  );
}

export async function loadGlobalStorePhoneVerifications(
  token: string,
): Promise<GlobalStorePhoneVerificationRequest[]> {
  return request<GlobalStorePhoneVerificationRequest[]>(
    DATABASE_API_BASE_URL,
    '/db/admin/global-store-verifications',
    { token },
  );
}

export async function markGlobalStorePhoneVerificationSent(
  token: string,
  requestId: string,
) {
  return request<GlobalStorePhoneVerificationRequest>(
    DATABASE_API_BASE_URL,
    `/db/admin/global-store-verifications/${encodeURIComponent(requestId)}/sent`,
    { method: 'POST', token },
  );
}

export async function loadUnverifiedGlobalStores(
  token: string,
): Promise<UnverifiedGlobalStore[]> {
  return request<UnverifiedGlobalStore[]>(
    DATABASE_API_BASE_URL,
    '/db/admin/global-stores/unverified',
    { token },
  );
}

export async function verifyGlobalStorePhone(
  token: string,
  storeId: string,
) {
  return request<UnverifiedGlobalStore>(
    DATABASE_API_BASE_URL,
    `/db/admin/global-stores/${encodeURIComponent(storeId)}/verify-phone`,
    { method: 'POST', token },
  );
}

export async function loadAuthPhoneVerifications(
  token: string,
): Promise<AuthPhoneVerificationRequest[]> {
  return request<AuthPhoneVerificationRequest[]>(
    DATABASE_API_BASE_URL,
    '/db/admin/auth-phone-verifications',
    { token },
  );
}

export async function markAuthPhoneVerificationSent(
  token: string,
  requestId: string,
) {
  return request<AuthPhoneVerificationRequest>(
    DATABASE_API_BASE_URL,
    `/db/admin/auth-phone-verifications/${encodeURIComponent(requestId)}/sent`,
    { method: 'POST', token },
  );
}

export async function reviewGlobalStoreProduct(
  token: string,
  productId: string,
  isApproved: boolean,
  rejectionMessageAr?: string,
) {
  return request(DATABASE_API_BASE_URL, `/db/admin/global-store-products/${encodeURIComponent(productId)}/approval`, {
    method: 'PUT',
    token,
    body: JSON.stringify({ isApproved, rejectionMessageAr }),
  });
}

export async function loadModerationPendingSummary(
  token: string,
): Promise<ModerationPendingSummary> {
  return request<ModerationPendingSummary>(
    DATABASE_API_BASE_URL,
    '/db/admin/moderation-pending-summary',
    { token },
  );
}

export async function toggleProductApproval(
  token: string,
  merchantPhone: string,
  productId: string,
  isApproved: boolean,
  rejectionMessageAr?: string,
  placement?: ProductPlacementPayload,
) {
  return request(DATABASE_API_BASE_URL, '/db/admin/product-approval', {
    method: 'PUT',
    token,
    body: JSON.stringify({
      merchantPhone,
      productId,
      isApproved,
      rejectionMessageAr,
      ...(placement || {}),
    }),
  });
}

export async function updatePendingProductPlacement(
  token: string,
  merchantPhone: string,
  productId: string,
  placement: ProductPlacementPayload,
) {
  return request(DATABASE_API_BASE_URL, '/db/admin/product-placement', {
    method: 'PUT',
    token,
    body: JSON.stringify({
      merchantPhone,
      productId,
      ...placement,
    }),
  });
}

// -- Admin Media Management --
export async function loadAdminMediaAssets(token: string, ownerType: string, ownerId: string) {
  const q = new URLSearchParams({ ownerType, ownerId });
  // In the legacy code, fetchWithToken might not exist, but request is used here
  // Wait, the API url is /media/assets, NOT /db/admin/...
  // Let's use fetch directly with the DATABASE_API_BASE_URL
  const res = await fetch(`${DATABASE_API_BASE_URL || ''}/media/assets?${q.toString()}`, {
    headers: { 'Authorization': `Bearer ${token}` }
  });
  if (!res.ok) throw new Error('Failed to load media assets');
  return res.json();
}

export async function rejectMerchantApplication(token: string, merchantPhone: string, rejectionMessageAr: string, reasonKey = 'custom') {
  return request(DATABASE_API_BASE_URL, '/db/admin/merchant-rejection', {
    token, method: 'PUT', body: JSON.stringify({ merchantPhone, reasonKey, rejectionMessageAr }),
  });
}

export async function toggleMerchantFreeze(token: string, merchantPhone: string, isFrozen: boolean) {
  return request(DATABASE_API_BASE_URL, '/db/admin/merchant-freeze', {
    method: 'PUT', token, body: JSON.stringify({ merchantPhone, isFrozen }),
  });
}

export async function syncMerchantBazaarProducts(token: string, merchantPhone: string) {
  return request<{ success: boolean; synced: number; totalEligible: number }>(
    DATABASE_API_BASE_URL, '/db/admin/merchant-bazaar-sync', {
      method: 'POST', token, body: JSON.stringify({ merchantPhone }),
    },
  );
}

export async function toggleMerchantBazaar(token: string, merchantPhone: string, isBazaarMember: boolean) {
  return request<ToggleBazaarResponse>(DATABASE_API_BASE_URL, '/db/admin/merchant-bazaar', {
    method: 'PUT', token, body: JSON.stringify({ merchantPhone, isBazaarMember }),
  });
}

export async function preRegisterMerchant(
  token: string,
  payload: MerchantPreRegisterPayload,
) {
  return request<MerchantPreRegisterResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/merchant-pre-register',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export async function registerRestaurantOwner(
  token: string,
  payload: import('./admin-types').RestaurantOwnerRegisterPayload,
) {
  return request<import('./admin-types').RestaurantOwnerRegisterResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/restaurant-owner-register',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export async function updateMerchantCategory(
  token: string,
  payload: import('./admin-types').MerchantCategoryUpdatePayload,
) {
  return request<import('./admin-types').MerchantCategoryUpdateResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/merchant-category',
    {
      method: 'PUT',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export async function updateProfessionalCategory(
  token: string,
  payload: import('./admin-types').ProfessionalCategoryUpdatePayload,
) {
  return request<import('./admin-types').ProfessionalCategoryUpdateResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/professional-category',
    {
      method: 'PUT',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export interface AdminMerchantProfilePatch {
  merchantPhone: string;
  storeName?: string;
  address?: string;
  description?: string;
  doctorPhone?: string;
  clinicPhone?: string;
  contactPhone?: string;
  specialty?: string;
  specialties?: string[];
  workingDays?: string[];
  openTime?: string;
  closeTime?: string;
  morningOpenTime?: string;
  morningCloseTime?: string;
  eveningOpenTime?: string;
  eveningCloseTime?: string;
  profileImageUrl?: string;
  clinicImageUrl?: string;
}

export async function updateAdminMerchantProfile(
  token: string,
  patch: AdminMerchantProfilePatch,
) {
  return request<{ success: boolean }>(DATABASE_API_BASE_URL, '/db/admin/merchant-profile', {
    method: 'PUT',
    token,
    body: JSON.stringify(patch),
  });
}

export async function preRegisterDriver(
  token: string,
  payload: DriverPreRegisterPayload,
) {
  return request<DriverPreRegisterResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/driver-pre-register',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export interface AdminCarServicePayload {
  ownerPhone: string;
  sub_category: 'car_truck' | 'car_machinery_construction' | 'car_machinery_agriculture';
  name_ar: string;
  car_location: string;
  car_year: string;
  car_color: string;
  contact_phone: string;
  publisher_name?: string;
  description_ar?: string;
  image?: string;
}

export async function createAdminCarService(
  token: string,
  payload: AdminCarServicePayload,
) {
  return request<{ id: string | number }>(
    DATABASE_API_BASE_URL,
    '/db/admin/car-requests',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export async function preRegisterCourier(
  token: string,
  payload: CourierPreRegisterPayload,
) {
  return request<CourierPreRegisterResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/courier-pre-register',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export async function preRegisterCustomer(
  token: string,
  payload: import('./admin-types').CustomerPreRegisterPayload,
) {
  return request<import('./admin-types').CustomerPreRegisterResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/customer-pre-register',
    { method: 'POST', token, body: JSON.stringify(payload) },
  );
}

export async function preRegisterDoctor(
  token: string,
  payload: DoctorPharmacyPreRegisterPayload,
) {
  return request<DoctorPharmacyPreRegisterResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/doctor-pre-register',
    { method: 'POST', token, body: JSON.stringify({ ...payload, subscriberPhone: payload.subscriberPhone }) },
  );
}

export async function preRegisterPharmacy(
  token: string,
  payload: DoctorPharmacyPreRegisterPayload,
) {
  return request<DoctorPharmacyPreRegisterResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/pharmacy-pre-register',
    { method: 'POST', token, body: JSON.stringify({ ...payload, subscriberPhone: payload.subscriberPhone }) },
  );
}

export async function preRegisterLab(
  token: string,
  payload: DoctorPharmacyPreRegisterPayload,
) {
  return request<DoctorPharmacyPreRegisterResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/lab-pre-register',
    {
      method: 'POST',
      token,
      body: JSON.stringify({ ...payload, subscriberPhone: payload.subscriberPhone }),
    },
  );
}

export async function preRegisterDoctorPharmacy(
  token: string,
  payload: DoctorPharmacyPreRegisterPayload,
) {
  return request<DoctorPharmacyPreRegisterResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/beauty-pre-register',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export async function preRegisterProfessional(
  token: string,
  payload: ProfessionalPreRegisterPayload,
) {
  return request<ProfessionalPreRegisterResponse>(
    DATABASE_API_BASE_URL,
    '/db/admin/professional-pre-register',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export async function loadAppUpdatePolicy(token: string): Promise<AppUpdatePolicy> {
  return request<AppUpdatePolicy>(DATABASE_API_BASE_URL, '/db/admin/app-update-policy', { token });
}

export async function saveAppUpdatePolicy(token: string, policy: Record<string, unknown>) {
  return request<{ success: boolean; policy: AppUpdatePolicy }>(DATABASE_API_BASE_URL, '/db/admin/app-update-policy', {
    method: 'PUT', token, body: JSON.stringify(policy),
  });
}

export async function loadLiveStoreVersions(token: string) {
  return request<{ ios: LiveStoreVersionInfo | null; android: LiveStoreVersionInfo | null }>(
    DATABASE_API_BASE_URL,
    '/db/admin/app-update-policy/store-live',
    { token },
  );
}

export async function publishAppUpdateFromStore(
  token: string,
  body: { platform?: 'android' | 'ios'; buildNumber?: number } = {},
) {
  return request<{ success: boolean; policy: AppUpdatePolicy; store: LiveStoreVersionInfo }>(
    DATABASE_API_BASE_URL,
    '/db/admin/app-update-policy/publish-from-store',
    { method: 'POST', token, body: JSON.stringify(body) },
  );
}

export async function loadMaintenancePolicy(token: string): Promise<MaintenancePolicy> {
  return request<MaintenancePolicy>(DATABASE_API_BASE_URL, '/db/admin/maintenance', { token });
}

export async function saveMaintenancePolicy(token: string, policy: Record<string, unknown>) {
  return request<{
    success: boolean;
    policy: MaintenancePolicy;
    enabledChanged?: boolean;
    notification?: {
      sent?: number;
      failed?: number;
      inAppCount?: number;
      message?: string;
      error?: string;
    } | null;
  }>(DATABASE_API_BASE_URL, '/db/admin/maintenance', {
    method: 'PUT', token, body: JSON.stringify(policy),
    // تغيير حالة الصيانة يبثّ للجميع — لا نقطعه قبل أن ينتهي.
    timeoutMs: 120000,
  });
}

export async function loadHomeCategoriesConfig(token: string): Promise<HomeCategoriesConfig> {
  return request<HomeCategoriesConfig>(DATABASE_API_BASE_URL, '/db/admin/home-categories', {
    method: 'GET',
    token,
  });
}

export async function saveHomeCategoriesConfig(token: string, overrides: Record<string, HomeCategoryPlatformOverride>): Promise<HomeCategoriesConfig> {
  return request<HomeCategoriesConfig>(DATABASE_API_BASE_URL, '/db/admin/home-categories', {
    method: 'PUT', token, body: JSON.stringify({ overrides }),
  });
}

export async function loadAdminProfessionalCategories(token: string): Promise<ProfessionalCategoriesConfig> {
  return request<ProfessionalCategoriesConfig>(
    DATABASE_API_BASE_URL,
    '/db/admin/professional-categories',
    { token },
  );
}

export async function saveAdminProfessionalCategories(
  token: string,
  items: ProfessionalCategoryItem[],
): Promise<ProfessionalCategoriesConfig> {
  return request<ProfessionalCategoriesConfig>(
    DATABASE_API_BASE_URL,
    '/db/admin/professional-categories',
    {
      method: 'PUT',
      token,
      body: JSON.stringify({ items }),
    },
  );
}

export async function sendPushNotification(
  token: string,
  payload: { title: string; body: string; audience: string; platform?: string; storeUpdate?: boolean },
) {
  return request<{
    sent: number;
    failed: number;
    message: string;
    tokenCount?: number;
    inAppCount?: number;
    broadcastId?: string;
  }>(
    DATABASE_API_BASE_URL,
    '/db/admin/messages/broadcast',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
      // مهلة أطول: لو ظهر البث فاشلاً وهو لا يزال يعمل يُعاد إرساله للجميع.
      timeoutMs: 120000,
    },
  );
}

export interface AdminNotification {
  id: string;
  type: string;
  title: string;
  body: string;
  data: Record<string, unknown>;
  is_read: boolean;
  created_at: string;
}

export async function loadAdminNotifications(token: string, unreadOnly = false): Promise<AdminNotification[]> {
  const qs = unreadOnly ? '?unreadOnly=true' : '';
  return request<AdminNotification[]>(DATABASE_API_BASE_URL, `/db/admin/notifications${qs}`, { token });
}

export async function markAdminNotificationsRead(token: string, ids?: string[]) {
  return request<{ success: boolean }>(DATABASE_API_BASE_URL, '/db/admin/notifications/read', {
    method: 'PUT',
    token,
    body: JSON.stringify(ids ? { ids } : {}),
  });
}

export async function loadAdminTaxiTrips(token: string, status?: string) {
  const query = status ? `?status=${encodeURIComponent(status)}` : '';
  return request<AdminTaxiTrip[]>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/trips${query}`,
    { token },
  );
}

export async function loadAdminTaxiComplaints(token: string) {
  return request<AdminTaxiTrip[]>(
    DATABASE_API_BASE_URL,
    '/db/admin/taxi/complaints',
    { token },
  );
}

// ── Admin Management ────────────────────────────────────────────────────

export interface AdminListResponse {
  admins: AdminSummary[];
  myPermissions: AdminPermissions;
}

export async function loadAllAdmins(token: string): Promise<AdminListResponse> {
  return request<AdminListResponse>(DATABASE_API_BASE_URL, '/db/admin/admins', { token });
}

export async function inviteAdmin(
  token: string,
  targetPhone: string,
  permissions: AdminPermissions,
  role = 'moderator',
) {
  return request<{ success: boolean; phone: string; permissions: AdminPermissions; role?: string }>(
    DATABASE_API_BASE_URL,
    '/db/admin/admin-invite',
    { method: 'POST', token, body: JSON.stringify({ targetPhone, permissions, role }) },
  );
}

export async function updateAdminPermissions(token: string, targetPhone: string, permissions: AdminPermissions) {
  return request<{ success: boolean; phone: string; permissions: AdminPermissions }>(
    DATABASE_API_BASE_URL,
    '/db/admin/admin-permissions',
    { method: 'PUT', token, body: JSON.stringify({ targetPhone, permissions }) },
  );
}

export async function removeAdmin(token: string, targetPhone: string) {
  return request<{ success: boolean; phone: string }>(
    DATABASE_API_BASE_URL,
    '/db/admin/admin-remove',
    { method: 'DELETE', token, body: JSON.stringify({ targetPhone }) },
  );
}

export async function loadMyAdminRole(token: string): Promise<{ role: string; permissions: AdminPermissions | null; accounts: unknown[] }> {
  return request(DATABASE_API_BASE_URL, '/db/admin/roles', { token });
}

// ── Dynamic App Config (Read) ──────────────────────────────────
async function loadAppConfig<T>(token: string, path: string): Promise<T> {
  return request<T>(DATABASE_API_BASE_URL, `/app/config/${path}`, { method: 'GET', token });
}

// ── Dynamic App Config (Write - Admin) ─────────────────────────
export async function saveAppConfig(token: string, key: string, value: unknown) {
  return request(DATABASE_API_BASE_URL, '/app/config/admin/configs', {
    method: 'PUT',
    token,
    body: JSON.stringify({ key, value }),
  });
}

export async function loadDeliveryConfig(token: string) {
  return loadAppConfig<Record<string, unknown>>(token, 'delivery-config');
}
export async function saveDeliveryConfig(token: string, value: Record<string, unknown>) {
  return saveAppConfig(token, 'delivery_config', value);
}

export async function loadTaxiPricing(token: string) {
  return loadAppConfig<Record<string, unknown>>(token, 'taxi-pricing');
}
export async function saveTaxiPricing(token: string, value: Record<string, unknown>) {
  return saveAppConfig(token, 'taxi_pricing', value);
}

export async function loadTaxiConfig(token: string) {
  return loadAppConfig<Record<string, unknown>>(token, 'taxi-config');
}
export async function saveTaxiConfig(token: string, value: Record<string, unknown>) {
  return saveAppConfig(token, 'taxi_config', value);
}

export async function loadMapDefaults(token: string) {
  return loadAppConfig<Record<string, unknown>>(token, 'map-defaults');
}
export async function saveMapDefaults(token: string, value: Record<string, unknown>) {
  return saveAppConfig(token, 'map_defaults', value);
}

export async function loadHomeCategories(token: string) {
  return loadAppConfig<{ order: string[]; categories: Record<string, { titleAr: string; enabled: boolean }> }>(token, 'home-categories');
}
export async function saveHomeCategories(token: string, value: Record<string, unknown>) {
  return saveAppConfig(token, 'home_categories', value);
}

export async function loadSubCategories(token: string) {
  return loadAppConfig<Record<string, Array<{ id: string; titleAr: string; titleEn: string }>>>(token, 'sub-categories');
}
export async function saveSubCategories(token: string, value: Record<string, unknown>) {
  return saveAppConfig(token, 'sub_categories', value);
}

export async function loadNeighborhoods(token: string) {
  return loadAppConfig<Record<string, unknown>>(token, 'neighborhoods');
}
export async function saveNeighborhoods(token: string, value: Record<string, unknown>) {
  return saveAppConfig(token, 'neighborhoods', value);
}

export async function loadTaxiPlaces(token: string) {
  return request<TaxiPlacesListResponse>(DATABASE_API_BASE_URL, '/app/config/admin/taxi-places', {
    method: 'GET',
    token,
  });
}

export async function addTaxiPlaceFromMapsUrl(
  token: string,
  payload: { mapsUrl: string; name?: string },
) {
  return request<{ place: TaxiSavedPlace; updated: boolean }>(
    DATABASE_API_BASE_URL,
    '/app/config/admin/taxi-places/from-maps-url',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export async function deleteTaxiPlace(token: string, id: string) {
  return request<{ places: TaxiSavedPlace[]; count: number }>(
    DATABASE_API_BASE_URL,
    `/app/config/admin/taxi-places/${encodeURIComponent(id)}`,
    {
      method: 'DELETE',
      token,
    },
  );
}

export async function updateTaxiPlace(
  token: string,
  id: string,
  patch: Partial<Pick<TaxiSavedPlace, 'name' | 'kind' | 'quickPick' | 'enabled' | 'subtitle' | 'serviceAreaId' | 'latitude' | 'longitude'>>,
) {
  return request<{ place: TaxiSavedPlace; places: TaxiSavedPlace[]; count: number }>(
    DATABASE_API_BASE_URL,
    `/app/config/admin/taxi-places/${encodeURIComponent(id)}`,
    {
      method: 'PATCH',
      token,
      body: JSON.stringify(patch),
    },
  );
}

export interface ExtractedTaxiPlace {
  name: string;
  latitude: number;
  longitude: number;
  category: string;
}

export async function extractTaxiPlaces(
  token: string,
  payload: { latitude: number; longitude: number; radiusKm: number; types: string[] },
) {
  return request<{ results: ExtractedTaxiPlace[]; count: number }>(
    DATABASE_API_BASE_URL,
    '/app/config/admin/taxi-places/extract',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export async function addTaxiPlacesBatch(
  token: string,
  places: ExtractedTaxiPlace[],
) {
  return request<{ added: TaxiSavedPlace[]; skipped: Array<{ name: string; reason: string }>; count: number }>(
    DATABASE_API_BASE_URL,
    '/app/config/admin/taxi-places/batch',
    {
      method: 'POST',
      token,
      body: JSON.stringify({ places }),
    },
  );
}

export async function loadFeatureFlags(token: string) {
  return request<FeatureFlagsConfig>(DATABASE_API_BASE_URL, '/app/config/admin/feature-flags', {
    method: 'GET',
    token,
  });
}

export async function saveFeatureFlags(token: string, flags: Record<string, boolean>) {
  return request<FeatureFlagsConfig>(DATABASE_API_BASE_URL, '/app/config/admin/feature-flags', {
    method: 'PUT',
    token,
    body: JSON.stringify({ flags }),
  });
}

export async function loadTaxiDeliveryConfig(token: string) {
  return request<TaxiDeliveryConfig>(DATABASE_API_BASE_URL, '/app/config/admin/taxi-delivery', {
    method: 'GET',
    token,
  });
}

export async function saveTaxiDeliveryConfig(token: string, value: TaxiDeliveryConfig) {
  return request<TaxiDeliveryConfig>(DATABASE_API_BASE_URL, '/app/config/admin/taxi-delivery', {
    method: 'PUT',
    token,
    body: JSON.stringify(value),
  });
}

export async function loadPhoneTaxiConfig(token: string) {
  return request<PhoneTaxiConfig>(DATABASE_API_BASE_URL, '/app/config/admin/phone-taxi', {
    method: 'GET',
    token,
  });
}

export async function savePhoneTaxiConfig(token: string, value: PhoneTaxiConfig) {
  return request<PhoneTaxiConfig>(DATABASE_API_BASE_URL, '/app/config/admin/phone-taxi', {
    method: 'PUT',
    token,
    body: JSON.stringify(value),
  });
}

export async function updateTaxiDeliveryFromMapsUrl(
  token: string,
  payload: { mapsUrl: string; name?: string },
) {
  return request<TaxiDeliveryConfig>(
    DATABASE_API_BASE_URL,
    '/app/config/admin/taxi-delivery/from-maps-url',
    {
      method: 'POST',
      token,
      body: JSON.stringify(payload),
    },
  );
}

export async function loadNotificationTexts(token: string) {
  return loadAppConfig<Record<string, unknown>>(token, 'notification-texts');
}
export async function saveNotificationTexts(token: string, value: Record<string, unknown>) {
  return saveAppConfig(token, 'notification_texts', value);
}

export async function loadAppTheme(token: string) {
  return loadAppConfig<Record<string, unknown>>(token, 'app-theme');
}
export async function saveAppTheme(token: string, value: Record<string, unknown>) {
  return saveAppConfig(token, 'app_theme', value);
}

export async function uploadImage(token: string, file: File): Promise<string> {
  const formData = new FormData();
  formData.append('file', file);
  formData.append('bucket', 'uploads');

  const url = `${PHONE_AUTH_BASE_URL}/upload`;
  const response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
    },
    body: formData,
  });

  const text = await response.text();
  if (!response.ok) {
    let msg = 'فشل رفع الصورة';
    try { const p = JSON.parse(text); msg = p.message || msg; } catch { msg = text || msg; }
    throw new Error(msg);
  }

  const payload = JSON.parse(text);
  if (!payload.url) throw new Error('لم يتم استلام رابط الصورة من الخادم.');
  return payload.url;
}

export interface SupportChatThread {
  thread_type: 'support';
  thread_id: string;
  other_party_phone: string;
  other_party_name: string | null;
  thread_title?: string | null;
  context_label?: string;
  last_message: string;
  last_at: string;
  unread_count: number;
  has_unread: boolean;
}

export interface SupportChatMessage {
  id: string;
  thread_type: string;
  thread_id: string;
  sender_phone: string;
  receiver_phone: string | null;
  sender_name: string | null;
  message_type: string;
  content: string;
  created_at: string;
  read_at?: string | null;
  deleted_at?: string | null;
}

export interface SupportContextOrder {
  id: string;
  orderNumber?: string;
  statusAr?: string;
  total?: number;
  createdAt?: string | null;
  href: string;
}

export interface SupportContextTrip {
  id: string;
  statusAr?: string;
  fare?: number;
  createdAt?: string | null;
  href: string;
}

export interface SupportCustomerContext {
  phone: string;
  name: string | null;
  role: string;
  roleLabel: string;
  storeName: string | null;
  orders: SupportContextOrder[];
  trips: SupportContextTrip[];
  tickets: SupportTicket[];
  conversation: {
    messageCount: number;
    firstMessageAt: string | null;
    lastMessageAt: string | null;
  };
  links: {
    account: string;
    tickets: string;
  };
  refreshedAt: string;
}

export async function loadSupportThreads(
  token: string,
  opts: { lite?: boolean } = {},
): Promise<SupportChatThread[]> {
  const qs = opts.lite ? '?lite=1' : '';
  return request<SupportChatThread[]>(
    DATABASE_API_BASE_URL,
    `/db/admin/support-threads${qs}`,
    { token, timeoutMs: opts.lite ? 12000 : 30000 },
  );
}

export async function loadSupportMessages(
  token: string,
  userPhone: string,
  options: {
    limit?: number;
    offset?: number;
    after?: string;
    before?: string;
  } = {},
): Promise<SupportChatMessage[]> {
  const encoded = encodeURIComponent(userPhone.trim());
  const params = new URLSearchParams();
  if (options.limit != null) params.set('limit', String(options.limit));
  if (options.offset != null) params.set('offset', String(options.offset));
  if (options.after?.trim()) params.set('after', options.after.trim());
  if (options.before?.trim()) params.set('before', options.before.trim());
  const query = params.toString() ? `?${params.toString()}` : '';
  const rows = await request<SupportChatMessage[]>(
    DATABASE_API_BASE_URL,
    `/db/chat/support/${encoded}${query}`,
    { token },
  );
  return Array.isArray(rows) ? rows : [];
}

export async function sendSupportMessage(
  token: string,
  userPhone: string,
  content: string,
  options: { senderName?: string; messageType?: string } = {},
): Promise<SupportChatMessage> {
  const encoded = encodeURIComponent(userPhone.trim());
  return request<SupportChatMessage>(DATABASE_API_BASE_URL, `/db/chat/support/${encoded}`, {
    method: 'POST',
    token,
    body: JSON.stringify({
      content,
      senderName: options.senderName ?? 'فريق الدعم — الغيث',
      messageType: options.messageType ?? 'text',
    }),
  });
}

export async function loadSupportContext(token: string, userPhone: string): Promise<SupportCustomerContext> {
  const encoded = encodeURIComponent(userPhone.trim());
  return request<SupportCustomerContext>(
    DATABASE_API_BASE_URL,
    `/db/admin/support-context/${encoded}`,
    { token },
  );
}

async function fileToBase64(file: File): Promise<string> {
  const arrayBuffer = await file.arrayBuffer();
  const bytes = new Uint8Array(arrayBuffer);
  let binary = '';
  for (let i = 0; i < bytes.length; i += 1) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary);
}

export async function uploadChatMediaImage(
  token: string,
  file: File,
  ownerId: string,
): Promise<string> {
  const imageBase64 = await fileToBase64(file);
  const result = await request<{
    url?: string;
    urls?: Record<string, string>;
  }>(DATABASE_API_BASE_URL, '/db/media/upload', {
    method: 'POST',
    token,
    body: JSON.stringify({
      imageBase64,
      ownerType: 'admin',
      ownerId: ownerId.trim(),
      role: 'chat',
    }),
  });

  const direct = result.url?.trim();
  if (direct) return direct;
  const urls = result.urls || {};
  for (const key of ['512', '256', 'thumbnail', 'original']) {
    const candidate = urls[key]?.trim();
    if (candidate) return candidate;
  }
  throw new Error('لم يتم استلام رابط الصورة من الخادم.');
}

export async function uploadMerchantImage(
  token: string,
  file: File,
  merchantPhone: string,
): Promise<string> {
  const imageBase64 = await fileToBase64(file);
  const result = await request<{
    url?: string;
    urls?: Record<string, string>;
  }>(DATABASE_API_BASE_URL, '/db/media/upload', {
    method: 'POST',
    token,
    body: JSON.stringify({
      imageBase64,
      ownerType: 'merchant',
      ownerId: merchantPhone.trim(),
      role: 'gallery',
    }),
  });

  const direct = result.url?.trim();
  if (direct) return direct;
  const urls = result.urls || {};
  for (const key of ['512', '256', 'thumbnail', 'original']) {
    const candidate = urls[key]?.trim();
    if (candidate) return candidate;
  }
  throw new Error('لم يتم استلام رابط الصورة من الخادم.');
}

export async function uploadOperatorDocumentImage(
  token: string,
  file: File,
  ownerType: 'driver' | 'courier',
  ownerId: string,
): Promise<string> {
  const imageBase64 = await fileToBase64(file);
  const result = await request<{
    url?: string;
    urls?: Record<string, string>;
  }>(DATABASE_API_BASE_URL, '/db/media/upload', {
    method: 'POST',
    token,
    body: JSON.stringify({
      imageBase64,
      ownerType,
      ownerId: ownerId.trim(),
      role: 'documents',
    }),
  });

  const direct = result.url?.trim();
  if (direct) return direct;
  const urls = result.urls || {};
  for (const key of ['512', '256', 'thumbnail', 'original']) {
    const candidate = urls[key]?.trim();
    if (candidate) return candidate;
  }
  throw new Error('لم يتم استلام رابط الصورة من الخادم.');
}

export async function saveOperatorDocuments(
  token: string,
  payload: {
    phone: string;
    kind: 'driver' | 'courier';
    documents: Partial<Record<import('./admin-types').OperatorDocumentKey, string>>;
  },
) {
  // لا نرسل phone في الجسم لأن وسيط المصادقة يقارنه برقم جلسة المشرف —
  // نرسل رقم المشغل المستهدف بحقل driverPhone/courierPhone بدلاً منه.
  const { phone, kind, documents } = payload;
  const body =
    kind === 'driver' ? { driverPhone: phone, kind, documents } : { courierPhone: phone, kind, documents };
  return request<{ success: boolean; documents: Record<string, string> }>(
    DATABASE_API_BASE_URL,
    '/db/admin/operator-documents',
    {
      method: 'PUT',
      token,
      body: JSON.stringify(body),
    },
  );
}

export async function markSupportThreadRead(token: string, userPhone: string) {
  const encoded = encodeURIComponent(userPhone.trim());
  return request<{ success: boolean }>(
    DATABASE_API_BASE_URL,
    `/db/chat/support/${encoded}/read`,
    { method: 'POST', token, body: '{}' },
  );
}

// ── Ops console ─────────────────────────────────────────────────────────

export async function loadAdminOrders(
  token: string,
  params: Record<string, string | undefined> = {},
) {
  const qs = new URLSearchParams();
  Object.entries(params).forEach(([k, v]) => {
    if (v) qs.set(k, v);
  });
  const query = qs.toString() ? `?${qs}` : '';
  return request<AdminOpsOrder[]>(DATABASE_API_BASE_URL, `/db/admin/orders${query}`, { token });
}

export async function adminUpdateOrderStatus(
  token: string,
  orderId: string,
  body: { statusKey?: string; deliveryStatusKey?: string; adminNote?: string },
) {
  return request<AdminOpsOrder>(
    DATABASE_API_BASE_URL,
    `/db/admin/orders/${encodeURIComponent(orderId)}/status`,
    { method: 'PUT', token, body: JSON.stringify(body) },
  );
}

export async function adminReassignCourier(
  token: string,
  orderId: string,
  body: { courierPhone?: string; courierName?: string; clear?: boolean },
) {
  return request<AdminOpsOrder>(
    DATABASE_API_BASE_URL,
    `/db/admin/orders/${encodeURIComponent(orderId)}/reassign-courier`,
    { method: 'PUT', token, body: JSON.stringify(body) },
  );
}

export async function adminCancelOrder(token: string, orderId: string, reason?: string) {
  return request<AdminOpsOrder>(
    DATABASE_API_BASE_URL,
    `/db/admin/orders/${encodeURIComponent(orderId)}/cancel`,
    { method: 'PUT', token, body: JSON.stringify({ reason }) },
  );
}

export async function adminConfirmOrderReturn(token: string, orderId: string) {
  return request<AdminOpsOrder>(
    DATABASE_API_BASE_URL,
    `/db/admin/orders/${encodeURIComponent(orderId)}/confirm-return`,
    { method: 'PUT', token, body: '{}' },
  );
}

export async function loadAdminAuditLogs(
  token: string,
  params: { entityType?: string; entityId?: string; limit?: number } = {},
) {
  const qs = new URLSearchParams();
  if (params.entityType) qs.set('entityType', params.entityType);
  if (params.entityId) qs.set('entityId', params.entityId);
  if (params.limit) qs.set('limit', String(params.limit));
  const query = qs.toString() ? `?${qs}` : '';
  return request<{ items: AdminAuditLog[] }>(
    DATABASE_API_BASE_URL,
    `/db/admin/audit-logs${query}`,
    { token },
  );
}

export async function loadAdminTaxiTripsFiltered(
  token: string,
  params: {
    status?: string;
    phone?: string;
    requestId?: string;
    period?: 'today' | 'yesterday' | 'week' | 'month' | 'all';
    page?: number;
    limit?: number;
    /** استطلاع خفيف للتنبيهات — بدون إحصاءات ثقيلة */
    lite?: boolean;
    includeStats?: boolean;
    /** عدّادات فقط بدون قائمة */
    statsOnly?: boolean;
    /** سجلات إشعارات الدفع (ثقيلة — عند التوسيع فقط) */
    includePushAudit?: boolean;
  } = {},
) {
  const qs = new URLSearchParams();
  if (params.status) qs.set('status', params.status);
  if (params.phone) qs.set('phone', params.phone);
  if (params.requestId) qs.set('requestId', params.requestId);
  if (params.period) qs.set('period', params.period);
  if (params.page) qs.set('page', String(params.page));
  if (params.limit) qs.set('limit', String(params.limit));
  if (params.lite) qs.set('lite', '1');
  if (params.includeStats === false) qs.set('includeStats', '0');
  if (params.statsOnly) qs.set('statsOnly', '1');
  if (params.includePushAudit) qs.set('includePushAudit', '1');
  const query = qs.toString() ? `?${qs}` : '';
  return request<{
    items: AdminTaxiTrip[];
    total: number;
    page: number;
    limit: number;
    deferred?: boolean;
    message?: string;
    stats?: {
      period?: 'today' | 'yesterday' | 'week' | 'month' | 'all';
      total: number;
      tripsToday: number;
      tripsYesterday?: number;
      pending: number;
      pendingInPeriod?: number;
      active: number;
      activeLive?: number;
      completed: number;
      cancelled: number;
      completedFareTotal?: number;
      avgCompletedFare?: number;
      completionRate?: number;
      cancelRate?: number;
      cancelledByCustomer?: number;
      cancelledByDriver?: number;
      cancelledByAdmin?: number;
      settled?: number;
    };
  }>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/trips${query}`,
    {
      token,
      timeoutMs: params.lite || params.statsOnly ? 15000 : params.includeStats === false ? 20000 : 45000,
    },
  );
}

export async function loadAdminTaxiCaptainLeaderboard(
  token: string,
  params: { days?: number; limit?: number; period?: 'today' | 'week' | 'month' | 'days' } = {},
) {
  const qs = new URLSearchParams();
  if (params.days) qs.set('days', String(params.days));
  if (params.limit) qs.set('limit', String(params.limit));
  if (params.period) qs.set('period', params.period);
  const query = qs.toString() ? `?${qs}` : '';
  return request<{
    days: number;
    period?: string;
    generatedAt: string;
    items: AdminTaxiCaptainStats[];
  }>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/captain-leaderboard${query}`,
    { token },
  );
}

export async function loadAdminTaxiRatings(
  token: string,
  params: {
    days?: number;
    page?: number;
    limit?: number;
    minRating?: number;
    maxRating?: number;
    phone?: string;
    needsReview?: boolean;
  } = {},
) {
  const qs = new URLSearchParams();
  if (params.days) qs.set('days', String(params.days));
  if (params.page) qs.set('page', String(params.page));
  if (params.limit) qs.set('limit', String(params.limit));
  if (params.minRating != null) qs.set('minRating', String(params.minRating));
  if (params.maxRating != null) qs.set('maxRating', String(params.maxRating));
  if (params.phone) qs.set('phone', params.phone);
  if (params.needsReview) qs.set('needsReview', '1');
  const query = qs.toString() ? `?${qs}` : '';
  return request<{
    items: AdminTaxiTrip[];
    total: number;
    page: number;
    limit: number;
    stats?: {
      total: number;
      averageRating: number;
      lowCount: number;
      withComment: number;
      needsReviewCount: number;
      days: number;
    };
  }>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/ratings${query}`,
    { token },
  );
}

export async function loadAdminTaxiTripById(token: string, tripId: string) {
  return request<AdminTaxiTrip>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/trips/${encodeURIComponent(tripId)}`,
    { token },
  );
}

export async function adminCancelTaxiTrip(token: string, tripId: string, reason?: string) {
  return request<AdminTaxiTrip>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/trips/${encodeURIComponent(tripId)}/cancel`,
    { method: 'PUT', token, body: JSON.stringify({ reason }) },
  );
}

export async function adminCompleteTaxiTrip(token: string, tripId: string) {
  return request<AdminTaxiTrip>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/trips/${encodeURIComponent(tripId)}/complete`,
    { method: 'PUT', token, body: '{}' },
  );
}

export type AdminCreateTaxiTripBody = {
  customerPhone: string;
  customerName?: string;
  pickupAddress?: string;
  dropoffAddress?: string;
  pickupLat?: number;
  pickupLng?: number;
  dropoffLat?: number;
  dropoffLng?: number;
  distanceKm?: number;
  confirmedFare?: number;
  taxiType?: string;
  tripType?: 'one_way' | 'round_trip';
  /** open = رحلة مفتوحة؛ غير ذلك = رحلة عادية */
  tripMode?: 'open' | 'normal';
  /** دقائق نقطة التوقف/الانتظار — اختيارية، وتزيد الأجرة وفق جدول الخادم. */
  waitingMinutes?: number | null;
};

export async function adminCreateTaxiTrip(token: string, body: AdminCreateTaxiTripBody) {
  return request<AdminTaxiTrip>(DATABASE_API_BASE_URL, '/db/admin/taxi/trips/create', {
    method: 'POST',
    token,
    body: JSON.stringify(body),
  });
}

export type DrivingRoutePoint = { latitude: number; longitude: number };

export type DrivingRouteResult = {
  points: DrivingRoutePoint[];
  distanceKm: number;
  distanceMeters: number;
  durationSeconds?: number;
};

/** مسار قيادة على الطرق عبر Mapbox (نفس مسار التطبيق). */
export async function fetchDrivingRoute(input: {
  pickupLat: number;
  pickupLng: number;
  dropoffLat: number;
  dropoffLng: number;
  token?: string;
}): Promise<DrivingRouteResult> {
  const payload = await request<{
    points?: DrivingRoutePoint[];
    routes?: Array<{
      points?: DrivingRoutePoint[];
      distanceKm?: number;
      distanceMeters?: number;
      durationSeconds?: number;
    }>;
    distanceKm?: number;
    distanceMeters?: number;
    durationSeconds?: number;
  }>(DATABASE_API_BASE_URL, '/maps/driving-route', {
    method: 'POST',
    token: input.token,
    body: JSON.stringify({
      pickupLatitude: input.pickupLat,
      pickupLongitude: input.pickupLng,
      dropoffLatitude: input.dropoffLat,
      dropoffLongitude: input.dropoffLng,
    }),
  });

  const primary = payload.routes?.[0];
  const points = (primary?.points?.length ? primary.points : payload.points) || [];
  const distanceMeters =
    Number(primary?.distanceMeters ?? payload.distanceMeters) || 0;
  const distanceKm =
    Number(primary?.distanceKm ?? payload.distanceKm) ||
    (distanceMeters > 0 ? distanceMeters / 1000 : 0);

  return {
    points: points.filter(
      (p) => Number.isFinite(p.latitude) && Number.isFinite(p.longitude),
    ),
    distanceKm,
    distanceMeters,
    durationSeconds: Number(primary?.durationSeconds ?? payload.durationSeconds) || undefined,
  };
}

/** تقدير أجرة التكسي من السيرفر (نفس منطق التطبيق). */
export async function estimateTaxiFare(
  token: string,
  params: {
    distanceKm: number;
    taxiType?: string;
    tripType?: 'one_way' | 'round_trip';
    pickupLat?: number;
    pickupLng?: number;
    dropoffLat?: number;
    dropoffLng?: number;
    pickupAddress?: string;
    dropoffAddress?: string;
  },
): Promise<{ fare: number; fareEconomic: number; interGovernorate: boolean }> {
  const qs = new URLSearchParams();
  qs.set('distance', String(params.distanceKm));
  qs.set('types', params.taxiType || 'economic');
  qs.set('tripType', params.tripType || 'one_way');
  if (params.pickupLat != null) qs.set('pickupLat', String(params.pickupLat));
  if (params.pickupLng != null) qs.set('pickupLng', String(params.pickupLng));
  if (params.dropoffLat != null) qs.set('dropoffLat', String(params.dropoffLat));
  if (params.dropoffLng != null) qs.set('dropoffLng', String(params.dropoffLng));
  if (params.pickupAddress) qs.set('pickupAddress', params.pickupAddress);
  if (params.dropoffAddress) qs.set('dropoffAddress', params.dropoffAddress);

  const payload = await request<{
    interGovernorate?: boolean;
    results?: Record<string, { fare?: number; fareEconomic?: number; fareSuper?: number }>;
  }>(DATABASE_API_BASE_URL, `/db/taxi/estimate-fare?${qs.toString()}`, { token });

  const typeKey = (params.taxiType || 'economic').toLowerCase();
  const row = payload.results?.[typeKey] || payload.results?.economic;
  const fare = Number(row?.fare ?? row?.fareSuper ?? 0) || 0;
  const fareEconomic = Number(row?.fareEconomic ?? fare) || fare;
  return {
    fare,
    fareEconomic,
    interGovernorate: Boolean(payload.interGovernorate),
  };
}

/** أسعار كل أنواع التكسي معاً لنفس المسافة (شاشة إنشاء رحلة باسم الزبون). */
export async function estimateTaxiFaresMulti(
  token: string,
  params: {
    distanceKm: number;
    tripType?: 'one_way' | 'round_trip';
    taxiTypes?: string[];
    pickupLat?: number;
    pickupLng?: number;
    dropoffLat?: number;
    dropoffLng?: number;
    pickupAddress?: string;
    dropoffAddress?: string;
  },
): Promise<{ fares: Record<string, number>; interGovernorate: boolean }> {
  const qs = new URLSearchParams();
  qs.set('distance', String(params.distanceKm));
  qs.set('types', (params.taxiTypes?.length ? params.taxiTypes : ['economic']).join(','));
  qs.set('tripType', params.tripType || 'one_way');
  if (params.pickupLat != null) qs.set('pickupLat', String(params.pickupLat));
  if (params.pickupLng != null) qs.set('pickupLng', String(params.pickupLng));
  if (params.dropoffLat != null) qs.set('dropoffLat', String(params.dropoffLat));
  if (params.dropoffLng != null) qs.set('dropoffLng', String(params.dropoffLng));
  if (params.pickupAddress) qs.set('pickupAddress', params.pickupAddress);
  if (params.dropoffAddress) qs.set('dropoffAddress', params.dropoffAddress);

  const payload = await request<{
    interGovernorate?: boolean;
    results?: Record<string, { fare?: number; fareEconomic?: number; fareSuper?: number }>;
  }>(DATABASE_API_BASE_URL, `/db/taxi/estimate-fare?${qs.toString()}`, { token });

  const fares: Record<string, number> = {};
  for (const [type, row] of Object.entries(payload.results || {})) {
    const fare = Number(row?.fare ?? row?.fareSuper ?? 0) || 0;
    if (fare > 0) fares[type] = fare;
  }
  return { fares, interGovernorate: Boolean(payload.interGovernorate) };
}

/** خيارات نقطة التوقف/الانتظار (مدد + رسوم) من إعدادات الخادم. */
export type TaxiStopWaitOption = { minutes: number; labelAr: string; extraFare: number };
export type TaxiStopWaitOptionsConfig = {
  cityOptions: TaxiStopWaitOption[];
  longTripOptions: TaxiStopWaitOption[];
  longTripWaitMinKm: number;
  longTripWaitFreeHours: number;
  longTripWaitHourlyFee: number;
};

export async function loadTaxiStopWaitOptions(
  token: string,
): Promise<TaxiStopWaitOptionsConfig> {
  return loadAppConfig<TaxiStopWaitOptionsConfig>(token, 'taxi-stop-wait');
}

/** عكس الترميز: إحداثيات → عنوان روسمي (لتسمية نقاط الانطلاق/الوصول). */
export async function reverseGeocodePoint(
  token: string,
  input: { lat: number; lng: number },
): Promise<{ name: string; address: string }> {
  const payload = await request<{ name?: string; address?: string }>(
    DATABASE_API_BASE_URL,
    '/maps/reverse-geocode',
    {
      method: 'POST',
      token,
      body: JSON.stringify({ latitude: input.lat, longitude: input.lng }),
    },
  );
  return {
    name: String(payload?.name || '').trim(),
    address: String(payload?.address || '').trim(),
  };
}

export async function adminAssignTaxiCaptain(
  token: string,
  tripId: string,
  body: { driverPhone: string; driverName?: string },
) {
  return request<AdminTaxiTrip>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/trips/${encodeURIComponent(tripId)}/assign-captain`,
    { method: 'PUT', token, body: JSON.stringify(body) },
  );
}

export async function adminRematchTaxiTrip(
  token: string,
  tripId: string,
  body: { reason?: string } = {},
) {
  return request<AdminTaxiTrip>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/trips/${encodeURIComponent(tripId)}/rematch`,
    { method: 'PUT', token, body: JSON.stringify(body) },
  );
}

export async function loadAdminTaxiDriverCancellations(
  token: string,
  params: { status?: string; page?: number; limit?: number } = {},
) {
  const qs = new URLSearchParams();
  if (params.status) qs.set('status', params.status);
  if (params.page) qs.set('page', String(params.page));
  if (params.limit) qs.set('limit', String(params.limit));
  const query = qs.toString() ? `?${qs.toString()}` : '';
  return request<{
    items: AdminTaxiDriverCancellation[];
    page: number;
    limit: number;
    total: number;
  }>(DATABASE_API_BASE_URL, `/db/admin/taxi/driver-cancellations${query}`, { token });
}

export async function reviewAdminTaxiDriverCancellation(
  token: string,
  cancellationId: string,
  body: { decision: 'approved' | 'rejected'; note?: string },
) {
  return request<{
    cancellation: AdminTaxiDriverCancellation;
    freeze?: { frozen?: boolean; freezeUntil?: string; rejectedToday?: number } | null;
  }>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/driver-cancellations/${encodeURIComponent(cancellationId)}/review`,
    { method: 'PUT', token, body: JSON.stringify(body) },
  );
}

export async function loadAdminDeliveryAssigneeCancellations(
  token: string,
  params: { status?: string; page?: number; limit?: number } = {},
) {
  const qs = new URLSearchParams();
  if (params.status) qs.set('status', params.status);
  if (params.page) qs.set('page', String(params.page));
  if (params.limit) qs.set('limit', String(params.limit));
  const query = qs.toString() ? `?${qs.toString()}` : '';
  return request<{
    items: AdminDeliveryAssigneeCancellation[];
    page: number;
    limit: number;
    total: number;
  }>(DATABASE_API_BASE_URL, `/db/admin/delivery/assignee-cancellations${query}`, { token });
}

export async function reviewAdminDeliveryAssigneeCancellation(
  token: string,
  cancellationId: string,
  body: { decision: 'approved' | 'rejected'; note?: string },
) {
  return request<{
    cancellation: AdminDeliveryAssigneeCancellation;
    freeze?: { frozen?: boolean; freezeUntil?: string; rejectedToday?: number } | null;
  }>(
    DATABASE_API_BASE_URL,
    `/db/admin/delivery/assignee-cancellations/${encodeURIComponent(cancellationId)}/review`,
    { method: 'PUT', token, body: JSON.stringify(body) },
  );
}

export async function adminResolveTaxiComplaint(token: string, tripId: string, note?: string) {
  return request<AdminTaxiTrip>(
    DATABASE_API_BASE_URL,
    `/db/admin/taxi/complaints/${encodeURIComponent(tripId)}/resolve`,
    { method: 'PUT', token, body: JSON.stringify({ note }) },
  );
}

export async function loadTaxiComplaints(token: string, page = 1, limit = 25) {
  return request<{
    items: AdminTaxiComplaint[];
    page: number;
    limit: number;
    total: number;
  }>(
    DATABASE_API_BASE_URL,
    `/db/taxi/complaints?page=${page}&limit=${limit}`,
    { token },
  );
}

export async function resolveTaxiComplaint(token: string, complaintId: string, note?: string) {
  return request<AdminTaxiComplaint>(
    DATABASE_API_BASE_URL,
    `/db/taxi/complaints/${encodeURIComponent(complaintId)}/resolve`,
    { method: 'PUT', token, body: JSON.stringify({ note }) },
  );
}

export async function loadMerchantReviews(
  token: string,
  params: { q?: string; page?: number; limit?: number; merchantPhone?: string } = {},
) {
  const qs = new URLSearchParams();
  if (params.q) qs.set('q', params.q);
  if (params.page) qs.set('page', String(params.page));
  if (params.limit) qs.set('limit', String(params.limit));
  if (params.merchantPhone) qs.set('merchantPhone', params.merchantPhone);
  const query = qs.toString() ? `?${qs}` : '';
  return request<{
    items: AdminMerchantReview[];
    page: number;
    limit: number;
    total: number;
    q: string;
  }>(DATABASE_API_BASE_URL, `/db/admin/merchant-reviews${query}`, { token });
}

export async function deleteMerchantReview(token: string, reviewId: string) {
  return request<{ success: boolean; id: string }>(
    DATABASE_API_BASE_URL,
    `/db/admin/merchant-reviews/${encodeURIComponent(reviewId)}`,
    { method: 'DELETE', token },
  );
}

/** مراقبة الكباتن المتصلين وحالة توكن الإشعارات */
export async function loadTaxiDriversPushHealth(token: string) {
  return request<{
    onlineCount: number;
    missingPushCount: number;
    missing: Array<{
      phone: string;
      name: string;
      taxiType: string;
      updatedAt: string | null;
      hasPushToken: boolean;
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
  }>(DATABASE_API_BASE_URL, '/db/taxi/admin/drivers-push-health', { token });
}

export async function loadAdminKashierOverview(token: string, merchantPhone: string) {
  return request<{
    merchantPhone?: string;
    storeName?: string;
    posEnabled?: boolean;
    adminPinHints?: { grocery?: string; household?: string };
    products?: { grocery?: number; household?: number; total?: number };
    orders?: Record<string, number>;
    posSalesTotal?: number;
    recentSales?: Array<{
      id?: string;
      total?: number;
      department?: string;
      created_at?: string;
      cashier_name?: string;
    }>;
    staff?: Array<{ username: string; role: string; department: string; display_name: string }>;
    shiftsToday?: number;
  }>(
    DATABASE_API_BASE_URL,
    `/db/admin/kashier/overview?merchantPhone=${encodeURIComponent(merchantPhone)}`,
    { token },
  );
}

export async function loadAdminKashierStores(token: string) {
  return request<{
    items: Array<{
      phone: string;
      storeName: string;
      adminPinHints?: { grocery?: string; household?: string };
      productsTotal?: number;
      posSalesTotal?: number;
    }>;
  }>(DATABASE_API_BASE_URL, '/db/admin/kashier/stores', { token });
}

export async function enableAdminKashierStore(
  token: string,
  body: {
    merchantPhone: string;
    groceryPin?: string;
    householdPin?: string;
    catalogPin?: string;
    posConfig?: Record<string, unknown>;
  },
) {
  return request<Record<string, unknown>>(DATABASE_API_BASE_URL, '/db/admin/kashier/enable', {
    method: 'POST',
    token,
    body: JSON.stringify(body),
  });
}

export async function loadAdminLiveOverview(
  token: string,
  opts: { skipPush?: boolean } = {},
) {
  const qs = opts.skipPush === false ? '' : '?skipPush=1';
  return request<AdminLiveOverview>(
    DATABASE_API_BASE_URL,
    `/db/admin/live/overview${qs}`,
    { token, timeoutMs: 25000 },
  );
}

export async function adminUnifiedSearch(token: string, q: string) {
  return request<AdminSearchResult>(
    DATABASE_API_BASE_URL,
    `/db/admin/search?q=${encodeURIComponent(q)}`,
    { token },
  );
}

export async function loadSupportTickets(
  token: string,
  status?: string,
  opts: { limit?: number } = {},
) {
  const qs = new URLSearchParams();
  if (status) qs.set('status', status);
  if (opts.limit) qs.set('limit', String(opts.limit));
  const query = qs.toString() ? `?${qs}` : '';
  return request<SupportTicket[]>(DATABASE_API_BASE_URL, `/db/admin/support-tickets${query}`, {
    token,
  });
}

export async function createSupportTicket(
  token: string,
  body: {
    userPhone: string;
    subject?: string;
    notes?: string;
    relatedOrderId?: string;
    relatedTaxiRequestId?: string;
    priority?: string;
    category?: string;
  },
) {
  return request<SupportTicket>(DATABASE_API_BASE_URL, '/db/admin/support-tickets', {
    method: 'POST',
    token,
    body: JSON.stringify(body),
  });
}

export async function updateSupportTicket(
  token: string,
  ticketId: string,
  body: Partial<{
    status: string;
    notes: string;
    assigneePhone: string;
    relatedOrderId: string;
    relatedTaxiRequestId: string;
    priority: string;
    subject: string;
  }>,
) {
  return request<SupportTicket>(
    DATABASE_API_BASE_URL,
    `/db/admin/support-tickets/${encodeURIComponent(ticketId)}`,
    { method: 'PUT', token, body: JSON.stringify(body) },
  );
}
