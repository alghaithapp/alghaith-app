import React, { lazy } from 'react';
import { Navigate, Route, Routes } from 'react-router-dom';
import './styles/theme.css';
import { AuthProvider, useAuth } from './context/AuthContext';
import { AdminShell } from './layouts/AdminShell';
import { LoginPage } from './features/auth/LoginPage';

/** تحميل الصفحة عند فتح مسارها فقط — لا يُحمَّل كل JS اللوحة دفعة واحدة. */
function lazyNamed<T extends Record<string, unknown>, K extends keyof T>(
  loader: () => Promise<T>,
  exportName: K,
) {
  return lazy(async () => {
    const mod = await loader();
    return { default: mod[exportName] as React.ComponentType };
  });
}

const DashboardPage = lazyNamed(
  () => import('./features/dashboard/DashboardPage'),
  'DashboardPage',
);
const AccountsPage = lazyNamed(
  () => import('./features/accounts/AccountsPage'),
  'AccountsPage',
);
const RegisterCustomerPage = lazyNamed(
  () => import('./features/customers/RegisterCustomerPage'),
  'RegisterCustomerPage',
);
const MerchantsPage = lazyNamed(
  () => import('./features/merchants/MerchantsPage'),
  'MerchantsPage',
);
const MerchantDetailPage = lazyNamed(
  () => import('./features/merchants/MerchantDetailPage'),
  'MerchantDetailPage',
);
const RegisterMerchantPage = lazyNamed(
  () => import('./features/merchants/RegisterMerchantPage'),
  'RegisterMerchantPage',
);
const RegisterRestaurantPage = lazyNamed(
  () => import('./features/merchants/RegisterRestaurantPage'),
  'RegisterRestaurantPage',
);
const RegisterDoctorPage = lazyNamed(
  () => import('./features/doctors/RegisterDoctorPage'),
  'RegisterDoctorPage',
);
const RegisterPharmacyPage = lazyNamed(
  () => import('./features/pharmacies/RegisterPharmacyPage'),
  'RegisterPharmacyPage',
);
const RegisterLabPage = lazyNamed(
  () => import('./features/labs/RegisterLabPage'),
  'RegisterLabPage',
);
const RegisterProfessionalPage = lazyNamed(
  () => import('./features/professionals/RegisterProfessionalPage'),
  'RegisterProfessionalPage',
);
const ProfessionalCategoriesPage = lazyNamed(
  () => import('./features/professionals/ProfessionalCategoriesPage'),
  'ProfessionalCategoriesPage',
);
const ProfessionalsLayout = lazyNamed(
  () => import('./features/professionals/ProfessionalsLayout'),
  'ProfessionalsLayout',
);
const ProfessionalsOverviewPage = lazyNamed(
  () => import('./features/professionals/ProfessionalsOverviewPage'),
  'ProfessionalsOverviewPage',
);
const AllProfessionalsPage = lazyNamed(
  () => import('./features/professionals/pages'),
  'AllProfessionalsPage',
);
const ProfessionalDetailPage = lazyNamed(
  () => import('./features/professionals/ProfessionalDetailPage'),
  'ProfessionalDetailPage',
);
const PushNotificationsPage = lazyNamed(
  () => import('./features/notifications/PushNotificationsPage'),
  'PushNotificationsPage',
);
const MaintenancePage = lazyNamed(
  () => import('./features/settings/MaintenancePage'),
  'MaintenancePage',
);
const FeatureFlagsPage = lazyNamed(
  () => import('./features/settings/FeatureFlagsPage'),
  'FeatureFlagsPage',
);
const HomeCategoriesPage = lazyNamed(
  () => import('./features/settings/HomeCategoriesPage'),
  'HomeCategoriesPage',
);
const AppUpdatePage = lazyNamed(
  () => import('./features/settings/AppUpdatePage'),
  'AppUpdatePage',
);
const OpsSettingsPage = lazyNamed(
  () => import('./features/settings/OpsSettingsPage'),
  'OpsSettingsPage',
);
const AuditLogsPage = lazyNamed(
  () => import('./features/audit/AuditLogsPage'),
  'AuditLogsPage',
);
const TaxiPlacesPage = lazyNamed(
  () => import('./features/taxi/TaxiPlacesPage'),
  'TaxiPlacesPage',
);
const TaxiOpsPage = lazyNamed(
  () => import('./features/taxi/TaxiOpsPage'),
  'TaxiOpsPage',
);
const TaxiDeliveryPage = lazyNamed(
  () => import('./features/taxi/TaxiDeliveryPage'),
  'TaxiDeliveryPage',
);
const PhoneTaxiPage = lazyNamed(
  () => import('./features/taxi/PhoneTaxiPage'),
  'PhoneTaxiPage',
);
const TaxiRatingsPage = lazyNamed(
  () => import('./features/taxi/TaxiRatingsPage'),
  'TaxiRatingsPage',
);
const TaxiDriverCancellationsPage = lazyNamed(
  () => import('./features/taxi/TaxiDriverCancellationsPage'),
  'TaxiDriverCancellationsPage',
);
const SupportChatPage = lazyNamed(
  () => import('./features/support-chat/SupportChatPage'),
  'SupportChatPage',
);
// صفحة إلغاءات التوصيل حُذفت — مجمع المناديب معطّل والطلبات يديرها الأدمن
const OrdersOpsPage = lazyNamed(
  () => import('./features/orders/OrdersOpsPage'),
  'OrdersOpsPage',
);
const KashierOpsPage = lazyNamed(
  () => import('./features/kashier/KashierOpsPage'),
  'KashierOpsPage',
);
const LiveOpsPage = lazyNamed(
  () => import('./features/live/LiveOpsPage'),
  'LiveOpsPage',
);
const UnifiedSearchPage = lazyNamed(
  () => import('./features/search/UnifiedSearchPage'),
  'UnifiedSearchPage',
);
const SupportTicketsPage = lazyNamed(
  () => import('./features/tickets/SupportTicketsPage'),
  'SupportTicketsPage',
);
const OperatorsListPage = lazyNamed(
  () => import('./features/operators/pages'),
  'OperatorsListPage',
);
const OperatorDetailPage = lazyNamed(
  () => import('./features/operators/pages'),
  'OperatorDetailPage',
);
const RegisterDriverPage = lazyNamed(
  () => import('./features/operators/pages'),
  'RegisterDriverPage',
);
const RegisterCourierPage = lazyNamed(
  () => import('./features/operators/pages'),
  'RegisterCourierPage',
);
const RegisterCarServicePage = lazyNamed(
  () => import('./features/operators/pages'),
  'RegisterCarServicePage',
);
const AdminsPage = lazyNamed(
  () => import('./features/admins/AdminsPage'),
  'AdminsPage',
);
const HealthBeautyLayout = lazyNamed(
  () => import('./features/health-beauty/HealthBeautyLayout'),
  'HealthBeautyLayout',
);
const HealthBeautyOverviewPage = lazyNamed(
  () => import('./features/health-beauty/HealthBeautyOverviewPage'),
  'HealthBeautyOverviewPage',
);
const DoctorsListPage = lazyNamed(
  () => import('./features/health-beauty/pages'),
  'DoctorsListPage',
);
const LabsListPage = lazyNamed(
  () => import('./features/health-beauty/pages'),
  'LabsListPage',
);
const PharmaciesListPage = lazyNamed(
  () => import('./features/health-beauty/pages'),
  'PharmaciesListPage',
);
const ModerationLayout = lazyNamed(
  () => import('./features/moderation/ModerationLayout'),
  'ModerationLayout',
);
const ModerationOverviewPage = lazyNamed(
  () => import('./features/moderation/ModerationOverviewPage'),
  'ModerationOverviewPage',
);
const PendingAccountsPage = lazyNamed(
  () => import('./features/moderation/PendingAccountsPage'),
  'PendingAccountsPage',
);
const PendingCatalogProductsPage = lazyNamed(
  () => import('./features/moderation/pages'),
  'PendingCatalogProductsPage',
);
const PendingCarsPage = lazyNamed(
  () => import('./features/moderation/pages'),
  'PendingCarsPage',
);
const PendingCouriersPage = lazyNamed(
  () => import('./features/moderation/pages'),
  'PendingCouriersPage',
);
const PendingDriversPage = lazyNamed(
  () => import('./features/moderation/pages'),
  'PendingDriversPage',
);
const PendingHealthBeautyAccountsPage = lazyNamed(
  () => import('./features/moderation/pages'),
  'PendingHealthBeautyAccountsPage',
);
const PendingOffersPage = lazyNamed(
  () => import('./features/moderation/pages'),
  'PendingOffersPage',
);
const PendingRealEstatePage = lazyNamed(
  () => import('./features/moderation/pages'),
  'PendingRealEstatePage',
);
const PendingTourismAccountsPage = lazyNamed(
  () => import('./features/moderation/pages'),
  'PendingTourismAccountsPage',
);
const PendingUsedPage = lazyNamed(
  () => import('./features/moderation/pages'),
  'PendingUsedPage',
);
const PendingGlobalShoppingPage = lazyNamed(
  () => import('./features/moderation/pages'),
  'PendingGlobalShoppingPage',
);
const GlobalStorePhoneVerificationsPage = lazyNamed(
  () => import('./features/moderation/GlobalStorePhoneVerificationsPage'),
  'GlobalStorePhoneVerificationsPage',
);
const ModerationProfessionalsPage = lazyNamed(
  () => import('./features/moderation/pages'),
  'ModerationProfessionalsPage',
);

function ProtectedRoutes() {
  const { token, role, isLoading, authError, refreshRole } = useAuth();

  if (isLoading) {
    return (
      <div className="admin-v2 adm-auth">
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      </div>
    );
  }

  if (!token) {
    return <Navigate to="/admin/login" replace />;
  }

  if (authError && !role) {
    return (
      <div className="admin-v2 adm-auth">
        <div className="adm-auth-card">
          <p className="adm-error" style={{ marginBottom: 16 }}>
            {authError}
          </p>
          <button
            type="button"
            className="adm-btn adm-btn-primary"
            style={{ width: '100%' }}
            onClick={() => {
              void refreshRole();
            }}
          >
            إعادة المحاولة
          </button>
        </div>
      </div>
    );
  }

  return (
    <Routes>
      <Route element={<AdminShell />}>
        <Route index element={<DashboardPage />} />
        <Route path="accounts" element={<AccountsPage />} />
        <Route path="customers/new" element={<RegisterCustomerPage />} />
        <Route path="merchants" element={<MerchantsPage />} />
        <Route path="merchants/new" element={<RegisterMerchantPage />} />
        <Route path="restaurants/new" element={<RegisterRestaurantPage />} />
        <Route path="merchants/:phone" element={<MerchantDetailPage />} />
        <Route path="admins" element={<AdminsPage />} />
        <Route path="notifications" element={<PushNotificationsPage />} />
        <Route path="maintenance" element={<MaintenancePage />} />
        <Route path="feature-flags" element={<FeatureFlagsPage />} />
        <Route path="home-categories" element={<HomeCategoriesPage />} />
        <Route path="app-update" element={<AppUpdatePage />} />
        <Route path="audit" element={<AuditLogsPage />} />
        <Route path="support-chat" element={<SupportChatPage />} />
        <Route path="tickets" element={<SupportTicketsPage />} />
        <Route path="orders" element={<OrdersOpsPage />} />
        <Route path="ops-settings" element={<OpsSettingsPage />} />
        <Route path="kashier" element={<KashierOpsPage />} />
        <Route path="taxi" element={<TaxiOpsPage />} />
        <Route path="taxi-ratings" element={<TaxiRatingsPage />} />
        <Route path="taxi-cancellations" element={<TaxiDriverCancellationsPage />} />
        <Route path="live" element={<LiveOpsPage />} />
        <Route path="search" element={<UnifiedSearchPage />} />
        <Route path="drivers" element={<OperatorsListPage kind="driver" />} />
        <Route path="drivers/new" element={<RegisterDriverPage />} />
        <Route path="drivers/:phone" element={<OperatorDetailPage kind="driver" />} />
        <Route path="car-services/new" element={<RegisterCarServicePage />} />
        <Route path="taxi-places" element={<TaxiPlacesPage />} />
        <Route path="taxi-delivery" element={<TaxiDeliveryPage />} />
        <Route path="phone-taxi" element={<PhoneTaxiPage />} />
        <Route path="couriers" element={<OperatorsListPage kind="courier" />} />
        <Route path="couriers/new" element={<RegisterCourierPage />} />
        <Route path="couriers/:phone" element={<OperatorDetailPage kind="courier" />} />

        <Route path="professionals" element={<ProfessionalsLayout />}>
          <Route index element={<ProfessionalsOverviewPage />} />
          <Route path="list" element={<AllProfessionalsPage />} />
          <Route path="pending" element={<Navigate to="/admin/moderation/professionals" replace />} />
          <Route path="categories" element={<ProfessionalCategoriesPage />} />
          <Route path="new" element={<RegisterProfessionalPage />} />
          <Route path=":phone" element={<ProfessionalDetailPage />} />
        </Route>

        <Route path="health-beauty" element={<HealthBeautyLayout />}>
          <Route index element={<HealthBeautyOverviewPage />} />
          <Route path="pharmacies" element={<PharmaciesListPage />} />
          <Route path="pharmacies/new" element={<RegisterPharmacyPage />} />
          <Route path="labs" element={<LabsListPage />} />
          <Route path="labs/new" element={<RegisterLabPage />} />
          <Route path="doctors" element={<DoctorsListPage />} />
          <Route path="doctors/new" element={<RegisterDoctorPage />} />
        </Route>

        <Route path="moderation" element={<ModerationLayout />}>
          <Route index element={<ModerationOverviewPage />} />
          <Route path="accounts" element={<PendingAccountsPage />} />
          <Route path="products" element={<PendingCatalogProductsPage />} />
          <Route path="real-estate" element={<PendingRealEstatePage />} />
          <Route path="cars" element={<PendingCarsPage />} />
          <Route path="used" element={<PendingUsedPage />} />
          <Route path="global-shopping" element={<PendingGlobalShoppingPage />} />
           <Route path="global-store-verifications" element={<GlobalStorePhoneVerificationsPage />} />
          <Route path="offers" element={<PendingOffersPage />} />
          <Route path="tourism" element={<PendingTourismAccountsPage />} />
          <Route path="health-beauty" element={<PendingHealthBeautyAccountsPage />} />
          <Route path="professionals" element={<ModerationProfessionalsPage />} />
          <Route path="drivers" element={<PendingDriversPage />} />
          <Route path="couriers" element={<PendingCouriersPage />} />
        </Route>

        <Route path="doctors/new" element={<Navigate to="/admin/health-beauty/doctors/new" replace />} />
        <Route path="pharmacies/new" element={<Navigate to="/admin/health-beauty/pharmacies/new" replace />} />

        <Route path="*" element={<Navigate to="/admin" replace />} />
      </Route>
    </Routes>
  );
}

export default function AdminApp() {
  return (
    <AuthProvider>
      <Routes>
        <Route path="/admin/login" element={<LoginGate />} />
        <Route path="/admin/*" element={<ProtectedRoutes />} />
        <Route path="/" element={<Navigate to="/admin" replace />} />
        <Route path="*" element={<Navigate to="/admin" replace />} />
      </Routes>
    </AuthProvider>
  );
}

function LoginGate() {
  const { token, role, setToken } = useAuth();

  // لا نحبس صفحة الدخول على «جاري التحميل» بسبب جلسة قديمة/طلب معلّق.
  // إن كانت الصلاحية مؤكدة ندخل اللوحة؛ وإلا نعرض نموذج الدخول فوراً.
  React.useEffect(() => {
    if (token && !role) {
      const t = window.setTimeout(() => {
        setToken(null);
      }, 8000);
      return () => window.clearTimeout(t);
    }
    return undefined;
  }, [role, setToken, token]);

  if (token && role) return <Navigate to="/admin" replace />;
  return <LoginPage />;
}
