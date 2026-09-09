import React, { useEffect, useMemo, useState } from 'react';
import { useMutation, useQuery } from '@tanstack/react-query';
import { useSearchParams } from 'react-router-dom';
import {
  enableAdminKashierStore,
  loadAdminKashierOverview,
  loadAdminKashierStores,
} from '../../../admin-api';
import { useAuth } from '../../context/AuthContext';
import { formatAdminMoney, formatAdminNumber } from '../../utils/formatNumbers';

const STORAGE_KEY = 'adm-kashier-draft-v1';

type KashierDraft = {
  phone: string;
  groceryPin: string;
  householdPin: string;
};

type RecentSale = {
  id?: string;
  total?: number;
  department?: string;
  created_at?: string;
  cashier_name?: string;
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

function deptLabel(dept?: string) {
  return String(dept || '').trim() === 'household' ? 'منزلية' : 'غذائية';
}

function roleLabel(role?: string) {
  const key = String(role || '').trim();
  if (key === 'manager') return 'مدير';
  if (key === 'cashier') return 'كاشير';
  return key || 'موظف';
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
  const recentSales = (data?.recentSales || []) as RecentSale[];
  const orders = data?.orders || {};
  const pipeline = [
    { label: 'وارد', value: orders.pending ?? 0 },
    { label: 'تجهيز', value: orders.preparing ?? 0 },
    { label: 'توصيل', value: orders.delivering ?? 0 },
    { label: 'بانتظار النقد', value: orders.awaitingSettlement ?? 0 },
    { label: 'مكتمل', value: orders.completed ?? 0 },
    { label: 'ملغى', value: orders.cancelled ?? 0 },
  ];

  function selectStore(storePhone: string, hints?: { grocery?: string; household?: string }) {
    setPhone(storePhone);
    setLoadedHintsFor('');
    if (hints?.grocery) setGroceryPin(hints.grocery);
    if (hints?.household) setHouseholdPin(hints.household);
    setPinsResult(null);
  }

  return (
    <div>
      <div className="adm-page-header">
        <div>
          <h1>كاشير الغيث</h1>
          <p style={{ margin: '4px 0 0', color: 'var(--adm-muted)', fontSize: 13 }}>
            حساب تاجر واحد يظهر كمتجرين (غذائية / منزلية). المنتجات من تطبيق التاجر — الكاشير للبيع
            المباشر وطلبات التطبيق.
          </p>
        </div>
      </div>

      <div className="adm-grid adm-grid-2" style={{ alignItems: 'start' }}>
        <div className="adm-card" style={{ padding: 16 }}>
          <h3 style={{ marginTop: 0 }}>تفعيل وإعداد</h3>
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
              style={{ display: 'block', marginTop: 8, width: '100%' }}
            />
          </label>
          {stores.length > 0 ? (
            <label style={{ display: 'block', marginTop: 12 }}>
              تبديل سريع لمتجر مفعّل
              <select
                className="adm-input"
                style={{ display: 'block', marginTop: 8, width: '100%' }}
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
            </label>
          ) : null}
          <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', marginTop: 12 }}>
            <label style={{ flex: '1 1 140px' }}>
              PIN غذائية
              <input
                className="adm-input"
                value={groceryPin}
                onChange={(e) => setGroceryPin(e.target.value)}
                style={{ display: 'block', marginTop: 8, width: '100%' }}
              />
            </label>
            <label style={{ flex: '1 1 140px' }}>
              PIN منزلية
              <input
                className="adm-input"
                value={householdPin}
                onChange={(e) => setHouseholdPin(e.target.value)}
                style={{ display: 'block', marginTop: 8, width: '100%' }}
              />
            </label>
          </div>
          <p style={{ marginTop: 10, marginBottom: 0, fontSize: 12, color: 'var(--adm-muted)' }}>
            يُحفظ رقم التاجر والرموز على هذا الجهاز، وبعد التفعيل تُحفظ مع إعدادات المتجر.
          </p>
          <button
            className="adm-btn adm-btn-primary"
            style={{ marginTop: 16 }}
            type="button"
            disabled={!trimmedPhone || enableMut.isPending}
            onClick={() => enableMut.mutate()}
          >
            {enableMut.isPending ? 'جاري التفعيل…' : 'تفعيل الكاشير وإنشاء الموظفين'}
          </button>
          {enableMut.isError ? (
            <p className="adm-error">{(enableMut.error as Error).message}</p>
          ) : null}
          {pinsResult ? (
            <div
              className="adm-card"
              style={{
                marginTop: 12,
                padding: 12,
                background: 'var(--adm-surface-2, rgba(20,91,102,0.06))',
              }}
            >
              <strong>تم التفعيل</strong>
              <div style={{ marginTop: 6, fontSize: 13 }}>
                المستخدمون: <code>grocery</code> / <code>household</code>
              </div>
              <div style={{ marginTop: 4, fontSize: 13 }}>
                الرموز: غذائية {pinsResult.grocery || '—'} · منزلية {pinsResult.household || '—'}
              </div>
            </div>
          ) : null}
        </div>

        <div className="adm-card" style={{ padding: 16 }}>
          <h3 style={{ marginTop: 0 }}>المتاجر المفعّلة</h3>
          {storesQuery.isFetching && !stores.length ? (
            <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل…</p>
          ) : null}
          {storesQuery.error ? (
            <p className="adm-error">{(storesQuery.error as Error).message}</p>
          ) : null}
          {!stores.length && !storesQuery.isFetching ? (
            <p style={{ color: 'var(--adm-muted)', margin: 0 }}>لا متاجر مفعّلة للكاشير بعد.</p>
          ) : (
            <div className="adm-grid adm-grid-2" style={{ gap: 10 }}>
              {stores.map((store) => {
                const active = store.phone === trimmedPhone;
                return (
                  <button
                    key={store.phone}
                    type="button"
                    onClick={() => selectStore(store.phone, store.adminPinHints)}
                    className="adm-card"
                    style={{
                      textAlign: 'right',
                      cursor: 'pointer',
                      padding: 12,
                      border: active
                        ? '1.5px solid var(--adm-primary, #145B66)'
                        : '1px solid var(--adm-border, rgba(0,0,0,0.08))',
                      background: active ? 'rgba(20, 91, 102, 0.06)' : undefined,
                    }}
                  >
                    <div style={{ fontWeight: 800 }}>{store.storeName || 'بدون اسم'}</div>
                    <div style={{ fontSize: 12, color: 'var(--adm-muted)', marginTop: 4 }}>
                      {store.phone}
                    </div>
                    <div
                      style={{
                        display: 'flex',
                        gap: 12,
                        marginTop: 10,
                        fontSize: 12,
                        color: 'var(--adm-muted)',
                      }}
                    >
                      <span>{formatAdminNumber(store.productsTotal ?? 0)} منتج</span>
                      <span>{formatAdminMoney(store.posSalesTotal ?? 0)}</span>
                    </div>
                  </button>
                );
              })}
            </div>
          )}
        </div>
      </div>

      {!trimmedPhone ? (
        <p style={{ marginTop: 20, color: 'var(--adm-muted)' }}>
          أدخل رقم تاجر أو اختر متجراً لعرض الإحصائيات.
        </p>
      ) : null}

      {overviewQuery.isFetching && !data ? (
        <p style={{ marginTop: 20 }}>جاري تحميل إحصائيات المتجر…</p>
      ) : null}
      {overviewQuery.error ? (
        <p className="adm-error">{(overviewQuery.error as Error).message}</p>
      ) : null}

      {data ? (
        <div style={{ marginTop: 24 }}>
          <div
            style={{
              display: 'flex',
              alignItems: 'center',
              justifyContent: 'space-between',
              gap: 12,
              flexWrap: 'wrap',
              marginBottom: 14,
            }}
          >
            <div>
              <h2 style={{ margin: 0 }}>{data.storeName || phone}</h2>
              <div style={{ fontSize: 13, color: 'var(--adm-muted)', marginTop: 4 }}>
                {data.merchantPhone || trimmedPhone}
              </div>
            </div>
            <span
              className="adm-badge"
              style={{
                background: data.posEnabled ? 'rgba(46,138,106,0.15)' : 'rgba(163,58,44,0.12)',
                color: data.posEnabled ? '#1f6b4f' : '#8a2f24',
                padding: '6px 12px',
                fontWeight: 800,
                fontSize: 13,
              }}
            >
              {data.posEnabled ? 'الكاشير مفعّل' : 'الكاشير غير مفعّل'}
            </span>
          </div>

          <h3 style={{ marginBottom: 12 }}>مؤشرات الصندوق والمنتجات</h3>
          <div className="adm-grid adm-grid-3">
            <div className="adm-card">
              <div className="adm-stat-value">{formatAdminMoney(data.posSalesTotal || 0)}</div>
              <div className="adm-stat-label">مبيعات الصندوق (المسجّلة)</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-value">{formatAdminNumber(data.products?.grocery ?? 0)}</div>
              <div className="adm-stat-label">منتجات غذائية</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-value">{formatAdminNumber(data.products?.household ?? 0)}</div>
              <div className="adm-stat-label">منتجات منزلية</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-value">{formatAdminNumber(data.products?.total ?? 0)}</div>
              <div className="adm-stat-label">كل المنتجات</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-value">{formatAdminNumber(data.shiftsToday ?? 0)}</div>
              <div className="adm-stat-label">فتحات النظام اليوم</div>
            </div>
            <div className="adm-card">
              <div className="adm-stat-value">
                {formatAdminNumber(
                  (orders.pending ?? 0) +
                    (orders.preparing ?? 0) +
                    (orders.delivering ?? 0) +
                    (orders.awaitingSettlement ?? 0),
                )}
              </div>
              <div className="adm-stat-label">طلبات نشطة</div>
            </div>
          </div>

          <h3 style={{ marginTop: 28, marginBottom: 12 }}>مسار طلبات التطبيق</h3>
          <div className="adm-grid adm-grid-3">
            {pipeline.map((step) => (
              <div key={step.label} className="adm-card">
                <div className="adm-stat-value">{formatAdminNumber(step.value)}</div>
                <div className="adm-stat-label">{step.label}</div>
              </div>
            ))}
          </div>

          <div className="adm-grid adm-grid-2" style={{ marginTop: 24, alignItems: 'start' }}>
            <div className="adm-card" style={{ padding: 16 }}>
              <h3 style={{ marginTop: 0 }}>آخر مبيعات الصندوق</h3>
              {recentSales.length ? (
                <div style={{ overflowX: 'auto' }}>
                  <table className="adm-table" style={{ width: '100%', fontSize: 13 }}>
                    <thead>
                      <tr>
                        <th>الوقت</th>
                        <th>الكاشير</th>
                        <th>القسم</th>
                        <th>المبلغ</th>
                      </tr>
                    </thead>
                    <tbody>
                      {recentSales.slice(0, 20).map((sale, index) => (
                        <tr key={sale.id || `${sale.created_at}-${index}`}>
                          <td>
                            {sale.created_at
                              ? new Date(sale.created_at).toLocaleString('en-GB')
                              : '—'}
                          </td>
                          <td>{sale.cashier_name || 'كاشير'}</td>
                          <td>{deptLabel(sale.department)}</td>
                          <td>{formatAdminMoney(sale.total || 0)}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              ) : (
                <p style={{ color: 'var(--adm-muted)', margin: 0 }}>لا مبيعات مسجّلة بعد.</p>
              )}
            </div>

            <div className="adm-card" style={{ padding: 16 }}>
              <h3 style={{ marginTop: 0 }}>الموظفون</h3>
              {(data.staff || []).length ? (
                <div style={{ display: 'grid', gap: 8 }}>
                  {(data.staff || []).map((s) => (
                    <div
                      key={s.username}
                      style={{
                        display: 'flex',
                        justifyContent: 'space-between',
                        gap: 10,
                        padding: '10px 12px',
                        background: 'rgba(0,0,0,0.03)',
                        borderRadius: 8,
                      }}
                    >
                      <div>
                        <div style={{ fontWeight: 800 }}>{s.display_name || s.username}</div>
                        <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>
                          {s.username}
                        </div>
                      </div>
                      <div style={{ textAlign: 'left', fontSize: 12, color: 'var(--adm-muted)' }}>
                        <div>{roleLabel(s.role)}</div>
                        <div>{deptLabel(s.department)}</div>
                      </div>
                    </div>
                  ))}
                </div>
              ) : (
                <p style={{ color: 'var(--adm-muted)', margin: 0 }}>لا موظفون بعد التفعيل.</p>
              )}
            </div>
          </div>
        </div>
      ) : null}
    </div>
  );
}
