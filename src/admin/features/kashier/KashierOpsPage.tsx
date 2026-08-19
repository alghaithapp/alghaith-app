import React, { useState } from 'react';
import { useMutation, useQuery } from '@tanstack/react-query';
import { enableAdminKashierStore, loadAdminKashierOverview } from '../../../admin-api';
import { useAuth } from '../../context/AuthContext';

function useAdminToken() {
  return useAuth().token || '';
}

export function KashierOpsPage() {
  const token = useAdminToken();
  const [phone, setPhone] = useState('');
  const [groceryPin, setGroceryPin] = useState('1234');
  const [householdPin, setHouseholdPin] = useState('1234');
  const [pinsResult, setPinsResult] = useState<Record<string, string> | null>(null);

  const overviewQuery = useQuery({
    queryKey: ['admin-kashier', phone],
    queryFn: () => loadAdminKashierOverview(token, phone),
    enabled: Boolean(token && phone.trim()),
  });

  const enableMut = useMutation({
    mutationFn: () =>
      enableAdminKashierStore(token, {
        merchantPhone: phone.trim(),
        groceryPin,
        householdPin,
        posConfig: {
          grocery: { nameAr: 'الغيث غذائية' },
          household: { nameAr: 'الغيث منزلية' },
        },
      }),
    onSuccess: (data) => {
      setPinsResult((data.pins as Record<string, string>) || null);
      void overviewQuery.refetch();
    },
  });

  const data = overviewQuery.data as
    | {
        storeName?: string;
        posEnabled?: boolean;
        products?: { grocery?: number; household?: number; total?: number };
        orders?: Record<string, number>;
        posSalesTotal?: number;
        staff?: Array<{ username: string; role: string; department: string; display_name: string }>;
        shiftsToday?: number;
      }
    | undefined;

  return (
    <div>
      <h1 style={{ marginTop: 0 }}>كاشير الغيث</h1>
      <p style={{ color: 'var(--adm-muted)' }}>
        حساب تاجر واحد يظهر كمتجرين (غذائية / منزلية). المنتجات تُضاف من تطبيق التاجر مع صورة.
        الكاشير للبيع المباشر وطلبات التطبيق فقط.
      </p>

      <div className="adm-card" style={{ padding: 16, marginBottom: 16 }}>
        <label>
          رقم هاتف التاجر
          <input
            className="adm-input"
            value={phone}
            onChange={(e) => setPhone(e.target.value)}
            placeholder="9647XXXXXXXX"
            style={{ display: 'block', marginTop: 8, width: '100%', maxWidth: 360 }}
          />
        </label>
        <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', marginTop: 12 }}>
          <label>
            PIN غذائية
            <input className="adm-input" value={groceryPin} onChange={(e) => setGroceryPin(e.target.value)} />
          </label>
          <label>
            PIN منزلية
            <input className="adm-input" value={householdPin} onChange={(e) => setHouseholdPin(e.target.value)} />
          </label>
        </div>
        <button
          className="adm-btn adm-btn-primary"
          style={{ marginTop: 16 }}
          type="button"
          disabled={!phone.trim() || enableMut.isPending}
          onClick={() => enableMut.mutate()}
        >
          تفعيل الكاشير وإنشاء الموظفين
        </button>
        {enableMut.isError ? (
          <p className="adm-error">{(enableMut.error as Error).message}</p>
        ) : null}
        {pinsResult ? (
          <p>
            تم التفعيل. المستخدمون: grocery / household — الرموز:{' '}
            {JSON.stringify(pinsResult)}
          </p>
        ) : null}
      </div>

      {overviewQuery.isFetching ? <p>جاري التحميل...</p> : null}
      {overviewQuery.error ? (
        <p className="adm-error">{(overviewQuery.error as Error).message}</p>
      ) : null}

      {data ? (
        <>
          <h2>{data.storeName || phone}</h2>
          <p>الكاشير: {data.posEnabled ? 'مفعّل' : 'غير مفعّل'}</p>
          <div className="adm-stat-grid">
            <div className="adm-card">
              منتجات غذائية
              <strong>{data.products?.grocery ?? 0}</strong>
            </div>
            <div className="adm-card">
              منتجات منزلية
              <strong>{data.products?.household ?? 0}</strong>
            </div>
            <div className="adm-card">
              كل المنتجات
              <strong>{data.products?.total ?? 0}</strong>
            </div>
            <div className="adm-card">
              مرات الفتح اليوم
              <strong>{data.shiftsToday ?? 0}</strong>
            </div>
            <div className="adm-card">
              وارد
              <strong>{data.orders?.pending ?? 0}</strong>
            </div>
            <div className="adm-card">
              تجهيز
              <strong>{data.orders?.preparing ?? 0}</strong>
            </div>
            <div className="adm-card">
              توصيل
              <strong>{data.orders?.delivering ?? 0}</strong>
            </div>
            <div className="adm-card">
              بانتظار النقد
              <strong>{data.orders?.awaitingSettlement ?? 0}</strong>
            </div>
            <div className="adm-card">
              مكتمل
              <strong>{data.orders?.completed ?? 0}</strong>
            </div>
            <div className="adm-card">
              ملغى
              <strong>{data.orders?.cancelled ?? 0}</strong>
            </div>
          </div>
          <h3>الموظفون</h3>
          <ul>
            {(data.staff || []).map((s) => (
              <li key={s.username}>
                {s.display_name || s.username} — {s.role} / {s.department}
              </li>
            ))}
          </ul>
        </>
      ) : null}
    </div>
  );
}
