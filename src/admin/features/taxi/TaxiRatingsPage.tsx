import React, { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { Star } from 'lucide-react';
import { loadAdminTaxiRatings } from '../../../admin-api';
import type { AdminTaxiTrip } from '../../../admin-types';
import { AdminPagination } from '../../components/AdminPagination';
import { useAdminToken } from '../../context/AuthContext';
import { formatAdminDateTime, formatAdminMoney } from '../../utils/formatNumbers';

const PAGE_SIZE = 25;

function starsLabel(rating: number) {
  const n = Math.max(0, Math.min(5, Math.round(rating)));
  return `${'★'.repeat(n)}${'☆'.repeat(5 - n)}`;
}

export function TaxiRatingsPage() {
  const token = useAdminToken();
  const [items, setItems] = useState<AdminTaxiTrip[]>([]);
  const [total, setTotal] = useState(0);
  const [page, setPage] = useState(1);
  const [days, setDays] = useState(90);
  const [phoneInput, setPhoneInput] = useState('');
  const [phone, setPhone] = useState('');
  const [ratingFilter, setRatingFilter] = useState('');
  const [needsReviewOnly, setNeedsReviewOnly] = useState(false);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [stats, setStats] = useState<{
    total: number;
    averageRating: number;
    lowCount: number;
    withComment: number;
    needsReviewCount: number;
    days: number;
  } | null>(null);

  const refresh = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    setError('');
    try {
      const minRating =
        ratingFilter === 'low' ? 1 : ratingFilter === 'high' ? 4 : ratingFilter ? Number(ratingFilter) : undefined;
      const maxRating =
        ratingFilter === 'low' ? 2 : ratingFilter === 'high' ? 5 : ratingFilter ? Number(ratingFilter) : undefined;
      const result = await loadAdminTaxiRatings(token, {
        days,
        page,
        limit: PAGE_SIZE,
        phone: phone.trim() || undefined,
        minRating: Number.isFinite(minRating) ? minRating : undefined,
        maxRating: Number.isFinite(maxRating) ? maxRating : undefined,
        needsReview: needsReviewOnly || undefined,
      });
      setItems(result.items);
      setTotal(result.total);
      if (result.stats) setStats(result.stats);
      if (result.page !== page) setPage(result.page);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل التقييمات');
    } finally {
      setLoading(false);
    }
  }, [token, days, page, phone, ratingFilter, needsReviewOnly]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  return (
    <div>
      <div className="adm-page-header">
        <div>
          <h1 style={{ display: 'flex', alignItems: 'center', gap: 8, margin: 0 }}>
            <Star size={22} />
            تقييمات التكسي
          </h1>
          <p style={{ margin: '6px 0 0', color: 'var(--adm-muted)', fontSize: 13 }}>
            تقييمات الزبائن للكباتن بعد اكتمال الرحلة
          </p>
        </div>
        <Link to="/admin/taxi" className="adm-btn">
          تشغيل التكسي
        </Link>
      </div>

      {error && <p className="adm-error">{error}</p>}

      {stats && (
        <div className="adm-grid adm-grid-3" style={{ marginBottom: 16 }}>
          <div className="adm-card">
            <div className="adm-stat-value">{stats.total}</div>
            <div className="adm-stat-label">تقييم خلال {stats.days} يوم</div>
          </div>
          <div className="adm-card">
            <div className="adm-stat-value">{stats.averageRating || '—'}</div>
            <div className="adm-stat-label">متوسط النجوم</div>
          </div>
          <div className="adm-card">
            <div className="adm-stat-value" style={{ color: 'var(--adm-danger)' }}>
              {stats.lowCount}
            </div>
            <div className="adm-stat-label">تقييم منخفض (1–2)</div>
          </div>
          <div className="adm-card">
            <div className="adm-stat-value">{stats.withComment}</div>
            <div className="adm-stat-label">مع تعليق</div>
          </div>
          <div className="adm-card">
            <div className="adm-stat-value">{stats.needsReviewCount}</div>
            <div className="adm-stat-label">تحتاج مراجعة</div>
          </div>
        </div>
      )}

      <div
        className="adm-card"
        style={{
          marginBottom: 16,
          display: 'flex',
          flexWrap: 'wrap',
          gap: 10,
          alignItems: 'end',
        }}
      >
        <label className="adm-field" style={{ margin: 0, minWidth: 140 }}>
          <span className="adm-label">الفترة</span>
          <select
            className="adm-input"
            value={days}
            onChange={(e) => {
              setPage(1);
              setDays(Number(e.target.value));
            }}
          >
            <option value={30}>آخر 30 يوم</option>
            <option value={90}>آخر 90 يوم</option>
            <option value={180}>آخر 180 يوم</option>
            <option value={365}>آخر سنة</option>
          </select>
        </label>
        <label className="adm-field" style={{ margin: 0, minWidth: 150 }}>
          <span className="adm-label">التقييم</span>
          <select
            className="adm-input"
            value={ratingFilter}
            onChange={(e) => {
              setPage(1);
              setRatingFilter(e.target.value);
            }}
          >
            <option value="">الكل</option>
            <option value="low">منخفض (1–2)</option>
            <option value="3">3 نجوم</option>
            <option value="high">مرتفع (4–5)</option>
            <option value="5">5 نجوم</option>
            <option value="1">1 نجمة</option>
            <option value="2">2 نجوم</option>
            <option value="4">4 نجوم</option>
          </select>
        </label>
        <label className="adm-field" style={{ margin: 0, minWidth: 180 }}>
          <span className="adm-label">هاتف زبون أو كابتن</span>
          <input
            className="adm-input"
            dir="ltr"
            placeholder="07xxxxxxxx"
            value={phoneInput}
            onChange={(e) => setPhoneInput(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') {
                setPage(1);
                setPhone(phoneInput.trim());
              }
            }}
          />
        </label>
        <label
          style={{
            display: 'flex',
            alignItems: 'center',
            gap: 8,
            fontSize: 13,
            marginBottom: 8,
          }}
        >
          <input
            type="checkbox"
            checked={needsReviewOnly}
            onChange={(e) => {
              setPage(1);
              setNeedsReviewOnly(e.target.checked);
            }}
          />
          تحتاج مراجعة فقط
        </label>
        <button
          type="button"
          className="adm-btn adm-btn-primary"
          onClick={() => {
            const nextPhone = phoneInput.trim();
            setPage(1);
            if (nextPhone === phone && page === 1) {
              void refresh();
            } else {
              setPhone(nextPhone);
            }
          }}
          disabled={loading}
        >
          {loading ? 'جاري التحميل…' : 'بحث'}
        </button>
      </div>

      <div className="adm-card adm-table-wrap">
        {loading && items.length === 0 ? (
          <p style={{ color: 'var(--adm-muted)', padding: 16 }}>جاري التحميل…</p>
        ) : items.length === 0 ? (
          <p style={{ color: 'var(--adm-muted)', padding: 16 }}>لا توجد تقييمات مطابقة.</p>
        ) : (
          <table className="adm-table">
            <thead>
              <tr>
                <th>التقييم</th>
                <th>التعليق</th>
                <th>الزبون</th>
                <th>الكابتن</th>
                <th>الرحلة</th>
                <th>المسار</th>
                <th>الأجرة</th>
                <th>وقت التقييم</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              {items.map((trip) => {
                const rating = Number(trip.driverRating || 0);
                const low = rating > 0 && rating <= 2;
                return (
                  <tr key={trip.id}>
                    <td>
                      <div
                        style={{
                          color: low ? 'var(--adm-danger)' : 'var(--adm-warning, #c9a227)',
                          fontWeight: 700,
                          letterSpacing: 1,
                        }}
                        title={`${rating} / 5`}
                      >
                        {starsLabel(rating)}
                      </div>
                      <div style={{ fontSize: 12, color: 'var(--adm-muted)' }}>{rating}/5</div>
                      {trip.adminReviewRequired ? (
                        <span className="adm-badge adm-badge-warning" style={{ marginTop: 4 }}>
                          مراجعة
                        </span>
                      ) : null}
                    </td>
                    <td style={{ maxWidth: 240, whiteSpace: 'pre-wrap' }}>
                      {trip.ratingComment?.trim() || (
                        <span style={{ color: 'var(--adm-muted)' }}>—</span>
                      )}
                    </td>
                    <td dir="ltr" style={{ fontSize: 13 }}>
                      {trip.customerName ? (
                        <div style={{ fontWeight: 600 }}>{trip.customerName}</div>
                      ) : null}
                      {trip.customerPhone || '—'}
                    </td>
                    <td dir="ltr" style={{ fontSize: 13 }}>
                      {trip.driverName ? (
                        <div style={{ fontWeight: 600 }}>{trip.driverName}</div>
                      ) : null}
                      {trip.driverPhone || '—'}
                    </td>
                    <td>
                      <div style={{ fontWeight: 600 }}>
                        {trip.requestNumber || trip.id.slice(0, 8)}
                      </div>
                    </td>
                    <td style={{ maxWidth: 220, fontSize: 12 }}>
                      <div>{trip.pickupAddress || '—'}</div>
                      <div style={{ color: 'var(--adm-muted)' }}>→ {trip.dropoffAddress || '—'}</div>
                    </td>
                    <td>{formatAdminMoney(trip.fare)}</td>
                    <td style={{ fontSize: 12, whiteSpace: 'nowrap' }}>
                      {formatAdminDateTime(trip.ratedAt || trip.completedAt || trip.createdAt)}
                    </td>
                    <td>
                      <Link
                        className="adm-btn adm-btn-sm"
                        to={`/admin/taxi?id=${encodeURIComponent(trip.id)}`}
                      >
                        عرض
                      </Link>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        )}
        <AdminPagination
          page={page}
          pageSize={PAGE_SIZE}
          total={total}
          onPageChange={setPage}
        />
      </div>
    </div>
  );
}
