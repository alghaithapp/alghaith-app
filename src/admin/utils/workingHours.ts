export type TimePeriod = 'am' | 'pm';

export interface TimeParts {
  hour12: number;
  minute: number;
  period: TimePeriod;
}

const MINUTE_OPTIONS = [0, 15, 30, 45] as const;

export const WORKING_HOURS_PRESETS = [
  { id: 'morning_evening', label: '8 ص – 6 م', openTime: '08:00', closeTime: '18:00' },
  { id: 'extended', label: '9 ص – 10 م', openTime: '09:00', closeTime: '22:00' },
  { id: 'night', label: '4 م – 12 م', openTime: '16:00', closeTime: '00:00' },
  { id: 'all_day', label: '24 ساعة', openTime: '00:00', closeTime: '00:00' },
  { id: 'unset', label: 'بدون تحديد', openTime: '', closeTime: '' },
] as const;

export function parseTime24(value: string): TimeParts | null {
  const match = /^(\d{1,2}):(\d{2})$/.exec(String(value || '').trim());
  if (!match) return null;
  const hour24 = Number.parseInt(match[1], 10);
  const minute = Number.parseInt(match[2], 10);
  if (hour24 < 0 || hour24 > 23 || minute < 0 || minute > 59) return null;
  const period: TimePeriod = hour24 < 12 ? 'am' : 'pm';
  const hour12 = hour24 % 12 === 0 ? 12 : hour24 % 12;
  return { hour12, minute: snapMinute(minute), period };
}

export function snapMinute(minute: number): number {
  return MINUTE_OPTIONS.reduce((best, option) =>
    Math.abs(option - minute) < Math.abs(best - minute) ? option : best,
  );
}

export function formatTime24(parts: TimeParts): string {
  let hour24 = parts.hour12 % 12;
  if (parts.period === 'pm') hour24 += 12;
  if (parts.period === 'am' && parts.hour12 === 12) hour24 = 0;
  return `${hour24.toString().padStart(2, '0')}:${parts.minute.toString().padStart(2, '0')}`;
}

export function formatArabic12h(value: string): string {
  const parts = parseTime24(value);
  if (!parts) return '';
  const period = parts.period === 'am' ? 'ص' : 'م';
  return `${parts.hour12}:${parts.minute.toString().padStart(2, '0')} ${period}`;
}

export function workingHoursPreview(openTime: string, closeTime: string): string {
  if (!openTime && !closeTime) return 'بدون تحديد';
  if (openTime && closeTime && openTime === closeTime) return '24 ساعة';
  const open = formatArabic12h(openTime);
  const close = formatArabic12h(closeTime);
  if (!open && !close) return 'بدون تحديد';
  if (!open) return `حتى ${close}`;
  if (!close) return `من ${open}`;
  return `${open} — ${close}`;
}

export function defaultTimeParts(isOpening: boolean): TimeParts {
  return isOpening
    ? { hour12: 8, minute: 0, period: 'am' }
    : { hour12: 6, minute: 0, period: 'pm' };
}

export function partsFromValue(value: string, isOpening: boolean): TimeParts {
  return parseTime24(value) ?? defaultTimeParts(isOpening);
}

export { MINUTE_OPTIONS };
