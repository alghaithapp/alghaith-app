import React from 'react';
import type { AdminOpsOrder } from '../../../admin-types';
import { WhatsAppButton } from '../../components/WhatsAppButton';
import type { WhatsAppContactRole } from '../../utils/whatsapp';

function assigneeRoleLabel(role?: string) {
  if (role === 'driver') return 'كابتن';
  if (role === 'courier') return 'مندوب';
  return '';
}

function assigneeWhatsAppRole(role?: string): WhatsAppContactRole {
  return role === 'driver' ? 'driver' : 'courier';
}

export function OrderCourierCell({ order }: { order: AdminOpsOrder }) {
  const phone = (order.courierPhone || '').trim();
  const name = (order.assignedCourierName || '').trim();
  const roleLabel = assigneeRoleLabel(order.deliveryAssigneeRole);
  const orderRef = order.orderNumber || order.id;
  const hasAssignee = Boolean(phone || name);

  if (!hasAssignee) {
    return (
      <span style={{ fontSize: 12, color: 'var(--adm-muted)' }}>لم يُقبل بعد</span>
    );
  }

  const displayName = name || phone;
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 6, minWidth: 140 }}>
      <div>
        <div style={{ fontWeight: 700 }}>
          {displayName}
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
      </div>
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
  );
}
