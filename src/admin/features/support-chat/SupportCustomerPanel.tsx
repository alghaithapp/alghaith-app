import React from 'react';
import { Link } from 'react-router-dom';
import {
  ExternalLink,
  Package,
  RefreshCw,
  ShoppingBag,
  Ticket,
  User,
} from 'lucide-react';
import type { SupportCustomerContext } from '../../../admin-api';
import {
  formatAdminMoney,
  formatAdminShortDateTime,
} from '../../utils/formatNumbers';
import {
  roleBadgeClass,
  ticketPriorityLabel,
  ticketStatusLabel,
  threadTitle,
} from './supportChatUtils';

interface Props {
  context: SupportCustomerContext | null;
  loading: boolean;
  onRefresh: () => void;
}

export function SupportCustomerPanel({ context, loading, onRefresh }: Props) {
  if (!context && !loading) {
    return (
      <aside className="adm-support-context">
        <div className="adm-support-context-empty">
          <User size={36} strokeWidth={1.4} />
          <p>اختر محادثة لعرض ملف العميل والسجل</p>
        </div>
      </aside>
    );
  }

  const displayName = threadTitle(context?.name, context?.phone || '');

  return (
    <aside className="adm-support-context">
      <div className="adm-support-context-head">
        <div>
          <strong>ملف العميل</strong>
          <p className="adm-support-context-sub">سياق الدعم والعمليات</p>
        </div>
        <button
          type="button"
          className="adm-btn adm-btn-ghost adm-btn-sm"
          onClick={onRefresh}
          disabled={loading || !context}
          title="تحديث البيانات"
        >
          <RefreshCw size={14} className={loading ? 'adm-spin' : undefined} />
        </button>
      </div>

      {loading && !context ? (
        <div className="adm-support-context-loading">جاري تحميل بيانات العميل…</div>
      ) : null}

      {context ? (
        <div className="adm-support-context-body">
          <section className="adm-support-context-card">
            <div className="adm-support-context-avatar">{displayName.slice(0, 1)}</div>
            <div className="adm-support-context-profile">
              <div className="adm-support-context-name">{displayName}</div>
              <div className="adm-support-context-phone" dir="ltr">
                {context.phone}
              </div>
              <div className="adm-support-context-badges">
                <span className={`adm-support-role-badge ${roleBadgeClass(context.role)}`}>
                  {context.roleLabel}
                </span>
                {context.storeName ? (
                  <span className="adm-support-store-badge">{context.storeName}</span>
                ) : null}
              </div>
            </div>
          </section>

          <section className="adm-support-context-stats">
            <div className="adm-support-stat">
              <span className="adm-support-stat-value">{context.conversation.messageCount}</span>
              <span className="adm-support-stat-label">رسالة</span>
            </div>
            <div className="adm-support-stat">
              <span className="adm-support-stat-value">{context.orders.length}</span>
              <span className="adm-support-stat-label">طلبات حديثة</span>
            </div>
            <div className="adm-support-stat">
              <span className="adm-support-stat-value">{context.tickets.filter((t) => t.status === 'open').length}</span>
              <span className="adm-support-stat-label">تذاكر مفتوحة</span>
            </div>
          </section>

          {context.conversation.firstMessageAt ? (
            <div className="adm-support-context-meta">
              <span>أول تواصل: {formatAdminShortDateTime(context.conversation.firstMessageAt)}</span>
              {context.conversation.lastMessageAt ? (
                <span>آخر نشاط: {formatAdminShortDateTime(context.conversation.lastMessageAt)}</span>
              ) : null}
            </div>
          ) : null}

          <div className="adm-support-context-actions">
            <Link to={context.links.account} className="adm-support-context-link">
              <User size={14} />
              حساب العميل
              <ExternalLink size={12} />
            </Link>
            <Link to={context.links.tickets} className="adm-support-context-link">
              <Ticket size={14} />
              تذاكر الدعم
              <ExternalLink size={12} />
            </Link>
          </div>

          <section className="adm-support-context-section">
            <div className="adm-support-context-section-head">
              <ShoppingBag size={15} />
              <strong>آخر الطلبات</strong>
            </div>
            {context.orders.length === 0 ? (
              <p className="adm-support-context-empty-line">لا توجد طلبات حديثة</p>
            ) : (
              <ul className="adm-support-context-list">
                {context.orders.map((order) => (
                  <li key={order.id}>
                    <Link to={order.href} className="adm-support-context-item">
                      <span className="adm-support-context-item-title">
                        #{order.orderNumber || order.id.slice(-6)}
                      </span>
                      <span className="adm-support-context-item-sub">
                        {order.statusAr || '—'}
                        {order.total != null ? ` · ${formatAdminMoney(order.total)}` : ''}
                      </span>
                      <span className="adm-support-context-item-time">
                        {formatAdminShortDateTime(order.createdAt)}
                      </span>
                    </Link>
                  </li>
                ))}
              </ul>
            )}
          </section>

          <section className="adm-support-context-section">
            <div className="adm-support-context-section-head">
              <Package size={15} />
              <strong>آخر رحلات التاكسي</strong>
            </div>
            {context.trips.length === 0 ? (
              <p className="adm-support-context-empty-line">لا توجد رحلات حديثة</p>
            ) : (
              <ul className="adm-support-context-list">
                {context.trips.map((trip) => (
                  <li key={trip.id}>
                    <Link to={trip.href} className="adm-support-context-item">
                      <span className="adm-support-context-item-title">رحلة {trip.id.slice(-6)}</span>
                      <span className="adm-support-context-item-sub">
                        {trip.statusAr || '—'}
                        {trip.fare != null ? ` · ${formatAdminMoney(trip.fare)}` : ''}
                      </span>
                      <span className="adm-support-context-item-time">
                        {formatAdminShortDateTime(trip.createdAt)}
                      </span>
                    </Link>
                  </li>
                ))}
              </ul>
            )}
          </section>

          <section className="adm-support-context-section">
            <div className="adm-support-context-section-head">
              <Ticket size={15} />
              <strong>تذاكر الدعم</strong>
            </div>
            {context.tickets.length === 0 ? (
              <p className="adm-support-context-empty-line">لا توجد تذاكر مسجّلة</p>
            ) : (
              <ul className="adm-support-context-list">
                {context.tickets.slice(0, 5).map((ticket) => (
                  <li key={ticket.id} className="adm-support-ticket-row">
                    <div className="adm-support-ticket-subject">{ticket.subject}</div>
                    <div className="adm-support-ticket-meta">
                      <span className={`adm-support-ticket-status is-${ticket.status}`}>
                        {ticketStatusLabel(ticket.status)}
                      </span>
                      <span>{ticketPriorityLabel(ticket.priority)}</span>
                      <span>{formatAdminShortDateTime(ticket.updatedAt)}</span>
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </section>
        </div>
      ) : null}
    </aside>
  );
}
