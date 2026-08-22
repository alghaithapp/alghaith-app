import type { SupportChatMessage } from '../../../admin-api';

export const SUPPORT_AGENT_NAME = 'فريق الدعم — الغيث';

export function threadTitle(name: string | null | undefined, phone: string) {
  return name?.trim() || phone;
}

export function isCustomerMessage(msg: SupportChatMessage) {
  return msg.thread_id === msg.sender_phone;
}

export function messageTypeLabel(type: string) {
  switch (String(type || 'text').trim()) {
    case 'image':
      return 'صورة';
    case 'voice':
      return 'رسالة صوتية';
    case 'sticker':
      return 'ملصق';
    case 'call':
      return 'مكالمة';
    default:
      return 'نص';
  }
}

export function ticketStatusLabel(status: string) {
  switch (String(status || '').trim()) {
    case 'open':
      return 'مفتوحة';
    case 'in_progress':
      return 'قيد المعالجة';
    case 'resolved':
      return 'مغلقة';
    case 'closed':
      return 'مغلقة';
    default:
      return status || '—';
  }
}

export function ticketPriorityLabel(priority: string) {
  switch (String(priority || '').trim()) {
    case 'high':
      return 'عالية';
    case 'urgent':
      return 'عاجلة';
    case 'low':
      return 'منخفضة';
    default:
      return 'عادية';
  }
}

export function roleBadgeClass(role: string) {
  switch (String(role || '').trim()) {
    case 'merchant':
      return 'is-merchant';
    case 'driver':
      return 'is-driver';
    case 'courier':
      return 'is-courier';
    case 'professional':
      return 'is-pro';
    default:
      return 'is-customer';
  }
}
