import React from 'react';
import {
  MINUTE_OPTIONS,
  WORKING_HOURS_PRESETS,
  formatTime24,
  partsFromValue,
  workingHoursPreview,
  type TimeParts,
} from '../utils/workingHours';

interface WorkingHoursFieldProps {
  openTime: string;
  closeTime: string;
  onOpenTimeChange: (value: string) => void;
  onCloseTimeChange: (value: string) => void;
  label?: string;
}

function TimeSelectRow({
  title,
  value,
  isOpening,
  onChange,
}: {
  title: string;
  value: string;
  isOpening: boolean;
  onChange: (next: string) => void;
}) {
  const parts = partsFromValue(value, isOpening);

  const update = (patch: Partial<TimeParts>) => {
    onChange(formatTime24({ ...parts, ...patch }));
  };

  return (
    <div className="wh-time-row">
      <span className="wh-time-label">{title}</span>
      <div className="wh-time-selects">
        <select
          className="adm-select wh-select"
          value={parts.hour12}
          onChange={(e) => update({ hour12: Number(e.target.value) })}
          aria-label={`${title} — الساعة`}
        >
          {Array.from({ length: 12 }, (_, i) => i + 1).map((hour) => (
            <option key={hour} value={hour}>
              {hour}
            </option>
          ))}
        </select>
        <span className="wh-colon">:</span>
        <select
          className="adm-select wh-select"
          value={parts.minute}
          onChange={(e) => update({ minute: Number(e.target.value) })}
          aria-label={`${title} — الدقائق`}
        >
          {MINUTE_OPTIONS.map((minute) => (
            <option key={minute} value={minute}>
              {minute.toString().padStart(2, '0')}
            </option>
          ))}
        </select>
        <select
          className="adm-select wh-select wh-period"
          value={parts.period}
          onChange={(e) => update({ period: e.target.value as TimeParts['period'] })}
          aria-label={`${title} — صباحاً أو مساءً`}
        >
          <option value="am">ص</option>
          <option value="pm">م</option>
        </select>
      </div>
    </div>
  );
}

export function WorkingHoursField({
  openTime,
  closeTime,
  onOpenTimeChange,
  onCloseTimeChange,
  label = 'أوقات الدوام',
}: WorkingHoursFieldProps) {
  const activePreset = WORKING_HOURS_PRESETS.find(
    (preset) => preset.openTime === openTime && preset.closeTime === closeTime,
  )?.id;

  return (
    <div className="adm-field wh-field">
      <label className="adm-label">{label}</label>
      <div className="wh-presets">
        {WORKING_HOURS_PRESETS.map((preset) => (
          <button
            key={preset.id}
            type="button"
            className={`wh-preset${activePreset === preset.id ? ' active' : ''}`}
            onClick={() => {
              onOpenTimeChange(preset.openTime);
              onCloseTimeChange(preset.closeTime);
            }}
          >
            {preset.label}
          </button>
        ))}
      </div>
      <div className="wh-pickers">
        <TimeSelectRow title="من" value={openTime} isOpening onChange={onOpenTimeChange} />
        <TimeSelectRow title="إلى" value={closeTime} isOpening={false} onChange={onCloseTimeChange} />
      </div>
      <p className="wh-preview">الدوام: {workingHoursPreview(openTime, closeTime)}</p>
    </div>
  );
}
