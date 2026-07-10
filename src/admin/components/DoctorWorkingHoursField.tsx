import React from 'react';
import {
  DOCTOR_SHIFT_DEFAULTS,
  MINUTE_OPTIONS,
  doctorShiftsPreview,
  formatTime24,
  partsFromValue,
  type DoctorShiftHours,
  type TimeParts,
} from '../utils/workingHours';

type Props = {
  value: DoctorShiftHours;
  onChange: (next: DoctorShiftHours) => void;
  label?: string;
};

type PresetId = 'morning_only' | 'evening_only' | 'both';

function TimeSelectRow({
  title,
  value,
  isOpening,
  onChange,
  disabled,
}: {
  title: string;
  value: string;
  isOpening: boolean;
  onChange: (next: string) => void;
  disabled?: boolean;
}) {
  const parts = partsFromValue(value, isOpening);

  const update = (patch: Partial<TimeParts>) => {
    onChange(formatTime24({ ...parts, ...patch }));
  };

  return (
    <div className={`wh-time-row${disabled ? ' wh-time-row-disabled' : ''}`}>
      <span className="wh-time-label">{title}</span>
      <div className="wh-time-selects">
        <select
          className="adm-select wh-select"
          value={parts.hour12}
          disabled={disabled}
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
          disabled={disabled}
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
          disabled={disabled}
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

function activePreset(value: DoctorShiftHours): PresetId | null {
  if (value.morningEnabled && !value.eveningEnabled) return 'morning_only';
  if (!value.morningEnabled && value.eveningEnabled) return 'evening_only';
  if (value.morningEnabled && value.eveningEnabled) return 'both';
  return null;
}

export function DoctorWorkingHoursField({
  value,
  onChange,
  label = 'أوقات الدوام',
}: Props) {
  const preset = activePreset(value);

  const applyPreset = (id: PresetId) => {
    if (id === 'morning_only') {
      onChange({
        morningEnabled: true,
        morningOpenTime: value.morningOpenTime || DOCTOR_SHIFT_DEFAULTS.morningOpen,
        morningCloseTime: value.morningCloseTime || DOCTOR_SHIFT_DEFAULTS.morningClose,
        eveningEnabled: false,
        eveningOpenTime: value.eveningOpenTime || DOCTOR_SHIFT_DEFAULTS.eveningOpen,
        eveningCloseTime: value.eveningCloseTime || DOCTOR_SHIFT_DEFAULTS.eveningClose,
      });
      return;
    }
    if (id === 'evening_only') {
      onChange({
        morningEnabled: false,
        morningOpenTime: value.morningOpenTime || DOCTOR_SHIFT_DEFAULTS.morningOpen,
        morningCloseTime: value.morningCloseTime || DOCTOR_SHIFT_DEFAULTS.morningClose,
        eveningEnabled: true,
        eveningOpenTime: value.eveningOpenTime || DOCTOR_SHIFT_DEFAULTS.eveningOpen,
        eveningCloseTime: value.eveningCloseTime || DOCTOR_SHIFT_DEFAULTS.eveningClose,
      });
      return;
    }
    onChange({
      morningEnabled: true,
      morningOpenTime: value.morningOpenTime || DOCTOR_SHIFT_DEFAULTS.morningOpen,
      morningCloseTime: value.morningCloseTime || DOCTOR_SHIFT_DEFAULTS.morningClose,
      eveningEnabled: true,
      eveningOpenTime: value.eveningOpenTime || DOCTOR_SHIFT_DEFAULTS.eveningOpen,
      eveningCloseTime: value.eveningCloseTime || DOCTOR_SHIFT_DEFAULTS.eveningClose,
    });
  };

  return (
    <div className="adm-field wh-field">
      <label className="adm-label">{label}</label>
      <div className="wh-presets">
        <button
          type="button"
          className={`wh-preset${preset === 'morning_only' ? ' active' : ''}`}
          onClick={() => applyPreset('morning_only')}
        >
          صباحاً فقط
        </button>
        <button
          type="button"
          className={`wh-preset${preset === 'evening_only' ? ' active' : ''}`}
          onClick={() => applyPreset('evening_only')}
        >
          مساءً فقط
        </button>
        <button
          type="button"
          className={`wh-preset${preset === 'both' ? ' active' : ''}`}
          onClick={() => applyPreset('both')}
        >
          صباحاً ومساءً
        </button>
      </div>

      <div className="wh-pickers dwh-shift">
        <label className="dwh-shift-toggle">
          <input
            type="checkbox"
            checked={value.morningEnabled}
            onChange={(e) =>
              onChange({
                ...value,
                morningEnabled: e.target.checked,
                morningOpenTime: value.morningOpenTime || DOCTOR_SHIFT_DEFAULTS.morningOpen,
                morningCloseTime: value.morningCloseTime || DOCTOR_SHIFT_DEFAULTS.morningClose,
              })
            }
          />
          <span>فترة صباحية</span>
        </label>
        <TimeSelectRow
          title="من"
          value={value.morningOpenTime || DOCTOR_SHIFT_DEFAULTS.morningOpen}
          isOpening
          disabled={!value.morningEnabled}
          onChange={(next) => onChange({ ...value, morningOpenTime: next })}
        />
        <TimeSelectRow
          title="إلى"
          value={value.morningCloseTime || DOCTOR_SHIFT_DEFAULTS.morningClose}
          isOpening={false}
          disabled={!value.morningEnabled}
          onChange={(next) => onChange({ ...value, morningCloseTime: next })}
        />
      </div>

      <div className="wh-pickers dwh-shift" style={{ marginTop: 10 }}>
        <label className="dwh-shift-toggle">
          <input
            type="checkbox"
            checked={value.eveningEnabled}
            onChange={(e) =>
              onChange({
                ...value,
                eveningEnabled: e.target.checked,
                eveningOpenTime: value.eveningOpenTime || DOCTOR_SHIFT_DEFAULTS.eveningOpen,
                eveningCloseTime: value.eveningCloseTime || DOCTOR_SHIFT_DEFAULTS.eveningClose,
              })
            }
          />
          <span>فترة مسائية</span>
        </label>
        <TimeSelectRow
          title="من"
          value={value.eveningOpenTime || DOCTOR_SHIFT_DEFAULTS.eveningOpen}
          isOpening
          disabled={!value.eveningEnabled}
          onChange={(next) => onChange({ ...value, eveningOpenTime: next })}
        />
        <TimeSelectRow
          title="إلى"
          value={value.eveningCloseTime || DOCTOR_SHIFT_DEFAULTS.eveningClose}
          isOpening={false}
          disabled={!value.eveningEnabled}
          onChange={(next) => onChange({ ...value, eveningCloseTime: next })}
        />
      </div>

      <p className="wh-preview">الدوام: {doctorShiftsPreview(value)}</p>
    </div>
  );
}

export function defaultDoctorShiftHours(): DoctorShiftHours {
  return {
    morningEnabled: true,
    morningOpenTime: DOCTOR_SHIFT_DEFAULTS.morningOpen,
    morningCloseTime: DOCTOR_SHIFT_DEFAULTS.morningClose,
    eveningEnabled: true,
    eveningOpenTime: DOCTOR_SHIFT_DEFAULTS.eveningOpen,
    eveningCloseTime: DOCTOR_SHIFT_DEFAULTS.eveningClose,
  };
}
