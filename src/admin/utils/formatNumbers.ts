const numberFormatter = new Intl.NumberFormat('en-US');

/** أرقام إنجليزية (1234) في واجهة الأدمن */
export function formatAdminNumber(value: number | null | undefined): string {
  const n = Number(value ?? 0);
  if (!Number.isFinite(n)) return '0';
  return numberFormatter.format(n);
}

export function formatAdminMoney(value: number | null | undefined): string {
  return `${formatAdminNumber(value)} د.ع`;
}

export function formatAdminDateTime(value?: string | null): string {
  if (!value) return '—';
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '—';
  // توقيت بغداد دائماً — عرض ثابت يسهل المقارنة في التشغيل.
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Asia/Baghdad',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).formatToParts(date);
  const get = (type: Intl.DateTimeFormatPartTypes) =>
    parts.find((p) => p.type === type)?.value || '';
  return `${get('year')}/${get('month')}/${get('day')} · ${get('hour')}:${get('minute')}`;
}

export function formatAdminShortDateTime(value?: string | null): string {
  if (!value) return '';
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '';
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Asia/Baghdad',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).formatToParts(date);
  const get = (type: Intl.DateTimeFormatPartTypes) =>
    parts.find((p) => p.type === type)?.value || '';
  return `${get('day')}/${get('month')} · ${get('hour')}:${get('minute')}`;
}
