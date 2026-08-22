/** تحويل الأرقام العربية/الفارسية إلى إنجليزية 0-9 */
export function toWesternDigits(input: string): string {
  return String(input || '')
    .replace(/[٠-٩]/g, (d) => String('٠١٢٣٤٥٦٧٨٩'.indexOf(d)))
    .replace(/[۰-۹]/g, (d) => String('۰۱۲۳۴۵۶۷۸۹'.indexOf(d)));
}

const numberFormatter = new Intl.NumberFormat('en-US', {
  numberingSystem: 'latn',
});

/** أرقام إنجليزية (1234) في واجهة الأدمن */
export function formatAdminNumber(value: number | null | undefined): string {
  const n = Number(value ?? 0);
  if (!Number.isFinite(n)) return '0';
  return toWesternDigits(numberFormatter.format(n));
}

export function formatAdminMoney(value: number | null | undefined): string {
  return `${formatAdminNumber(value)} د.ع`;
}

const dateOpts: Intl.DateTimeFormatOptions = {
  timeZone: 'Asia/Baghdad',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
  hour12: false,
  numberingSystem: 'latn',
};

export function formatAdminDateTime(value?: string | null): string {
  if (!value) return '—';
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '—';
  const parts = new Intl.DateTimeFormat('en-GB', dateOpts).formatToParts(date);
  const get = (type: Intl.DateTimeFormatPartTypes) =>
    parts.find((p) => p.type === type)?.value || '';
  return toWesternDigits(
    `${get('year')}/${get('month')}/${get('day')} · ${get('hour')}:${get('minute')}`,
  );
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
    numberingSystem: 'latn',
  }).formatToParts(date);
  const get = (type: Intl.DateTimeFormatPartTypes) =>
    parts.find((p) => p.type === type)?.value || '';
  return toWesternDigits(`${get('day')}/${get('month')} · ${get('hour')}:${get('minute')}`);
}
