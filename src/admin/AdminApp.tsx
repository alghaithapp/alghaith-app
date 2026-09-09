import React from 'react';
import { Navigate, Route, Routes } from 'react-router-dom';
import './styles/theme.css';
import { AuthProvider, useAuth } from './context/AuthContext';
import { AdminShell } from './layouts/AdminShell';
import { LoginPage } from './features/auth/LoginPage';
import { DashboardPage } from './features/dashboard/DashboardPage';
import { AccountsPage } from './features/accounts/AccountsPage';
import { RegisterCustomerPage } from './features/customers/RegisterCustomerPage';
import { MerchantsPage } from './features/merchants/MerchantsPage';
import { MerchantDetailPage } from './features/merchants/MerchantDetailPage';
import { RegisterMerchantPage } from './features/merchants/RegisterMerchantPage';
import { RegisterDoctorPage } from './features/doctors/RegisterDoctorPage';
import { RegisterPharmacyPage } from './features/pharmacies/RegisterPharmacyPage';
import { RegisterLabPage } from './features/labs/RegisterLabPage';
import { RegisterProfessionalPage } from './features/professionals/RegisterProfessionalPage';
import { ProfessionalCategoriesPage } from './features/professionals/ProfessionalCategoriesPage';
import { ProfessionalsLayout } from './features/professionals/ProfessionalsLayout';
import { ProfessionalsOverviewPage } from './features/professionals/ProfessionalsOverviewPage';
import { AllProfessionalsPage, PendingProfessionalsPage } from './features/professionals/pages';
import { ProfessionalDetailPage } from './features/professionals/ProfessionalDetailPage';
import { PushNotificationsPage } from './features/notifications/PushNotificationsPage';
import { MaintenancePage } from './features/settings/MaintenancePage';
import { FeatureFlagsPage } from './features/settings/FeatureFlagsPage';
import { HomeCategoriesPage } from './features/settings/HomeCategoriesPage';
import { AppUpdatePage } from './features/settings/AppUpdatePage';
import { OpsSettingsPage } from './features/settings/OpsSettingsPage';
import { AuditLogsPage } from './features/audit/AuditLogsPage';
import { TaxiPlacesPage } from './features/taxi/TaxiPlacesPage';
import { TaxiOpsPage } from './features/taxi/TaxiOpsPage';
import { TaxiDeliveryPage } from './features/taxi/TaxiDeliveryPage';
import { PhoneTaxiPage } from './features/taxi/PhoneTaxiPage';
import { TaxiRatingsPage } from './features/taxi/TaxiRatingsPage';
import { TaxiDriverCancellationsPage } from './features/taxi/TaxiDriverCancellationsPage';
import { SupportChatPage } from './features/support-chat/SupportChatPage';
import { DeliveryAssigneeCancellationsPage } from './features/orders/DeliveryAssigneeCancellationsPage';
import { OrdersOpsPage } from './features/orders/OrdersOpsPage';
import { KashierOpsPage } from './features/kashier/KashierOpsPage';
import { LiveOpsPage } from './features/live/LiveOpsPage';
import { UnifiedSearchPage } from './features/search/UnifiedSearchPage';
import { SupportTicketsPage } from './features/tickets/SupportTicketsPage';
import {
  OperatorsListPage,
  OperatorDetailPage,
  RegisterDriverPage,
  RegisterCourierPage,
} from './features/operators/pages';
import { AdminsPage } from './features/admins/AdminsPage';
import { HealthBeautyLayout } from './features/health-beauty/HealthBeautyLayout';
import { HealthBeautyOverviewPage } from './features/health-beauty/HealthBeautyOverviewPage';
import { DoctorsListPage, LabsListPage, PharmaciesListPage } from './features/health-beauty/pages';
import { ModerationLayout } from './features/moderation/ModerationLayout';
import { ModerationOverviewPage } from './features/moderation/ModerationOverviewPage';
import { PendingAccountsPage } from './features/moderation/PendingAccountsPage';
import {
  PendingCatalogProductsPage,
  PendingCarsPage,
  PendingCouriersPage,
  PendingDriversPage,
  PendingHealthBeautyAccountsPage,
  PendingOffersPage,
  PendingRealEstatePage,
  PendingTourismAccountsPage,
  PendingUsedPage,
  ModerationProfessionalsPage,
} from './features/moderation/pages';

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
        <Route path="delivery-cancellations" element={<DeliveryAssigneeCancellationsPage />} />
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
