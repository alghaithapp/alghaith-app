/** أدوار التواصل عبر واتساب من لوحة الإدارة */
export type WhatsAppContactRole =
  | 'customer'
  | 'merchant'
  | 'restaurant'
  | 'professional'
  | 'courier'
  | 'driver'
  | 'doctor'
  | 'pharmacy'
  | 'generic';

/** سطر التعريف الإلزامي في كل رسالة واتساب من لوحة الإدارة */
export const ADMIN_WHATSAPP_ATTRIBUTION = 'إدارة تطبيق الغيث';

/**
 * يحوّل رقم الهاتف العراقي (أو الدولي) إلى أرقام فقط بصيغة دولية لـ wa.me.
 * أمثلة: 0774… → 964774… ، +964774… → 964774…
 */
export function normalizeWhatsAppPhone(raw?: string | null): string | null {
  if (!raw) return null;
  let digits = String(raw).trim().replace(/[^\d]/g, '');
  if (!digits) return null;

  if (digits.startsWith('00')) {
    digits = digits.slice(2);
  }

  // رقم عراقي محلي يبدأ بـ 0
  if (digits.startsWith('0') && digits.length >= 10) {
    digits = `964${digits.slice(1)}`;
  }

  // رقم عراقي بدون صفر الدولة (7xxxxxxxxx)
  if (digits.length === 10 && digits.startsWith('7')) {
    digits = `964${digits}`;
  }

  // الحد الأدنى المعقول لرقم واتساب دولي
  if (digits.length < 10 || digits.length > 15) return null;
  return digits;
}

/** أول رقم صالح من عدة حقول (واتساب مخصّص ← هاتف تواصل ← هاتف الحساب) */
export function pickWhatsAppPhone(
  ...candidates: Array<string | null | undefined>
): string | null {
  for (const candidate of candidates) {
    const normalized = normalizeWhatsAppPhone(candidate);
    if (normalized) return normalized;
  }
  return null;
}

const ROLE_GREETINGS: Record<WhatsAppContactRole, string> = {
  customer: 'السلام عليكم، بخصوص حسابكم.',
  merchant: 'السلام عليكم، بخصوص متجركم.',
  restaurant: 'السلام عليكم، بخصوص مطعمكم.',
  professional: 'السلام عليكم، بخصوص حسابكم المهني.',
  courier: 'السلام عليكم، بخصوص حساب المندوب.',
  driver: 'السلام عليكم، بخصوص حساب السائق.',
  doctor: 'السلام عليكم، بخصوص عيادة/حساب الطبيب.',
  pharmacy: 'السلام عليكم، بخصوص الصيدلية.',
  generic: 'السلام عليكم.',
};

/** يضمن ظهور تعريف الإدارة في أي رسالة واتساب قبل إرسالها. */
export function ensureAdminWhatsAppAttribution(message?: string | null): string {
  const text = String(message || '').trim();
  if (!text) return ADMIN_WHATSAPP_ATTRIBUTION;
  if (text.includes('إدارة تطبيق الغيث')) {
    return text;
  }
  return `${ADMIN_WHATSAPP_ATTRIBUTION}\n\n${text}`;
}

export function defaultWhatsAppMessage(
  role: WhatsAppContactRole = 'generic',
  displayName?: string | null,
): string {
  const base = ROLE_GREETINGS[role] || ROLE_GREETINGS.generic;
  const name = (displayName || '').trim();
  const body = name ? `${base}\nالاسم: ${name}` : base;
  return ensureAdminWhatsAppAttribution(body);
}

export function buildWhatsAppUrl(
  phone?: string | null,
  message?: string | null,
): string | null {
  const digits = normalizeWhatsAppPhone(phone);
  if (!digits) return null;
  const url = `https://wa.me/${digits}`;
  if (message === null) return url;
  const text = ensureAdminWhatsAppAttribution(message);
  return `${url}?text=${encodeURIComponent(text)}`;
}

export function merchantWhatsAppRole(primaryServiceId?: string | null): WhatsAppContactRole {
  switch (primaryServiceId) {
    case 'restaurant':
      return 'restaurant';
    case 'professionals':
      return 'professional';
    case 'beauty':
      return 'doctor';
    default:
      return 'merchant';
  }
}

export function accountKindWhatsAppRole(kind?: string | null): WhatsAppContactRole {
  switch (kind) {
    case 'customer':
      return 'customer';
    case 'merchant':
      return 'merchant';
    case 'courier':
      return 'courier';
    case 'driver':
      return 'driver';
    default:
      return 'generic';
  }
}
