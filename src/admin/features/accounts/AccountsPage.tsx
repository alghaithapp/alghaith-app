import React, { useEffect, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Link } from 'react-router-dom';
import {
  deleteAdminAccount,
  loadAdminAccountsPage,
  suspendAdminAccount,
} from '../../../admin-api';
import { useAdminToken, useAuth } from '../../context/AuthContext';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { accountKindWhatsAppRole } from '../../utils/whatsapp';

const PAGE_SIZE = 25;

export function AccountsPage() {
  const token = useAdminToken();
  const { hasPermission } = useAuth();
  const qc = useQueryClient();
  const [q, setQ] = useState('');
  const [debouncedQ, setDebouncedQ] = useState('');
  const [kind, setKind] = useState('all');
  const [page, setPage] = useState(1);

  useEffect(() => {
    const timer = window.setTimeout(() => setDebouncedQ(q.trim()), 300);
    return () => window.clearTimeout(timer);
  }, [q]);

  useEffect(() => {
    setPage(1);
  }, [debouncedQ, kind]);

  const { data, isLoading, isFetching } = useQuery({
    queryKey: ['admin-accounts', page, PAGE_SIZE, debouncedQ, kind],
    queryFn: () =>
      loadAdminAccountsPage(token, {
        page,
        limit: PAGE_SIZE,
        q: debouncedQ,
        kind,
      }),
    placeholderData: (prev) => prev,
  });

  useEffect(() => {
    if (data?.page != null && data.page !== page) {
      setPage(data.page);
    }
  }, [data?.page, page]);

  const suspendMut = useMutation({
    mutationFn: ({ phone, suspended }: { phone: string; suspended: boolean }) =>
      suspendAdminAccount(token, phone, suspended),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['admin-accounts'] }),
  });

  const deleteMut = useMutation({
    mutationFn: (phone: string) => deleteAdminAccount(token, phone),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['admin-accounts'] }),
  });

  const items = data?.items ?? [];
  const total = data?.total ?? 0;
  const pageCount = data?.pageCount ?? 1;
  const currentPage = data?.page ?? page;
  const from = total === 0 ? 0 : (currentPage - 1) * PAGE_SIZE + 1;
  const to = total === 0 ? 0 : Math.min(currentPage * PAGE_SIZE, total);

  return (
    <div>
      <div className="adm-page-header">
        <h1>الحسابات</h1>
        <Link to="/admin/customers/new" className="adm-btn adm-btn-primary">+ زبون جديد</Link>
      </div>
      <p style={{ color: 'var(--adm-muted)', marginTop: -8, marginBottom: 16 }}>
        هنا كل أنواع الحسابات. لعرض الزبائن فقط اختر «زبائن» من القائمة.
      </p>

      <div className="adm-card" style={{ marginBottom: 16, display: 'flex', gap: 12, flexWrap: 'wrap' }}>
        <input
          className="adm-input"
          style={{ maxWidth: 280 }}
          placeholder="بحث بالاسم أو الهاتف..."
          value={q}
          onChange={(e) => setQ(e.target.value)}
        />
        <select
          className="adm-select"
          style={{ maxWidth: 180 }}
          value={kind}
          onChange={(e) => setKind(e.target.value)}
        >
          <option value="all">الكل</option>
          <option value="customer">زبائن</option>
          <option value="merchant">تجار</option>
          <option value="driver">سائقون</option>
          <option value="courier">مندوبون</option>
          <option value="admin">مشرفون</option>
        </select>
      </div>

      {isLoading && !data ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : (
        <>
          <div className="adm-pager-meta">
            {total === 0
              ? 'لا توجد نتائج'
              : `عرض ${from}–${to} من ${total}`}
            {isFetching && !isLoading ? ' · تحديث...' : ''}
          </div>

          <div className="adm-table-wrap">
            <table className="adm-table">
              <thead>
                <tr>
                  <th>الاسم</th>
                  <th>الهاتف</th>
                  <th>النوع</th>
                  <th>الحالة</th>
                  <th>إجراءات</th>
                </tr>
              </thead>
              <tbody>
                {items.map((a) => (
                  <tr key={a.phone}>
                    <td>{a.fullName || a.displayName || '—'}</td>
                    <td dir="ltr">{a.phone}</td>
                    <td><span className="adm-badge adm-badge-muted">{a.kind}</span></td>
                    <td>
                      {a.isSuspended ? (
                        <span className="adm-badge adm-badge-danger">موقوف</span>
                      ) : (
                        <span className="adm-badge adm-badge-success">نشط</span>
                      )}
                    </td>
                    <td>
                      <div className="adm-contact-actions">
                        <WhatsAppButton
                          phone={a.phone}
                          role={accountKindWhatsAppRole(a.kind)}
                          displayName={a.fullName || a.displayName}
                        />
                        {a.kind === 'merchant' && (
                          <Link
                            to={`/admin/merchants/${encodeURIComponent(a.phone)}`}
                            className="adm-btn adm-btn-secondary adm-btn-sm"
                          >
                            التفاصيل
                          </Link>
                        )}
                        {a.kind === 'courier' && (
                          <Link
                            to={`/admin/couriers/${encodeURIComponent(a.phone)}`}
                            className="adm-btn adm-btn-secondary adm-btn-sm"
                          >
                            التفاصيل
                          </Link>
                        )}
                        {a.kind === 'driver' && (
                          <Link
                            to={`/admin/drivers/${encodeURIComponent(a.phone)}`}
                            className="adm-btn adm-btn-secondary adm-btn-sm"
                          >
                            التفاصيل
                          </Link>
                        )}
                        {hasPermission('canSuspend') && (
                          <button
                            type="button"
                            className="adm-btn adm-btn-secondary adm-btn-sm"
                            onClick={() =>
                              suspendMut.mutate({ phone: a.phone, suspended: !a.isSuspended })
                            }
                          >
                            {a.isSuspended ? 'إلغاء التعليق' : 'تعليق'}
                          </button>
                        )}
                        {hasPermission('canDelete') && a.kind !== 'admin' && (
                          <button
                            type="button"
                            className="adm-btn adm-btn-danger adm-btn-sm"
                            onClick={() => {
                              if (confirm('حذف الحساب نهائياً؟')) deleteMut.mutate(a.phone);
                            }}
                          >
                            حذف
                          </button>
                        )}
                      </div>
                    </td>
                  </tr>
                ))}
                {items.length === 0 && (
                  <tr>
                    <td colSpan={5} style={{ color: 'var(--adm-muted)', textAlign: 'center' }}>
                      لا توجد حسابات مطابقة
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>

          <div className="adm-pager">
            <button
              type="button"
              className="adm-btn adm-btn-secondary adm-btn-sm"
              disabled={currentPage <= 1 || isFetching}
              onClick={() => setPage((p) => Math.max(1, p - 1))}
            >
              السابق
            </button>
            <span className="adm-pager-label">
              صفحة {currentPage} من {pageCount}
            </span>
            <button
              type="button"
              className="adm-btn adm-btn-secondary adm-btn-sm"
              disabled={currentPage >= pageCount || isFetching}
              onClick={() => setPage((p) => p + 1)}
            >
              التالي
            </button>
          </div>
        </>
      )}
    </div>
  );
}
