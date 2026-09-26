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
import type { AdminAccountSummary } from '../../../admin-types';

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
    mutationFn: ({
      phone,
      suspended,
      reason,
      scope,
    }: {
      phone: string;
      suspended: boolean;
      reason?: string;
      scope?: 'all' | 'taxi';
    }) => suspendAdminAccount(token, phone, suspended, { reason, scope }),
    onSuccess: () => {
      setSuspendTarget(null);
      qc.invalidateQueries({ queryKey: ['admin-accounts'] });
    },
  });

  const [suspendTarget, setSuspendTarget] = useState<AdminAccountSummary | null>(null);
  const [suspendReason, setSuspendReason] = useState('');
  const [suspendScope, setSuspendScope] = useState<'all' | 'taxi'>('all');

  const openSuspend = (a: AdminAccountSummary) => {
    setSuspendTarget(a);
    setSuspendReason(
      'تم حظرك من التطبيق بسبب شكاوي السائقين.',
    );
    setSuspendScope('all');
  };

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

  const [confirmDelete, setConfirmDelete] = useState<AdminAccountSummary | null>(null);
  const [typedPhone, setTypedPhone] = useState('');

  const openDelete = (a: AdminAccountSummary) => {
    setTypedPhone('');
    setConfirmDelete(a);
  };
  const closeDelete = () => {
    setConfirmDelete(null);
    setTypedPhone('');
  };
  const confirmDeleteMatches = () => {
    if (!confirmDelete) return false;
    const a = String(confirmDelete.phone || '').replace(/\D/g, '');
    const t = typedPhone.replace(/\D/g, '');
    return a.length > 0 && a === t;
  };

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
                            onClick={() => {
                              if (a.isSuspended) {
                                suspendMut.mutate({ phone: a.phone, suspended: false });
                              } else {
                                openSuspend(a);
                              }
                            }}
                          >
                            {a.kind === 'merchant'
                              ? a.isSuspended
                                ? 'إظهار المتجر'
                                : 'إخفاء المتجر'
                              : a.isSuspended
                                ? 'إلغاء التعليق'
                                : 'تعليق'}
                          </button>
                        )}
                        {hasPermission('canDelete') && a.kind !== 'admin' && (
                          <button
                            type="button"
                            className="adm-btn adm-btn-danger adm-btn-sm"
                            onClick={() => openDelete(a)}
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

      {confirmDelete && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            zIndex: 1200,
            background: 'rgba(0,0,0,0.45)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            padding: 16,
          }}
          onClick={closeDelete}
        >
          <div
            className="adm-card"
            style={{ maxWidth: 420, width: '100%' }}
            onClick={(e) => e.stopPropagation()}
          >
            <h3 style={{ marginTop: 0 }}>حذف نهائي للحساب</h3>
            <p style={{ color: 'var(--adm-danger, #dc2626)', lineHeight: 1.7 }}>
              سيتم حذف الحساب <strong>{confirmDelete.displayName || confirmDelete.phone}</strong>{' '}
              نهائياً (المنتجات، الملفات، التوكنات...) ولا يمكن التراجع.
            </p>
            <p style={{ color: 'var(--adm-muted)', lineHeight: 1.7 }}>
              اكتب رقم الحساب لتأكيد الحذف:
            </p>
            <input
              className="adm-input"
              dir="ltr"
              placeholder={confirmDelete.phone}
              value={typedPhone}
              autoFocus
              onChange={(e) => setTypedPhone(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter' && confirmDeleteMatches()) {
                  deleteMut.mutate(confirmDelete.phone);
                  closeDelete();
                }
              }}
            />
            <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end', marginTop: 14 }}>
              <button type="button" className="adm-btn adm-btn-secondary" onClick={closeDelete}>
                إلغاء
              </button>
              <button
                type="button"
                className="adm-btn adm-btn-danger"
                disabled={!confirmDeleteMatches() || deleteMut.isPending}
                onClick={() => {
                  deleteMut.mutate(confirmDelete.phone);
                  closeDelete();
                }}
              >
                {deleteMut.isPending ? 'جاري الحذف...' : 'تأكيد الحذف النهائي'}
              </button>
            </div>
          </div>
        </div>
      )}

      {suspendTarget && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            zIndex: 1200,
            background: 'rgba(0,0,0,0.45)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            padding: 16,
          }}
          onClick={() => setSuspendTarget(null)}
        >
          <div
            className="adm-card"
            style={{ maxWidth: 480, width: '100%' }}
            onClick={(e) => e.stopPropagation()}
          >
            <h3 style={{ marginTop: 0 }}>حظر الحساب</h3>
            <p style={{ color: 'var(--adm-muted)', lineHeight: 1.7 }}>
              سيتم حظر الحساب <strong>{suspendTarget.displayName || suspendTarget.phone}</strong>،
              وقطع جلساته الحالية فوراً.
            </p>

            <label
              style={{ display: 'block', marginBottom: 6, fontWeight: 700 }}
              htmlFor="suspend-reason"
            >
              سبب الحظر (يظهر للمستخدم داخل التطبيق)
            </label>
            <textarea
              id="suspend-reason"
              className="adm-input"
              rows={3}
              maxLength={300}
              value={suspendReason}
              onChange={(e) => setSuspendReason(e.target.value)}
              placeholder="مثال: تم حظرك من التطبيق بسبب شكاوي السائقين."
            />

            <label
              style={{ display: 'block', margin: '12px 0 6px', fontWeight: 700 }}
              htmlFor="suspend-scope"
            >
              نطاق الحظر
            </label>
            <select
              id="suspend-scope"
              className="adm-input"
              value={suspendScope}
              onChange={(e) => setSuspendScope(e.target.value as 'all' | 'taxi')}
            >
              <option value="all">كل خدمات التطبيق</option>
              <option value="taxi">خدمة التكسي فقط</option>
            </select>

            <p style={{ color: 'var(--adm-muted)', fontSize: 12, lineHeight: 1.7 }}>
              الحظر يُطبَّق من السيرفر، ويظهر للمستخدم بدون الحاجة لتحديث التطبيق.
            </p>

            <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end', marginTop: 14 }}>
              <button
                type="button"
                className="adm-btn adm-btn-secondary"
                onClick={() => setSuspendTarget(null)}
              >
                إلغاء
              </button>
              <button
                type="button"
                className="adm-btn adm-btn-danger"
                disabled={suspendMut.isPending}
                onClick={() =>
                  suspendMut.mutate({
                    phone: suspendTarget.phone,
                    suspended: true,
                    reason: suspendReason.trim(),
                    scope: suspendScope,
                  })
                }
              >
                {suspendMut.isPending ? 'جاري الحظر...' : 'تأكيد الحظر'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
