import React from 'react';
import { Link } from 'react-router-dom';

function ChatIcon({ size = 16 }: { size?: number }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
    >
      <path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z" />
    </svg>
  );
}

type Props = {
  phone?: string | null;
  displayName?: string | null;
  /** رقم الطلب — يُمرَّر لصفحة الدعم لملء رسالة افتتاحية */
  orderRef?: string | null;
  label?: string;
  size?: 'sm' | 'md';
  className?: string;
  title?: string;
  hideWhenUnavailable?: boolean;
};

function buildSupportChatHref(phone: string, orderRef?: string | null): string {
  const params = new URLSearchParams({ phone });
  const order = (orderRef || '').trim();
  if (order) params.set('order', order);
  return `/admin/support-chat?${params.toString()}`;
}

export function SupportChatButton({
  phone,
  displayName,
  orderRef,
  label = 'محادثة في التطبيق',
  size = 'sm',
  className = '',
  title,
  hideWhenUnavailable = true,
}: Props) {
  const normalizedPhone = (phone || '').trim();
  const sizeClass = size === 'sm' ? 'adm-btn-sm' : '';
  const classes = ['adm-btn', 'adm-btn-support-chat', sizeClass, className]
    .filter(Boolean)
    .join(' ');

  if (!normalizedPhone) {
    if (hideWhenUnavailable) return null;
    return (
      <button type="button" className={classes} disabled title="لا يوجد رقم للزبون">
        <ChatIcon size={size === 'sm' ? 14 : 16} />
        <span>{label}</span>
      </button>
    );
  }

  const href = buildSupportChatHref(normalizedPhone, orderRef);
  const resolvedTitle =
    title ||
    `فتح محادثة الدعم مع ${displayName || normalizedPhone} داخل التطبيق`;

  return (
    <Link to={href} className={classes} title={resolvedTitle} aria-label={resolvedTitle}>
      <ChatIcon size={size === 'sm' ? 14 : 16} />
      <span>{label}</span>
    </Link>
  );
}
