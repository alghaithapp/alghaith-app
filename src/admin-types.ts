export interface AdminSession {
  token: string;
  phoneNumber: string;
}

export interface AppUpdatePolicy {
  minBuildNumber: number;
  minVersionName: string;
  forceUpdateEnabled?: boolean;
  latestBuildNumber: number;
  latestVersionName: string;
  publishedLatestBuildNumber?: number;
  publishedLatestVersionName?: string;
  messageAr: string;
  optionalUpdateMessageAr?: string;
  androidStoreUrl: string;
  iosStoreUrl: string;
  updatedAt: string | null;
}

export interface LiveStoreVersionInfo {
  platform: string;
  version: string;
  buildNumber?: number | null;
  source: string;
}

export type MaintenanceTargetPlatform = 'all' | 'android' | 'ios';

export interface MaintenancePolicy {
  enabled: boolean;
  targetPlatform: MaintenanceTargetPlatform;
  messageAr: string;
  messageEn: string;
  allowAdminBypass: boolean;
  updatedAt: string | null;
}

export interface HomeCategoryPlatformOverride {
  default?: boolean;
  android?: boolean;
  ios?: boolean;
  web?: boolean;
}

export interface HomeCategoriesConfig {
  overrides: Record<string, HomeCategoryPlatformOverride>;
  updatedAt: string | null;
}

export const DEFAULT_HOME_CATEGORY_IDS = new Set(['restaurant', 'cars', 'product', 'professionals', 'beauty', 'tourism', 'real_estate', 'offers', 'used', 'eden_printing', 'global_shopping']);

export const TOGGLEABLE_HOME_CATEGORIES = [
  { id: 'product', titleAr: 'التسوق' },
  { id: 'cars', titleAr: 'السيارات' },
  { id: 'restaurant', titleAr: 'مطاعم · كافيهات · مخابز' },
  { id: 'real_estate', titleAr: 'العقارات' },
  { id: 'eden_printing', titleAr: 'مطابع وإعلانات' },
  { id: 'used', titleAr: 'المنتجات المستعملة' },
  { id: 'beauty', titleAr: 'الصحة والجمال' },
  { id: 'professionals', titleAr: 'المهنيين والعمال' },
  { id: 'tourism', titleAr: 'السياحة والسفر' },
  { id: 'salary_cashout', titleAr: 'صرف مستحقات الرواتب وشحن بطاقة' },
  { id: 'global_shopping', titleAr: 'التسوق من الخارج' },
  { id: 'offers', titleAr: 'العروض والخصومات' },
] as const;

/** أقسام يمكن اختيارها عند تسجيل التاجر (باستثناء الأقسام المُدارة من المنصة). */
export const MERCHANT_SIGNUP_CATEGORIES = TOGGLEABLE_HOME_CATEGORIES.filter(
  (category) =>
    category.id !== 'eden_printing' &&
    category.id !== 'salary_cashout' &&
    category.id !== 'real_estate' &&
    category.id !== 'used' &&
    category.id !== 'offers' &&
    category.id !== 'restaurant' &&
    category.id !== 'beauty' &&
    category.id !== 'cars' &&
    category.id !== 'professionals' &&
    category.id !== 'product' &&
    category.id !== 'tourism' &&
    category.id !== 'global_shopping',
);

/** أقسام منتجات تُدار من حساب الزبون — لا تُختار في منتجات التاجر. */
export const CUSTOMER_ONLY_PRODUCT_CATEGORIES = new Set([
  'real_estate',
  'used',
  'offers',
]);

/** نوع منشأة الطعام — مطابق RESTAURANT_VENUE_TYPES في الخادم. */
export const RESTAURANT_VENUE_TYPES = ['مطاعم', 'كوفيات', 'مرطبات', 'مخابز ومعجنات'] as const;

/** أنواع الطعام — مطابق RESTAURANT_CUISINE_TYPES في الخادم. */
export const RESTAURANT_CUISINE_TYPES = ['مشويات', 'وجبات سريعة'] as const;

export interface RestaurantMenuItemInput {
  name: string;
  price: number;
  description?: string;
  imageUrl?: string;
}

export interface RestaurantMenuSectionInput {
  name: string;
  items: RestaurantMenuItemInput[];
}

export interface RestaurantOwnerRegisterPayload {
  merchantPhone: string;
  storeName?: string;
  fullName?: string;
  address: string;
  cuisine: string;
  venue?: string;
  note?: string;
  latitude?: number;
  longitude?: number;
  logoImageUrl?: string;
  coverImageUrl?: string;
  sections?: RestaurantMenuSectionInput[];
}

export interface RestaurantOwnerRegisterResponse {
  success: boolean;
  phone: string;
  storeName: string;
  primaryServiceId: string;
  venue: string;
  cuisine: string;
  address: string;
  sectionsCount: number;
  productsCount: number;
  merchantProfileComplete: boolean;
}

export interface MerchantPreRegisterPayload {
  merchantPhone: string;
  fullName?: string;
  primaryServiceId: string;
  serviceIds: string[];
  note?: string;
  isBazaarMember?: boolean;
  serviceSubCategory?: string;
  /** public = منصة | private = أسطول المتجر */
  courierMode?: 'public' | 'private';
}

export interface MerchantCategoryUpdatePayload {
  merchantPhone: string;
  primaryServiceId: string;
  serviceIds?: string[];
  serviceSubCategory?: string;
  isBazaarMember?: boolean;
}

export interface MerchantCategoryUpdateResponse {
  success: boolean;
  phone: string;
  primaryServiceId: string;
  serviceIds: string[];
  serviceSubCategory: string | null;
  isBazaarMember: boolean;
  storeName: string;
}

export interface ProfessionalCategoryUpdatePayload {
  professionalPhone: string;
  professionId: string;
}

export interface ProfessionalCategoryUpdateResponse {
  success: boolean;
  phone: string;
  professionId: string;
  professionNameAr: string;
  professionNameEn: string;
  categoryLabel: string;
  previousProfessionId?: string | null;
  unchanged?: boolean;
}

/** فئات فرعية لقسم التسوق (product) */
export const SHOPPING_PRODUCT_SUBCATEGORIES = [
  { id: 'food_items', labelAr: 'مواد غذائية' },
  { id: 'home_goods', labelAr: 'مواد منزلية' },
  { id: 'grocery', labelAr: 'بقالة' },
  { id: 'meat', labelAr: 'لحوم' },
  { id: 'electrical_appliances', labelAr: 'أجهزة كهربائية' },
  { id: 'clothing', labelAr: 'الملابس' },
  { id: 'shoes_bags', labelAr: 'أحذية وحقائب' },
  { id: 'cosmetics', labelAr: 'كوزمتك' },
  { id: 'gifts', labelAr: 'زهور وهدايا' },
  { id: 'construction', labelAr: 'مواد إنشائية' },
  { id: 'hookah_cigarettes', labelAr: 'الأراكيل والسجائر' },
] as const;

/** فئات فرعية لقسم الصحة والجمال */
export const BEAUTY_SUBCATEGORIES = [
  { id: 'صالون رجالي', labelAr: 'صالون رجالي' },
  { id: 'صالون نسائي', labelAr: 'صالون نسائي' },
  { id: 'أطباء وعيادات', labelAr: 'أطباء وعيادات' },
  { id: 'صيدلية', labelAr: 'صيدلية' },
] as const;

/** فئات فرعية لقسم العروض */
export const OFFERS_SUBCATEGORIES = [
  { id: 'discount', labelAr: 'خصم' },
  { id: 'daily_deal', labelAr: 'عرض يومي' },
] as const;

/** تخصصات الأطباء الثابتة — للتسجيل والفلترة */
export const DOCTOR_SPECIALTIES = [
  { id: 'طب القلب', labelAr: 'طب القلب' },
  { id: 'طب الأطفال', labelAr: 'طب الأطفال' },
  { id: 'طب حديثي الولادة', labelAr: 'طب حديثي الولادة' },
  { id: 'الطب الباطني', labelAr: 'الطب الباطني' },
  { id: 'طب عام', labelAr: 'طبيب عام / طب الأسرة' },
  { id: 'الجراحة العامة', labelAr: 'الجراحة العامة' },
  { id: 'طب النساء والتوليد', labelAr: 'طب النساء والتوليد' },
  { id: 'طب العيون', labelAr: 'طب العيون' },
  { id: 'طب الأنف والأذن والحنجرة', labelAr: 'طب الأنف والأذن والحنجرة' },
  { id: 'طب الأسنان', labelAr: 'طب الأسنان' },
  { id: 'تقويم وتجميل الأسنان', labelAr: 'تقويم وتجميل الأسنان' },
  { id: 'الأمراض الجلدية', labelAr: 'الأمراض الجلدية' },
  { id: 'جراحة العظام', labelAr: 'جراحة العظام' },
  { id: 'جراحة الدماغ', labelAr: 'جراحة الدماغ' },
  { id: 'العمود الفقري', labelAr: 'العمود الفقري' },
  { id: 'رعاية حوامل', labelAr: 'رعاية حوامل' },
  { id: 'الأمراض الصدرية والتنفسية', labelAr: 'الأمراض الصدرية والتنفسية' },
  { id: 'الأمراض العصبية', labelAr: 'الأمراض العصبية' },
  { id: 'الجهاز الهضمي والمناظير', labelAr: 'الجهاز الهضمي والمناظير' },
  { id: 'أمراض المسالك البولية', labelAr: 'أمراض المسالك البولية' },
  { id: 'أمراض الكلى', labelAr: 'أمراض الكلى' },
  { id: 'أمراض الدم', labelAr: 'أمراض الدم' },
  { id: 'الأمراض الروماتيزمية', labelAr: 'الأمراض الروماتيزمية' },
  { id: 'الغدد الصماء والسكري', labelAr: 'الغدد الصماء والسكري' },
  { id: 'الأمراض المعدية', labelAr: 'الأمراض المعدية' },
  { id: 'علاج الأورام', labelAr: 'علاج الأورام' },
  { id: 'الطب النفسي', labelAr: 'الطب النفسي' },
  { id: 'العلاج الطبيعي والتأهيل', labelAr: 'العلاج الطبيعي والتأهيل' },
  { id: 'الطب الرياضي', labelAr: 'الطب الرياضي' },
  { id: 'الطب التجميلي والليزر', labelAr: 'الطب التجميلي والليزر' },
  { id: 'التغذية العلاجية', labelAr: 'التغذية العلاجية' },
  { id: 'طب العقم والإنجاب', labelAr: 'طب العقم والإنجاب' },
  { id: 'الأشعة والتصوير', labelAr: 'الأشعة والتصوير' },
  { id: 'الطب المخبري', labelAr: 'الطب المخبري' },
  { id: 'جراحة الأوعية الدموية', labelAr: 'جراحة الأوعية الدموية' },
  { id: 'طب الطوارئ', labelAr: 'طب الطوارئ' },
] as const;

export type DoctorSpecialtyId = (typeof DOCTOR_SPECIALTIES)[number]['id'];

export function isDoctorSpecialtyId(value: string): value is DoctorSpecialtyId {
  return DOCTOR_SPECIALTIES.some((item) => item.id === value);
}

export const DOCTOR_WORKING_DAYS = [
  { id: 'saturday', labelAr: 'السبت' },
  { id: 'sunday', labelAr: 'الأحد' },
  { id: 'monday', labelAr: 'الاثنين' },
  { id: 'tuesday', labelAr: 'الثلاثاء' },
  { id: 'wednesday', labelAr: 'الأربعاء' },
  { id: 'thursday', labelAr: 'الخميس' },
  { id: 'friday', labelAr: 'الجمعة' },
] as const;

export interface MerchantPreRegisterResponse {
  success: boolean;
  phone: string;
  fullName: string;
  primaryServiceId: string;
  serviceIds: string[];
  isApproved: boolean;
  approvalStatus: string;
  merchantProfileComplete: boolean;
  storeName: string;
}

export type OperatorDocumentKey =
  | 'profileImage'
  | 'vehicleImage'
  | 'carImage'
  | 'idFrontImage'
  | 'idBackImage'
  | 'residenceCardImage'
  | 'vehicleRegFrontImage'
  | 'vehicleRegBackImage';

export interface DriverPreRegisterPayload {
  driverPhone: string;
  fullName: string;
  note?: string;
  /** economic | starx11 — نوع مركبة الكابتن للمطابقة مع طلبات الزبون */
  taxiType?: string;
  /** روابط مستندات الكابتن المرفوعة مسبقاً عبر /db/media/upload */
  documents?: Partial<Record<OperatorDocumentKey, string>>;
}

export interface DriverPreRegisterResponse {
  success: boolean;
  phone: string;
  fullName: string;
  isApproved: boolean;
  approvalStatus: string;
  driverProfileComplete: boolean;
}

export interface CourierPreRegisterPayload {
  courierPhone: string;
  fullName: string;
  note?: string;
  /** ربط اختياري بأسطول متجر خاص */
  merchantPhone?: string;
}

export interface CourierPreRegisterResponse {
  success: boolean;
  phone: string;
  fullName: string;
  isApproved: boolean;
  approvalStatus: string;
  courierProfileComplete: boolean;
  merchantPhone?: string | null;
}

export interface DoctorPharmacyPreRegisterPayload {
  subscriberPhone: string;
  fullName: string;
  subCategoryId?: 'أطباء وعيادات' | 'صيدلية' | 'مختبرات طبية';
  description?: string;
  address?: string;
  latitude?: number;
  longitude?: number;
  contactPhone?: string;
  whatsapp?: string;
  specialty?: DoctorSpecialtyId;
  specialties?: DoctorSpecialtyId[];
  workingDays?: string[];
  doctorPhone?: string;
  clinicPhone?: string;
  openTime?: string;
  closeTime?: string;
  morningOpenTime?: string;
  morningCloseTime?: string;
  eveningOpenTime?: string;
  eveningCloseTime?: string;
  profileImageUrl?: string;
  clinicImageUrl?: string;
}

export interface CustomerPreRegisterPayload {
  phone: string;
  fullName?: string;
  address?: string;
}

export interface CustomerPreRegisterResponse {
  success: boolean;
  phone: string;
  fullName: string | null;
  role: string;
}

export interface DoctorPharmacyPreRegisterResponse {
  success: boolean;
  phone: string;
  fullName: string;
  subCategoryId: string;
  storeName: string;
  isApproved: boolean;
  approvalStatus: string;
  merchantProfileComplete: boolean;
}

export interface ProfessionalPreRegisterPayload {
  professionalPhone: string;
  fullName: string;
  professionId: string;
  description?: string;
  address?: string;
  contactPhone?: string;
  whatsapp?: string;
  openTime?: string;
  closeTime?: string;
  profileImageUrl?: string;
  workSampleUrls?: string[];
  showPhoneToCustomers?: boolean;
  showWhatsAppToCustomers?: boolean;
}

export interface ProfessionalPreRegisterResponse {
  success: boolean;
  phone: string;
  fullName: string;
  professionId: string;
  storeName: string;
  isApproved: boolean;
  approvalStatus: string;
  merchantProfileComplete: boolean;
}

export interface AdminPermissions {
  canRegister: boolean;
  canApprove: boolean;
  canDelete: boolean;
  canSuspend: boolean;
  canManageAdmins: boolean;
}

export const DEFAULT_ADMIN_PERMISSIONS: AdminPermissions = {
  canRegister: true,
  canApprove: true,
  canDelete: true,
  canSuspend: true,
  canManageAdmins: false,
};

export interface AdminSummary {
  phone: string;
  fullName: string;
  role: string;
  permissions: AdminPermissions;
  isProtected: boolean;
  updatedAt: string | null;
}

export type AdminView =
  | 'dashboard'
  | 'accounts'
  | 'merchants'
  | 'couriers'
  | 'drivers'
  | 'homeCategories'
  | 'appUpdate'
  | 'notifications'
  | 'maintenance'
  | 'admins'
  | 'appConfig';

export type TaxiPushTrigger = 'create' | 'transfer' | 'reject_rematch';
export type TaxiPushTier = 'nearby' | 'active_online' | 'fallback_type';
export type TaxiPushDeliveryStatus = 'no_token' | 'attempted';

export interface TaxiPushAuditTarget {
  phone: string;
  tier: TaxiPushTier;
  deliveryStatus: TaxiPushDeliveryStatus;
}

export interface TaxiPushAuditWave {
  id: string;
  trigger: TaxiPushTrigger;
  at: string;
  targetCount: number;
  targets: TaxiPushAuditTarget[];
  fcmSent: number;
  fcmFailed: number;
}

export interface TaxiTypePricing {
  base: number;
  extraKm: number;
  min: number;
  includedKm?: number;
}

export interface TaxiPricingConfig {
  tuktuk: TaxiTypePricing;
  wazz: TaxiTypePricing;
  economic: TaxiTypePricing;
  /** نسبة الزيادة على أجرة الاقتصادي لستاركس 11 — قابلة للتعديل بدون تحديث المتجر */
  starx11MarkupPercent?: number;
  includedKm: number;
  longDistanceThresholdKm: number;
  longDistanceExtraKm: number;
  roundingStep: number;
  interGovernorateKmRate: number;
  flatKmRateMinKm: number;
  interGovernorateMinKm: number;
  interGovernorateReturnRate: number;
  localRoundTripReturnRate?: number;
  interGovernorateMinOneWayFare: number;
  interGovernorateMinRoundTripFare: number;
}

export interface AdminTaxiTrip {
  id: string;
  requestNumber: string;
  statusKey: string;
  statusAr?: string;
  customerPhone?: string;
  customerName?: string;
  driverPhone?: string;
  driverName?: string;
  pickupAddress: string;
  dropoffAddress: string;
  pickupLat?: number;
  pickupLng?: number;
  dropoffLat?: number;
  dropoffLng?: number;
    fare: number;
    taxiType: string;
    isRoundTrip?: boolean;
    tripType?: string;
    serviceKind?: string;
    driverRating?: number;
  adminReviewRequired?: boolean;
  completedAt?: string | null;
  acceptedAt?: string | null;
  createdAt?: string | null;
  /** آخر تحديث للرحلة — تعرضه اللوحة لتمييز الرحلات التي نشاطها ضمن الفترة. */
  updatedAt?: string | null;
  /**
   * رحلة جارية أقدم من نافذة الفترة الحالية (تُضاف لأول صفحة «اليوم» حتى لا
   * تختفي الرحلات الحيّة). الواجهة تسمها «نشطة — خارج الفترة».
   */
  periodOutside?: boolean;
  ratedAt?: string | null;
  cancellationReason?: string | null;
  cancelledBy?: string | null;
  ratingComment?: string | null;
  complaintNote?: string | null;
  adminComplaintNote?: string | null;
  driverPushAudit?: TaxiPushAuditWave[];
}

/** إحصاءات أداء كابتن تكسي لترتيب الأدمن. */
export interface AdminTaxiCaptainStats {
  rank: number;
  driverPhone: string;
  driverName: string;
  completedCount: number;
  cancelledCount: number;
  totalTrips: number;
  totalFares: number;
}

export interface AdminMerchantReview {
  id: string;
  merchantPhone: string;
  merchantStoreName?: string;
  customerPhone: string;
  customerName?: string;
  orderId: string;
  stars: number;
  comment: string;
  reply?: string;
  createdAt?: string | null;
  updatedAt?: string | null;
}

export interface AdminTaxiComplaint {
  id: string;
  requestId: string;
  customerPhone?: string;
  driverPhone?: string;
  note: string;
  rating: number;
  status: string;
  refNo?: string;
  createdAt?: string | null;
  resolvedAt?: string | null;
  resolutionNote?: string;
  resolvedBy?: string;
}

export interface AdminDeliveryAssigneeCancellation {
  id: string;
  orderId: string;
  orderNumber?: string;
  assigneePhone?: string;
  assigneeName?: string;
  assigneeRole?: string;
  customerPhone?: string;
  merchantPhone?: string;
  merchantStoreName?: string;
  reason: string;
  statusAtCancel?: string;
  reviewStatus: 'pending' | 'approved' | 'rejected' | string;
  reviewedAt?: string | null;
  reviewedBy?: string | null;
  reviewNote?: string | null;
  penaltyApplied?: boolean;
  createdAt?: string | null;
  updatedAt?: string | null;
}

export interface AdminTaxiDriverCancellation {
  id: string;
  requestId: string;
  requestNumber?: string;
  driverPhone?: string;
  driverName?: string;
  customerPhone?: string;
  reason: string;
  taxiType?: string;
  statusAtCancel?: string;
  reviewStatus: 'pending' | 'approved' | 'rejected' | string;
  reviewedAt?: string | null;
  reviewedBy?: string | null;
  reviewNote?: string | null;
  penaltyApplied?: boolean;
  createdAt?: string | null;
  updatedAt?: string | null;
}

export interface DeliveryAssignmentHistoryEntry {
  phone: string;
  name?: string;
  role?: string;
  acceptedAt?: string | null;
  acceptedBy?: string;
  endedAt?: string | null;
  endReason?: string | null;
}

export interface AdminOpsOrder {
  id: string;
  orderNumber: string;
  customerPhone?: string;
  customerNameAr?: string;
  merchantPhone?: string;
  merchantStoreName?: string;
  addressAr?: string;
  merchantLatitude?: number | null;
  merchantLongitude?: number | null;
  customerLatitude?: number | null;
  customerLongitude?: number | null;
  statusKey: string;
  statusAr?: string;
  cancelledBy?: string | null;
  cancelledByAr?: string | null;
  noteAr?: string;
  deliveryStatusKey?: string;
  deliveryStatusAr?: string;
  courierPhone?: string;
  assignedCourierName?: string;
  deliveryAssigneeRole?: string;
  courierAcceptedAt?: string | null;
  /** public | private — لقطة من وضع توصيل التاجر */
  courierMode?: string;
  courierModeEffective?: string;
  deliveryAssignmentHistory?: DeliveryAssignmentHistoryEntry[];
  price: number;
  deliveryFeeIqd?: number;
  itemsSubtotalIqd?: number;
  itemsCount?: number;
  itemsNameAr?: string;
  itemsNameEn?: string;
  lineItems?: Array<{
    productId?: string;
    nameAr?: string;
    nameEn?: string;
    quantity?: number;
    price?: number;
    image?: string | null;
  }>;
  createdAt?: string | null;
  adminNote?: string;
  isRestaurantOrder?: boolean;
}

export interface AdminLiveOverview {
  driversOnline: number;
  /** كباتن متصلون ومتاحون ومعتمدون (يمكن استهدافهم لطلبات التكسي) */
  taxiCaptainsReady?: number;
  /** منهم لديهم توكن إشعارات فعّال */
  taxiCaptainsReadyWithPush?: number;
  taxiCaptainsByType?: Record<string, number>;
  /** مندوبون معتمدون ومتاحون ودورهم delivery */
  couriersAvailable?: number;
  /** مندوبون لديهم موقع حي حديث */
  couriersLiveNow?: number;
  /** مندوبون لديهم توكن إشعارات */
  couriersReadyWithPush?: number;
  activeTaxiTrips: number;
  activeOrders: number;
  openComplaints: number;
  openTickets: number;
  latestComplaintAt?: string | null;
  latestTicketAt?: string | null;
  drivers: Array<{
    phone: string;
    name: string;
    lat: number;
    lng: number;
    taxiType: string;
    plateNumber: string;
    updatedAt?: string | null;
    mapsUrl?: string | null;
    hasPushToken?: boolean;
    tokenCount?: number;
    canReceiveRequests?: boolean;
  }>;
  couriers?: Array<{
    phone: string;
    name: string;
    updatedAt?: string | null;
    liveNow?: boolean;
    liveUpdatedAt?: string | null;
    lat?: number | null;
    lng?: number | null;
    mapsUrl?: string | null;
    hasPushToken?: boolean;
    tokenCount?: number;
    canReceiveOrders?: boolean;
  }>;
  taxiTrips: AdminTaxiTrip[];
  orders: AdminOpsOrder[];
  refreshedAt: string;
}

export interface AdminSearchResult {
  query: string;
  accounts: Array<{ phone: string; name: string; role: string; href: string }>;
  orders: Array<AdminOpsOrder & { href: string }>;
  trips: Array<AdminTaxiTrip & { href: string }>;
}

export interface SupportTicket {
  id: string;
  userPhone: string;
  subject: string;
  status: string;
  priority: string;
  category: string;
  relatedOrderId?: string | null;
  relatedTaxiRequestId?: string | null;
  assigneePhone?: string | null;
  notes: string;
  createdAt?: string | null;
  updatedAt?: string | null;
}

export interface AdminReports {
  reportMode?: 'full' | 'lite';
  asOf?: string;
  stale?: boolean;
  degraded?: boolean;
  reason?: string;
  totalOrders: number;
  completedOrders: number;
  pendingOrders: number;
  deliveringOrders: number;
  cancelledOrders?: number;
  returningOrders?: number;
  ordersByStatus?: Record<string, number>;
  totalSales: number;
  salesWindowDays?: number;
  codCollected: number;
  avgOrderValue?: number;
  /** تجار المتاجر (بدون المهنيين) */
  totalMerchants: number;
  totalStoreMerchants?: number;
  /** مهنيون */
  totalProfessionals?: number;
  /** زبائن فقط */
  totalCustomers?: number;
  openMerchants: number;
  totalProducts: number;
  /** كل حسابات app_users (لا يعني زبائن فقط) */
  totalUsers: number;
  totalDrivers?: number;
  totalCouriers?: number;
  merchantOrdersToday?: number;
  merchantOrdersLast7Days?: number;
  merchantOrdersLast30Days?: number;
  taxiTripsToday?: number;
  taxiTripsLast7Days?: number;
  taxiTripsLast30Days?: number;
  taxiTripsTotal?: number;
  dailyOrders?: AdminDailyPoint[];
  dailyTaxi?: AdminDailyPoint[];
  topMerchants?: Array<{ phone: string; storeName: string; revenue: number; orderCount: number }>;
  recentOrders: AdminRecentOrder[];
}

export interface AdminDailyPoint {
  day: string;
  count: number;
  completed: number;
  cancelled: number;
}

export interface AdminAuditLog {
  id: string;
  actorPhone: string;
  action: string;
  entityType: string;
  entityId: string;
  summaryAr: string;
  details?: Record<string, unknown>;
  createdAt?: string | null;
}

export interface AdminRecentOrder {
  id: string;
  orderNumber: string;
  statusKey: string;
  statusAr: string;
  cancelledBy?: string | null;
  cancelledByAr?: string | null;
  cancelReasonKey?: string | null;
  noteAr?: string;
  price: number;
  merchantStoreName: string;
  customerNameAr: string;
  customerPhone?: string;
  deliveryStatusKey: string;
  createdAt?: string | null;
  updatedAt: string | null;
}

export interface BazaarProductSyncResult {
  synced: number;
  totalEligible: number;
}

export interface ToggleBazaarResponse {
  success: boolean;
  bazaarProductSync?: BazaarProductSyncResult;
}

export type MerchantRejectionReasonKey =
  | 'storeName'
  | 'phone'
  | 'address'
  | 'images'
  | 'description';

export interface MerchantSummary {
  phone: string;
  storeName: string;
  description: string;
  primaryServiceId: string;
  isProfessional?: boolean;
  isOpen: boolean;
  isFrozen: boolean;
  isApproved: boolean;
  approvalStatus: 'pending' | 'approved' | 'rejected';
  rejectionReasonKey: MerchantRejectionReasonKey | null;
  rejectionMessageAr: string | null;
  rating: number;
  isBazaarMember: boolean;
  createdAt: string | null;
  fullName: string;
  role: string;
  totalOrders: number;
  completedOrders: number;
  pendingOrders: number;
  deliveringOrders: number;
  totalRevenue: number;
  lastOrderAt: string | null;
  totalProducts: number;
  availableProducts: number;
  pendingProducts?: number;
  accountApprovalRequired?: boolean;
  visibleToCustomers: boolean;
  visibleProductCount: number;
  visibilityNotes: string[];
  serviceSubCategory?: string;
  specialty?: string;
  serviceIds?: string[];
  profileImageUrl?: string;
  logoImageUrl?: string;
  coverImageUrl?: string;
  clinicImageUrl?: string;
  avatarImageUrl?: string;
}

export interface ProfessionalSummary extends MerchantSummary {
  professionalCategoryId: string;
  professionalCategoryLabel: string;
  profileImageUrl: string;
  workSampleCount: number;
}

export interface ProfessionalDetails extends MerchantDetails {
  professional: {
    categoryId: string;
    categoryLabel: string;
    profileImageUrl: string;
    workSampleUrls: string[];
    description: string;
    contactPhone: string;
    whatsapp: string;
    openTime: string;
    closeTime: string;
    showPhoneToCustomers: boolean;
    showWhatsAppToCustomers: boolean;
    rejectionMessageAr: string;
    professionalInfo: Record<string, unknown>;
  };
}

export interface MerchantDetails {
  merchant: {
    phone: string;
    storeName: string;
    description: string;
    primaryServiceId: string;
    serviceIds: string[];
    serviceSubCategory?: string;
    productSections?: Array<{ id: string; nameAr: string; sortOrder: number }>;
    isOpen: boolean;
    isFrozen: boolean;
    isApproved?: boolean;
    approvalStatus?: string;
    isBazaarMember: boolean;
    rating: number;
    address: string;
    deliveryFee: number;
    createdAt: string | null;
    updatedAt: string | null;
    fullName: string;
    role: string;
    profileImageUrl?: string;
    logoImageUrl?: string;
    coverImageUrl?: string;
    clinicImageUrl?: string;
    avatarImageUrl?: string;
    workSampleUrls?: string[];
    specialty?: string | null;
    specialties?: string[] | null;
    workingDays?: string[] | null;
    doctorPhone?: string | null;
    clinicPhone?: string | null;
    openTime?: string | null;
    closeTime?: string | null;
    morningOpenTime?: string | null;
    morningCloseTime?: string | null;
    eveningOpenTime?: string | null;
    eveningCloseTime?: string | null;
  };
  stats: {
    totalOrders: number;
    completedOrders: number;
    pendingOrders: number;
    deliveringOrders: number;
    cancelledOrders: number;
    totalRevenue: number;
    codCollected: number;
    averageOrderValue: number;
    totalProducts: number;
  };
  recentOrders: MerchantOrder[];
  products: MerchantProduct[];
}

export interface MerchantOrder {
  id: string;
  orderNumber: string;
  statusKey: string;
  statusAr: string;
  statusEn: string;
  cancelledBy?: string | null;
  cancelledByAr?: string | null;
  cancelReasonKey?: string | null;
  noteAr?: string;
  deliveryStatusKey: string;
  deliveryStatusAr: string;
  deliveryStatusEn: string;
  price: number;
  customerName: string;
  customerPhone: string;
  itemCount: number;
  updatedAt: string | null;
  createdAt: string | null;
}

export interface MerchantProduct {
  id: string;
  name: string;
  category: string;
  subCategory: string;
  price: number;
  isAvailable: boolean;
  createdAt: string | null;
}

export type CourierRejectionReasonKey = 'name' | 'phone' | 'address' | 'vehicleImage';

export type AdminAccountKind =
  | 'customer'
  | 'merchant'
  | 'courier'
  | 'driver'
  | 'admin';

export interface AdminAccountSummary {
  phone: string;
  displayName: string;
  fullName: string;
  role: string;
  accountType: string;
  kind: AdminAccountKind;
  isSuspended: boolean;
  needsApproval: boolean;
  approvalStatus: 'pending' | 'approved' | 'rejected' | null;
  isApproved: boolean;
  rejectionMessageAr: string | null;
  merchantStoreName: string;
  primaryServiceId: string;
  courierApproved: boolean;
  updatedAt: string | null;
  createdAt: string | null;
  hasMerchantProfile: boolean;
  hasCourierProfile: boolean;
  hasDriverProfile: boolean;
  hasDriverCredential?: boolean;
  driverProfileComplete?: boolean;
  driverIsApproved?: boolean;
  driverApprovalStatus?: string | null;
  documents?: {
    profileImage?: string;
    vehicleImage?: string;
    idFrontImage?: string;
    idBackImage?: string;
    residenceCardImage?: string;
    vehicleRegFrontImage?: string;
    vehicleRegBackImage?: string;
  };
}

export interface AdminAccountsPage {
  items: AdminAccountSummary[];
  total: number;
  page: number;
  limit: number;
  pageCount: number;
}

export interface CourierSummary {
  phone: string;
  name: string;
  contactPhone: string;
  homeAddress: string;
  vehicleImage: string;
  available: boolean;
  isSuspended: boolean;
  isApproved: boolean;
  approvalStatus: 'pending' | 'approved' | 'rejected';
  rejectionReasonKey: CourierRejectionReasonKey | null;
  rejectionMessageAr: string | null;
  role: string;
  accountType: string;
  updatedAt: string | null;
  mukhtarName?: string;
  rating?: number;
  ratingCount?: number;
  documents?: OperatorDocuments;
  lastLat?: number | null;
  lastLng?: number | null;
  locationUpdatedAt?: string | null;
  mapsUrl?: string | null;
}

export interface DriverSummary {
  phone: string;
  name: string;
  contactPhone: string;
  vehicle: string;
  plate: string;
  area: string;
  available: boolean;
  isSuspended: boolean;
  isApproved: boolean;
  approvalStatus: 'pending' | 'approved' | 'rejected';
  rejectionReasonKey: string | null;
  rejectionMessageAr: string | null;
  role: string;
  accountType: string;
  updatedAt: string | null;
  mukhtarName?: string;
  taxiType?: string;
  carImage?: string;
  documents?: OperatorDocuments;
  lastLat?: number | null;
  lastLng?: number | null;
  locationUpdatedAt?: string | null;
  mapsUrl?: string | null;
}

export interface OperatorDocuments {
  profileImage?: string;
  vehicleImage?: string;
  carImage?: string;
  idFrontImage?: string;
  idBackImage?: string;
  residenceCardImage?: string;
  vehicleRegFrontImage?: string;
  vehicleRegBackImage?: string;
}

export interface PendingProductSummary {
  id: string;
  phone?: string;
  merchantPhone: string;
  merchantStoreName: string;
  merchantCategory: string;
  name_ar?: string;
  nameAr?: string;
  description_ar?: string;
  descriptionAr?: string;
  price: number;
  category: string;
  sub_category?: string;
  subCategory?: string;
  sectionId?: string;
  section_id?: string;
  productSections?: Array<{ id: string; nameAr: string; sortOrder?: number }>;
  image?: string;
  image_url?: string;
  isApproved: boolean;
  approvalStatus: 'pending' | 'approved' | 'rejected';
  rejectionMessageAr?: string;
  listing_mode?: string;
  listingMode?: string;
  neighborhood?: string;
  created_at?: string;
  updated_at?: string;
}

export interface UnverifiedGlobalStore {
  id: string;
  storeName: string;
  ownerPhone: string;
  whatsapp: string;
  phone: string;
  verificationStatus: string;
  createdAt: string;
}

export interface GlobalStorePhoneVerificationRequest {
  id: string;
  storeId: string;
  storeName: string;
  ownerPhone: string;
  phone: string;
  code: string;
  codeLast4?: string | null;
  status: 'pending' | 'verified' | 'expired';
  attempts: number;
  maxAttempts: number;
  expiresAt: string;
  sentAt?: string | null;
  createdAt: string;
}

export interface AuthPhoneVerificationRequest {
  id: string;
  phone: string;
  phoneDisplay: string;
  channel: string;
  code: string;
  codeLast4?: string | null;
  status: 'pending' | 'verified' | 'expired';
  attempts: number;
  maxAttempts: number;
  expiresAt: string;
  sentAt?: string | null;
  createdAt: string;
}

export type ProductPlacementPayload = {
  category?: string;
  subCategory?: string;
  sectionId?: string;
  listingMode?: string;
};

export interface ModerationPendingItem {
  key: string;
  type: string;
  label: string;
  reviewPath: string;
}

export interface ModerationPendingSummary {
  total: number;
  counts: {
    products: number;
    realEstate: number;
    cars: number;
    used: number;
    offers?: number;
    globalShopping?: number;
    globalStoreVerifications?: number;
    accounts: number;
    tourism: number;
    healthBeauty: number;
    professionals: number;
    drivers: number;
    couriers: number;
    orders?: number;
  };
  signature: string;
  items: ModerationPendingItem[];
  checkedAt: string;
}

export const MERCHANT_REJECTION_REASONS: Array<{
  key: MerchantRejectionReasonKey;
  label: string;
}> = [
  { key: 'storeName', label: 'اسم المتجر غير واضح أو غير مطابق' },
  { key: 'phone', label: 'رقم الهاتف أو واتساب غير صحيح' },
  { key: 'address', label: 'العنوان أو الموقع على الخريطة غير واضح' },
  { key: 'images', label: 'صور المتجر (الشعار/الغلاف) غير مناسبة' },
  { key: 'description', label: 'وصف المتجر ناقص أو غير مناسب' },
];

export const COURIER_REJECTION_REASONS: Array<{
  key: CourierRejectionReasonKey;
  label: string;
}> = [
  { key: 'name', label: 'الاسم غير صحيح — يرجى كتابة الاسم الثلاثي بشكل صحيح' },
  { key: 'phone', label: 'رقم الهاتف غير صحيح — يرجى إدخال رقم مفعّل على واتساب' },
  { key: 'address', label: 'عنوان السكن غير صحيح أو غير واضح' },
  { key: 'vehicleImage', label: 'صورة الدراجة غير واضحة أو غير مقبولة' },
];

export const PROFESSIONAL_CATEGORIES: Array<{ id: string; label: string }> = [
  { id: 'plumber', label: 'سباك' },
  { id: 'electrician', label: 'كهربائي' },
  { id: 'ac_tech', label: 'فني تكييف' },
  { id: 'carpenter_aluminum_pvc', label: 'نجار والمنيوم و PVC' },
  { id: 'jobs_workers', label: 'الوظائف والعمال' },
  { id: 'blacksmith', label: 'حداد' },
  { id: 'painter', label: 'صباغ' },
  { id: 'builder', label: 'بناء' },
  { id: 'cctv_tech', label: 'فني كاميرات مراقبة' },
  { id: 'network_tech', label: 'فني إنترنت وشبكات' },
  { id: 'gardener', label: 'عامل حدائق' },
  { id: 'scaffolding', label: 'سكلات - عدد - أليات' },
  { id: 'car_services', label: 'خدمات سيارات' },
  { id: 'home_appliance_repair', label: 'صيانة أجهزة المنزل والعدد اليدوي' },
  { id: 'photography', label: 'استوديوهات تصوير' },
  { id: 'wedding', label: 'تجهيز الأعراس والمناسبات' },
];

export interface ProfessionalCategoryItem {
  id: string;
  labelAr: string;
  labelEn?: string;
  enabled: boolean;
  builtin?: boolean;
  sortOrder?: number;
}

export interface ProfessionalCategoriesConfig {
  items: ProfessionalCategoryItem[];
  updatedAt?: string | null;
}

export interface TaxiSavedPlace {
  id: string;
  name: string;
  latitude: number;
  longitude: number;
  mapsUrl?: string;
  resolvedUrl?: string;
  /** منطقة الخدمة — حالياً suwayra (الصويرة) */
  serviceAreaId?: string;
  serviceAreaNameAr?: string;
  kind?: 'neighborhood' | 'landmark' | 'poi';
  quickPick?: boolean;
  enabled?: boolean;
  subtitle?: string | null;
  origin?: string;
  addedAt?: string;
  updatedAt?: string;
}

export interface TaxiServiceAreaConfig {
  id: string;
  nameAr: string;
  governorateNameAr: string;
  centerLat: number;
  centerLng: number;
  enabled?: boolean;
  isDefault?: boolean;
}

export interface TaxiPlacesListResponse {
  places: TaxiSavedPlace[];
  serviceAreas?: TaxiServiceAreaConfig[];
  schemaVersion?: number;
  updatedAt?: string;
  count: number;
}

export interface FeatureFlagDefinition {
  key: string;
  group: string;
  labelAr: string;
  descriptionAr: string;
  defaultValue: boolean;
  value: boolean;
}

export interface FeatureFlagsConfig {
  schemaVersion: number;
  updatedAt: string | null;
  flags: Record<string, boolean>;
  definitions: FeatureFlagDefinition[];
  groups: Record<string, string>;
}

export interface TaxiDeliveryConfig {
  enabled: boolean;
  destinationNameAr: string;
  destinationLat: number;
  destinationLng: number;
  mapsUrl: string;
  designatedDriverPhones: string[];
}

export interface PhoneTaxiNumber {
  id: string;
  nameAr: string;
  phone: string;
  noteAr: string;
  sortOrder: number;
  enabled: boolean;
}

export interface PhoneTaxiConfig {
  enabled: boolean;
  titleAr: string;
  subtitleAr: string;
  numbers: PhoneTaxiNumber[];
}
