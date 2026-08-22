import React, { useEffect, useMemo, useState } from 'react';
import { useMutation, useQuery } from '@tanstack/react-query';
import { useSearchParams } from 'react-router-dom';
import {
  enableAdminKashierStore,
  loadAdminKashierOverview,
  loadAdminKashierStores,
} from '../../../admin-api';
import { useAuth } from '../../context/AuthContext';

const STORAGE_KEY = 'adm-kashier-draft-v1';

type KashierDraft = {
  phone: string;
  groceryPin: string;
  householdPin: string;
};

function readDraft(): KashierDraft {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return { phone: '', groceryPin: '1234', householdPin: '1234' };
    const parsed = JSON.parse(raw) as Partial<KashierDraft>;
    return {
      phone: String(parsed.phone || '').trim(),
      groceryPin: String(parsed.groceryPin || '1234'),
      householdPin: String(parsed.householdPin || '1234'),
    };
  } catch {
    return { phone: '', groceryPin: '1234', householdPin: '1234' };
  }
}

function writeDraft(draft: KashierDraft) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(draft));
  } catch {
    /* ignore quota */
  }
}

function useAdminToken() {
  return useAuth().token || '';
}

export function KashierOpsPage() {
  const token = useAdminToken();
  const [searchParams, setSearchParams] = useSearchParams();
  const initial = useMemo(() => {
    const fromUrl = String(searchParams.get('phone') || '').trim();
    const draft = readDraft();
    return {
      phone: fromUrl || draft.phone,
      groceryPin: draft.groceryPin || '1234',
      householdPin: draft.householdPin || '1234',
    };
  }, [searchParams]);

  const [phone, setPhone] = useState(initial.phone);
  const [groceryPin, setGroceryPin] = useState(initial.groceryPin);
  const [householdPin, setHouseholdPin] = useState(initial.householdPin);
  const [pinsResult, setPinsResult] = useState<Record<string, string> | null>(null);
  const [loadedHintsFor, setLoadedHintsFor] = useState('');

  const trimmedPhone = phone.trim();

  useEffect(() => {
    writeDraft({ phone: trimmedPhone, groceryPin, householdPin });
  }, [trimmedPhone, groceryPin, householdPin]);

  useEffect(() => {
    const current = String(searchParams.get('phone') || '').trim();
    if (trimmedPhone === current) return;
    const next = new URLSearchParams(searchParams);
    if (trimmedPhone) next.set('phone', trimmedPhone);
    else next.delete('phone');
    setSearchParams(next, { replace: true });
  }, [trimmedPhone, searchParams, setSearchParams]);

  const storesQuery = useQuery({
    queryKey: ['admin-kashier-stores'],
    queryFn: () => loadAdminKashierStores(token),
    enabled: Boolean(token),
  });

  const overviewQuery = useQuery({
    queryKey: ['admin-kashier', trimmedPhone],
    queryFn: () => loadAdminKashierOverview(token, trimmedPhone),
    enabled: Boolean(token && trimmedPhone),
  });

  useEffect(() => {
    const hints = overviewQuery.data?.adminPinHints;
    if (!hints || !trimmedPhone || loadedHintsFor === trimmedPhone) return;
    if (hints.grocery) setGroceryPin(hints.grocery);
    if (hints.household) setHouseholdPin(hints.household);
    setLoadedHintsFor(trimmedPhone);
  }, [overviewQuery.data, trimmedPhone, loadedHintsFor]);

  const enableMut = useMutation({
    mutationFn: () =>
      enableAdminKashierStore(token, {
        merchantPhone: trimmedPhone,
        groceryPin,
        householdPin,
        posConfig: {
          grocery: { nameAr: 'الغيث غذائية' },
          household: { nameAr: 'الغيث منزلية' },
        },
      }),
    onSuccess: (data) => {
      const pins = (data.pins as Record<string, string>) || {
        grocery: groceryPin,
        household: householdPin,
      };
      setPinsResult(pins);
      if (pins.grocery) setGroceryPin(String(pins.grocery));
      if (pins.household) setHouseholdPin(String(pins.household));
      writeDraft({
        phone: trimmedPhone,
        groceryPin: String(pins.grocery || groceryPin),
        householdPin: String(pins.household || householdPin),
      });
      setLoadedHintsFor(trimmedPhone);
      void overviewQuery.refetch();
      void storesQuery.refetch();
    },
  });

  const data = overviewQuery.data;
  const stores = storesQuery.data?.items || [];

  function selectStore(storePhone: string, hints?: { grocery?: string; household?: string }) {
    setPhone(storePhone);
    setLoadedHintsFor('');
    if (hints?.grocery) setGroceryPin(hints.grocery);
    if (hints?.household) setHouseholdPin(hints.household);
    setPinsResult(null);
  }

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
            onChange={(e) => {
              setPhone(e.target.value);
              setLoadedHintsFor('');
              setPinsResult(null);
            }}
            placeholder="9647XXXXXXXX"
            style={{ display: 'block', marginTop: 8, width: '100%', maxWidth: 360 }}
          />
        </label>
        {stores.length > 0 ? (
          <label style={{ display: 'block', marginTop: 12 }}>
            تبديل سريع لمتجر مفعّل
            <select
              className="adm-input"
              style={{ display: 'block', marginTop: 8, maxWidth: 360 }}
              value={stores.some((s) => s.phone === trimmedPhone) ? trimmedPhone : ''}
              onChange={(e) => {
                const selected = stores.find((s) => s.phone === e.target.value);
                if (selected) selectStore(selected.phone, selected.adminPinHints);
              }}
            >
              <option value="">اختر من المتاجر المفعّلة للكاشير…</option>
              {stores.map((store) => (
                <option key={store.phone} value={store.phone}>
                  {(store.storeName || 'بدون اسم') + ' — ' + store.phone}
                </option>
              ))}
            </select>
            <span
              style={{
                display: 'block',
                marginTop: 6,
                fontSize: 12,
                color: 'var(--adm-muted)',
              }}
            >
              لاختيار متجر سبق تفعيله بدون إعادة كتابة الرقم والرموز.
            </span>
          </label>
        ) : null}
        <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', marginTop: 12 }}>
          <label>
            PIN غذائية
            <input
              className="adm-input"
              value={groceryPin}
              onChange={(e) => setGroceryPin(e.target.value)}
            />
          </label>
          <label>
            PIN منزلية
            <input
              className="adm-input"
              value={householdPin}
              onChange={(e) => setHouseholdPin(e.target.value)}
            />
          </label>
        </div>
        <p style={{ marginTop: 10, marginBottom: 0, fontSize: 12, color: 'var(--adm-muted)' }}>
          يُحفظ رقم التاجر والرموز في هذا الجهاز، وبعد التفعيل تُحفظ الرموز مع إعدادات المتجر.
        </p>
        <button
          className="adm-btn adm-btn-primary"
          style={{ marginTop: 16 }}
          type="button"
          disabled={!trimmedPhone || enableMut.isPending}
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
