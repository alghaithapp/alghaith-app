import React, { useState } from 'react';
import { Link } from 'react-router-dom';
import { Banknote, Car, MapPin, Phone, ShoppingBag } from 'lucide-react';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import { canAccessAdminPage } from '../../access';
import { DeliveryPricingForm } from '../orders/DeliveryPricingForm';
import { TaxiPricingForm } from '../taxi/TaxiPricingForm';

type SettingsTab = 'taxi' | 'delivery';

export function OpsSettingsPage() {
  const token = useAdminToken();
  const { role } = useAuth();
  const canTaxi = canAccessAdminPage(role, 'taxi');
  const canOrders = canAccessAdminPage(role, 'orders');
  const canPlaces = canAccessAdminPage(role, 'taxiPlaces');
  const canTaxiDelivery = canAccessAdminPage(role, 'taxiDelivery');
  const canPhoneTaxi = canAccessAdminPage(role, 'phoneTaxi');
  const canOperate =
    role === 'super_admin' || role === 'admin' || role === 'moderator' || role === 'support';

  const defaultTab: SettingsTab = canTaxi ? 'taxi' : 'delivery';
  const [tab, setTab] = useState<SettingsTab>(defaultTab);

  if (!token) return null;

  return (
    <div>
      <div className="adm-page-header">
        <div>
          <h1 style={{ margin: 0 }}>إعدادات التشغيل</h1>
          <p style={{ margin: '6px 0 0', color: 'var(--adm-muted)', fontSize: 13 }}>
            تسعير التكسي وتوصيل المندوب — تُحفظ على السيرفر بدون تحديث التطبيق
          </p>
        </div>
      </div>

      <div className="adm-grid adm-grid-3" style={{ marginBottom: 16 }}>
        {canTaxi ? (
          <Link to="/admin/taxi" className="adm-card" style={{ display: 'block' }}>
            <Car size={18} style={{ marginBottom: 8, color: 'var(--adm-brand)' }} />
            <div style={{ fontWeight: 700 }}>تشغيل التكسي</div>
            <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>الرحلات والشكاوى</div>
          </Link>
        ) : null}
        {canOrders ? (
          <Link to="/admin/orders" className="adm-card" style={{ display: 'block' }}>
            <ShoppingBag size={18} style={{ marginBottom: 8, color: 'var(--adm-brand)' }} />
            <div style={{ fontWeight: 700 }}>الطلبات</div>
            <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>توصيل المتاجر</div>
          </Link>
        ) : null}
        {canPlaces ? (
          <Link to="/admin/taxi-places" className="adm-card" style={{ display: 'block' }}>
            <MapPin size={18} style={{ marginBottom: 8, color: 'var(--adm-brand)' }} />
            <div style={{ fontWeight: 700 }}>أماكن التكسي</div>
            <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>أحياء ومعالم محفوظة</div>
          </Link>
        ) : null}
        {canTaxiDelivery ? (
          <Link to="/admin/taxi-delivery" className="adm-card" style={{ display: 'block' }}>
            <Banknote size={18} style={{ marginBottom: 8, color: 'var(--adm-brand)' }} />
            <div style={{ fontWeight: 700 }}>تكسي البازار</div>
            <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>وجهة البازار</div>
          </Link>
        ) : null}
        {canPhoneTaxi ? (
          <Link to="/admin/phone-taxi" className="adm-card" style={{ display: 'block' }}>
            <Phone size={18} style={{ marginBottom: 8, color: 'var(--adm-brand)' }} />
            <div style={{ fontWeight: 700 }}>طلب سيارة هاتفياً</div>
            <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>دليل أرقام الاتصال</div>
          </Link>
        ) : null}
      </div>

      <div
        style={{
          display: 'flex',
          gap: 6,
          marginBottom: 16,
          flexWrap: 'wrap',
          borderBottom: '1px solid var(--adm-border)',
          paddingBottom: 10,
        }}
      >
        {canTaxi ? (
          <button
            type="button"
            className={`adm-btn${tab === 'taxi' ? ' adm-btn-primary' : ''}`}
            onClick={() => setTab('taxi')}
          >
            تسعير التكسي
          </button>
        ) : null}
        {canOrders ? (
          <button
            type="button"
            className={`adm-btn${tab === 'delivery' ? ' adm-btn-primary' : ''}`}
            onClick={() => setTab('delivery')}
          >
            تسعير توصيل المندوب
          </button>
        ) : null}
      </div>

      {tab === 'taxi' && canTaxi ? (
        <TaxiPricingForm token={token} canOperate={canOperate} />
      ) : null}
      {tab === 'delivery' && canOrders ? (
        <DeliveryPricingForm token={token} canOperate={canOperate} />
      ) : null}

      {!canTaxi && !canOrders ? (
        <p className="adm-error">لا صلاحية لعرض إعدادات التشغيل.</p>
      ) : null}
    </div>
  );
}
