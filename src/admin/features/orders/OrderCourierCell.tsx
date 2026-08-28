import React from 'react';
import type { AdminOpsOrder, DeliveryAssignmentHistoryEntry } from '../../../admin-types';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import { formatAdminDateTime } from '../../utils/formatNumbers';
import type { WhatsAppContactRole } from '../../utils/whatsapp';

function assigneeRoleLabel(role?: string) {
  if (role === 'driver') return 'كابتن';
  if (role === 'delivery' || role === 'courier') return 'مندوب';
  return '';
}

function assigneeWhatsAppRole(role?: string): WhatsAppContactRole {
  return role === 'driver' ? 'driver' : 'courier';
}

function endReasonLabel(reason?: string | null) {
  switch (String(reason || '').trim()) {
    case 'cancelled_by_assignee':
      return 'ألغى القبول';
    case 'customer_cancelled':
      return 'إلغاء الزبون';
    case 'admin_cleared':
      return 'إزالة من الإدارة';
    case 'admin_reassigned':
      return 'إعادة تعيين';
    case 'delivered':
      return 'تم التسليم';
    default:
      return reason ? String(reason) : '—';
  }
}

function AssignmentHistoryItem({ entry }: { entry: DeliveryAssignmentHistoryEntry }) {
  const roleLabel = assigneeRoleLabel(entry.role);
  const displayName = entry.name?.trim() || entry.phone;
  const ended = Boolean(entry.endedAt);

  return (
    <div className="adm-orders-assignee-history-item">
      <div style={{ fontWeight: 600 }}>
        {displayName}
        {roleLabel ? (
          <span className="adm-badge adm-badge-muted" style={{ marginInlineStart: 6 }}>
            {roleLabel}
          </span>
        ) : null}
      </div>
      {entry.phone && entry.name && entry.phone !== entry.name ? (
        <div style={{ fontSize: 11, color: 'var(--adm-muted)' }} dir="ltr">
          {entry.phone}
        </div>
      ) : null}
      <div style={{ fontSize: 11, color: 'var(--adm-muted)' }}>
        قبول: {entry.acceptedAt ? formatAdminDateTime(entry.acceptedAt) : '—'}
        {entry.acceptedBy === 'admin' ? ' · من الإدارة' : null}
      </div>
      {ended ? (
        <div style={{ fontSize: 11, color: 'var(--adm-muted)' }}>
          انتهاء: {formatAdminDateTime(entry.endedAt)} · {endReasonLabel(entry.endReason)}
        </div>
      ) : (
        <div style={{ fontSize: 11, color: 'var(--adm-success, #15803d)' }}>نشط حالياً</div>
      )}
    </div>
  );
}

export function OrderCourierCell({ order }: { order: AdminOpsOrder }) {
  const phone = (order.courierPhone || '').trim();
  const name = (order.assignedCourierName || '').trim();
  const roleLabel = assigneeRoleLabel(order.deliveryAssigneeRole);
  const orderRef = order.orderNumber || order.id;
  const hasAssignee = Boolean(phone || name);
  const history = Array.isArray(order.deliveryAssignmentHistory)
    ? order.deliveryAssignmentHistory
    : [];

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 8, minWidth: 140 }}>
      {!hasAssignee ? (
        <span style={{ fontSize: 12, color: 'var(--adm-muted)' }}>لم يُقبل بعد</span>
      ) : (
        <div>
          <div style={{ fontWeight: 700 }}>
            {name || phone}
            {roleLabel ? (
              <span
                className="adm-badge adm-badge-muted"
                style={{ marginInlineStart: 6, fontWeight: 600 }}
              >
                {roleLabel}
              </span>
            ) : null}
          </div>
          {phone && name && phone !== name ? (
            <div style={{ fontSize: 12, color: 'var(--adm-muted)' }} dir="ltr">
              {phone}
            </div>
          ) : null}
          <WhatsAppButton
            phone={phone}
            role={assigneeWhatsAppRole(order.deliveryAssigneeRole)}
            displayName={name || undefined}
            label="تواصل عبر واتساب"
            message={
              orderRef
                ? `السلام عليكم، تواصل من إدارة تطبيق الغيث بخصوص طلب التوصيل رقم ${orderRef}.`
                : undefined
            }
          />
        </div>
      )}

      {history.length > 0 ? (
        <details className="adm-orders-assignee-history">
          <summary style={{ fontSize: 12, cursor: 'pointer', color: 'var(--adm-muted)' }}>
            سجل القبول ({history.length})
          </summary>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8, marginTop: 8 }}>
            {[...history].reverse().map((entry, index) => (
              <AssignmentHistoryItem key={`${entry.phone}-${entry.acceptedAt}-${index}`} entry={entry} />
            ))}
          </div>
        </details>
      ) : null}
    </div>
  );
}
