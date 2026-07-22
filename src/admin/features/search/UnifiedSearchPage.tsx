import React, { useState } from 'react';
import { Link } from 'react-router-dom';
import { adminUnifiedSearch } from '../../../admin-api';
import type { AdminSearchResult } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { formatAdminMoney } from '../../utils/formatNumbers';

export function UnifiedSearchPage() {
  const token = useAdminToken();
  const [q, setQ] = useState('');
  const [result, setResult] = useState<AdminSearchResult | null>(null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);

  async function onSearch(e: React.FormEvent) {
    e.preventDefault();
    if (!token || q.trim().length < 3) {
      setError('أدخل 3 أحرف على الأقل');
      return;
    }
    setLoading(true);
    setError('');
    try {
      setResult(await adminUnifiedSearch(token, q.trim()));
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'فشل البحث');
      setResult(null);
    } finally {
      setLoading(false);
    }
  }

  return (
    <div>
      <div className="adm-page-header">
        <h1>بحث موحّد</h1>
      </div>
      <form className="adm-card" onSubmit={onSearch} style={{ display: 'flex', gap: 8 }}>
        <input
          className="adm-input"
          style={{ flex: 1 }}
          placeholder="هاتف / رقم طلب / معرف رحلة"
          value={q}
          onChange={(e) => setQ(e.target.value)}
          dir="ltr"
        />
        <button type="submit" className="adm-btn adm-btn-primary" disabled={loading}>
          {loading ? '...' : 'بحث'}
        </button>
      </form>
      {error && <p className="adm-error">{error}</p>}

      {result && (
        <div style={{ marginTop: 16, display: 'grid', gap: 16 }}>
          <div className="adm-card">
            <h3 style={{ marginTop: 0 }}>حسابات ({result.accounts.length})</h3>
            {result.accounts.map((a) => (
              <div key={a.phone} style={{ marginBottom: 8 }}>
                <Link to={a.href}>{a.name || a.phone}</Link>
                <span style={{ color: 'var(--adm-muted)', marginRight: 8 }} dir="ltr">
                  {a.phone} · {a.role || '—'}
                </span>
              </div>
            ))}
            {result.accounts.length === 0 && (
              <p style={{ color: 'var(--adm-muted)' }}>لا نتائج</p>
            )}
          </div>

          <div className="adm-card">
            <h3 style={{ marginTop: 0 }}>طلبات ({result.orders.length})</h3>
            {result.orders.map((o) => (
              <div key={o.id} style={{ marginBottom: 8 }}>
                <Link to={o.href}>{o.orderNumber || o.id.slice(0, 8)}</Link>
                <span style={{ color: 'var(--adm-muted)', marginRight: 8 }}>
                  {o.statusAr || o.statusKey} · {formatAdminMoney(o.price)}
                </span>
              </div>
            ))}
            {result.orders.length === 0 && (
              <p style={{ color: 'var(--adm-muted)' }}>لا نتائج</p>
            )}
          </div>

          <div className="adm-card">
            <h3 style={{ marginTop: 0 }}>رحلات تكسي ({result.trips.length})</h3>
            {result.trips.map((t) => (
              <div key={t.id} style={{ marginBottom: 8 }}>
                <Link to={t.href}>{t.requestNumber || t.id.slice(0, 8)}</Link>
                <span style={{ color: 'var(--adm-muted)', marginRight: 8 }}>
                  {t.statusAr || t.statusKey} · {formatAdminMoney(t.fare)}
                </span>
              </div>
            ))}
            {result.trips.length === 0 && (
              <p style={{ color: 'var(--adm-muted)' }}>لا نتائج</p>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
