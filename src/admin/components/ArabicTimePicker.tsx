import React from 'react';
import {
  MINUTE_OPTIONS,
  formatTime24,
  partsFromValue,
  type TimeParts,
} from '../utils/workingHours';

type Props = {
  title: string;
  value: string;
  isOpening: boolean;
  onChange: (next: string) => void;
  disabled?: boolean;
};

function cycleHour(hour12: number, delta: number): number {
  const next = hour12 + delta;
  if (next > 12) return 1;
  if (next < 1) return 12;
  return next;
}

function cycleMinute(minute: number, delta: number): number {
  const index = MINUTE_OPTIONS.indexOf(
    MINUTE_OPTIONS.reduce((best, option) =>
      Math.abs(option - minute) < Math.abs(best - minute) ? option : best,
    ),
  );
  const nextIndex = (index + delta + MINUTE_OPTIONS.length) % MINUTE_OPTIONS.length;
  return MINUTE_OPTIONS[nextIndex];
}

export function ArabicTimePicker({
  title,
  value,
  isOpening,
  onChange,
  disabled,
}: Props) {
  const parts = partsFromValue(value, isOpening);

  const update = (patch: Partial<TimeParts>) => {
    onChange(formatTime24({ ...parts, ...patch }));
  };

  return (
    <div className={`atp${disabled ? ' atp-disabled' : ''}`}>
      <span className="atp-title">{title}</span>
      <div className="atp-controls">
        <div className="atp-stepper">
          <button
            type="button"
            className="atp-step"
            disabled={disabled}
            onClick={() => update({ hour12: cycleHour(parts.hour12, 1) })}
            aria-label={`${title} — زيادة الساعة`}
          >
            +
          </button>
          <span className="atp-value">{parts.hour12}</span>
          <button
            type="button"
            className="atp-step"
            disabled={disabled}
            onClick={() => update({ hour12: cycleHour(parts.hour12, -1) })}
            aria-label={`${title} — إنقاص الساعة`}
          >
            −
          </button>
        </div>
        <span className="atp-colon">:</span>
        <div className="atp-stepper">
          <button
            type="button"
            className="atp-step"
            disabled={disabled}
            onClick={() => update({ minute: cycleMinute(parts.minute, 1) })}
            aria-label={`${title} — زيادة الدقائق`}
          >
            +
          </button>
          <span className="atp-value">{parts.minute.toString().padStart(2, '0')}</span>
          <button
            type="button"
            className="atp-step"
            disabled={disabled}
            onClick={() => update({ minute: cycleMinute(parts.minute, -1) })}
            aria-label={`${title} — إنقاص الدقائق`}
          >
            −
          </button>
        </div>
        <div className="atp-period">
          <button
            type="button"
            className={`atp-period-btn${parts.period === 'am' ? ' active' : ''}`}
            disabled={disabled}
            onClick={() => update({ period: 'am' })}
          >
            صباحاً
          </button>
          <button
            type="button"
            className={`atp-period-btn${parts.period === 'pm' ? ' active' : ''}`}
            disabled={disabled}
            onClick={() => update({ period: 'pm' })}
          >
            مساءً
          </button>
        </div>
      </div>
      <div className="atp-minutes">
        {MINUTE_OPTIONS.map((minute) => (
          <button
            key={minute}
            type="button"
            className={`atp-chip${parts.minute === minute ? ' active' : ''}`}
            disabled={disabled}
            onClick={() => update({ minute })}
          >
            :{minute.toString().padStart(2, '0')}
          </button>
        ))}
      </div>
    </div>
  );
}
