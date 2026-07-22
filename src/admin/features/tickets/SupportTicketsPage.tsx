import React, { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  createSupportTicket,
  loadSupportTickets,
  updateSupportTicket,
} from '../../../admin-api';
import type { SupportTicket } from '../../../admin-types';
import { useAdminToken } from '../../context/AuthContext';
import { formatAdminDateTime } from '../../utils/formatNumbers';

export function SupportTicketsPage() {
  const token = useAdminToken();
  const [tickets, setTickets] = useState<SupportTicket[]>([]);
  const [status, setStatus] = useState('');
  const [selected, setSelected] = useState<SupportTicket | null>(null);
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);

  const [newPhone, setNewPhone] = useState('');
  const [newSubject, setNewSubject] = useState('');
  const [newOrderId, setNewOrderId] = useState('');
  const [newTripId, setNewTripId] = useState('');
  const [newNotes, setNewNotes] = useState('');

  const refresh = useCallback(async () => {
    if (!token) return;
    setLoading(true);
    setError('');
    try {
      const rows = await loadSupportTickets(token, status || undefined);
      setTickets(rows);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'تعذّر تحميل التذاكر');
    } finally {
      setLoading(false);
    }
  }, [token, status]);

  useEffect(() => {
    void refresh();
  }, [refresh]);

  async function onCreate(e: React.FormEvent) {
    e.preventDefault();
    if (!token || !newPhone.trim()) return;
    try {
      await createSupportTicket(token, {
        userPhone: newPhone.trim(),
        subject: newSubject.trim() || 'تذكرة دعم',
        relatedOrderId: newOrderId.trim() || undefined,
        relatedTaxiRequestId: newTripId.trim() || undefined,
        notes: newNotes.trim(),
      });
      setNewPhone('');
      setNewSubject('');
      setNewOrderId('');
      setNewTripId('');
      setNewNotes('');
      await refresh();
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذّر إنشاء التذكرة');
    }
  }

  return (
    <div>
      <div className="adm-page-header">
        <h1>تذاكر الدعم</h1>
        <Link to="/admin/support-chat" className="adm-btn">
          فتح المحادثات
        </Link>
      </div>

      {error && <p className="adm-error">{error}</p>}

      <form className="adm-card" onSubmit={onCreate} style={{ marginBottom: 16, display: 'grid', gap: 8 }}>
        <h3 style={{ margin: 0 }}>تذكرة جديدة</h3>
        <input className="adm-input" placeholder="هاتف الزبون" value={newPhone} onChange={(e) => setNewPhone(e.target.value)} dir="ltr" required />
        <input className="adm-input" placeholder="الموضوع" value={newSubject} onChange={(e) => setNewSubject(e.target.value)} />
        <input className="adm-input" placeholder="ربط بطلب (اختياري)" value={newOrderId} onChange={(e) => setNewOrderId(e.target.value)} dir="ltr" />
        <input className="adm-input" placeholder="ربط برحلة تكسي (اختياري)" value={newTripId} onChange={(e) => setNewTripId(e.target.value)} dir="ltr" />
        <textarea className="adm-input" placeholder="ملاحظات" value={newNotes} onChange={(e) => setNewNotes(e.target.value)} />
        <button type="submit" className="adm-btn adm-btn-primary">
          إنشاء
        </button>
      </form>

      <div style={{ marginBottom: 12 }}>
        <select className="adm-input" value={status} onChange={(e) => setStatus(e.target.value)}>
          <option value="">كل الحالات</option>
          <option value="open">مفتوحة</option>
          <option value="pending">قيد المعالجة</option>
          <option value="resolved">محلولة</option>
          <option value="closed">مغلقة</option>
        </select>
      </div>

      {loading ? (
        <p style={{ color: 'var(--adm-muted)' }}>جاري التحميل...</p>
      ) : (
        <div className="adm-grid" style={{ gridTemplateColumns: '1fr 1fr', gap: 16 }}>
          <div className="adm-card adm-table-wrap">
            <table className="adm-table">
              <thead>
                <tr>
                  <th>الموضوع</th>
                  <th>الزبون</th>
                  <th>الحالة</th>
                  <th>التحديث</th>
                </tr>
              </thead>
              <tbody>
                {tickets.map((t) => (
                  <tr
                    key={t.id}
                    onClick={() => setSelected(t)}
                    style={{ cursor: 'pointer', background: selected?.id === t.id ? 'var(--adm-surface-2)' : undefined }}
                  >
                    <td>{t.subject}</td>
                    <td dir="ltr">{t.userPhone}</td>
                    <td>{t.status}</td>
                    <td dir="ltr">{formatAdminDateTime(t.updatedAt)}</td>
                  </tr>
                ))}
                {tickets.length === 0 && (
                  <tr>
                    <td colSpan={4} style={{ color: 'var(--adm-muted)' }}>
                      لا توجد تذاكر — نفّذ SQL جدول support_tickets إن لزم
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>

          <div className="adm-card">
            {selected ? (
              <>
                <h3 style={{ marginTop: 0 }}>{selected.subject}</h3>
                <p dir="ltr">{selected.userPhone}</p>
                <p style={{ color: 'var(--adm-muted)' }}>{selected.notes || 'بدون ملاحظات'}</p>
                {selected.relatedOrderId && (
                  <p>
                    طلب:{' '}
                    <Link to={`/admin/orders?id=${encodeURIComponent(selected.relatedOrderId)}`}>
                      {selected.relatedOrderId}
                    </Link>
                  </p>
                )}
                {selected.relatedTaxiRequestId && (
                  <p>
                    رحلة:{' '}
                    <Link to={`/admin/taxi?id=${encodeURIComponent(selected.relatedTaxiRequestId)}`}>
                      {selected.relatedTaxiRequestId}
                    </Link>
                  </p>
                )}
                <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginTop: 12 }}>
                  <Link className="adm-btn" to={`/admin/support-chat?phone=${encodeURIComponent(selected.userPhone)}`}>
                    فتح المحادثة
                  </Link>
                  {(['pending', 'resolved', 'closed'] as const).map((s) => (
                    <button
                      key={s}
                      type="button"
                      className="adm-btn"
                      onClick={() =>
                        void updateSupportTicket(token, selected.id, { status: s })
                          .then((t) => {
                            setSelected(t);
                            return refresh();
                          })
                          .catch((e: unknown) =>
                            setError(e instanceof Error ? e.message : 'فشل التحديث'),
                          )
                      }
                    >
                      {s}
                    </button>
                  ))}
                </div>
              </>
            ) : (
              <p style={{ color: 'var(--adm-muted)' }}>اختر تذكرة لعرض التفاصيل</p>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
