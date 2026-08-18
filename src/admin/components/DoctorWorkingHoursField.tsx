import React from 'react';
import { ArabicTimePicker } from './ArabicTimePicker';
import {
  DOCTOR_SHIFT_DEFAULTS,
  doctorShiftsPreview,
  type DoctorShiftHours,
} from '../utils/workingHours';

type Props = {
  value: DoctorShiftHours;
  onChange: (next: DoctorShiftHours) => void;
  label?: string;
};

type PresetId = 'morning_only' | 'evening_only' | 'both';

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
    const morningOpenTime = value.morningOpenTime || DOCTOR_SHIFT_DEFAULTS.morningOpen;
    const morningCloseTime = value.morningCloseTime || DOCTOR_SHIFT_DEFAULTS.morningClose;
    const eveningOpenTime = value.eveningOpenTime || DOCTOR_SHIFT_DEFAULTS.eveningOpen;
    const eveningCloseTime = value.eveningCloseTime || DOCTOR_SHIFT_DEFAULTS.eveningClose;
    if (id === 'morning_only') {
      onChange({
        morningEnabled: true,
        morningOpenTime,
        morningCloseTime,
        eveningEnabled: false,
        eveningOpenTime,
        eveningCloseTime,
      });
      return;
    }
    if (id === 'evening_only') {
      onChange({
        morningEnabled: false,
        morningOpenTime,
        morningCloseTime,
        eveningEnabled: true,
        eveningOpenTime,
        eveningCloseTime,
      });
      return;
    }
    onChange({
      morningEnabled: true,
      morningOpenTime,
      morningCloseTime,
      eveningEnabled: true,
      eveningOpenTime,
      eveningCloseTime,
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
          الفترتان
        </button>
      </div>

      <div className={`dwh-card${value.morningEnabled ? '' : ' dwh-card-off'}`}>
        <button
          type="button"
          className={`dwh-switch${value.morningEnabled ? ' active' : ''}`}
          onClick={() =>
            onChange({
              ...value,
              morningEnabled: !value.morningEnabled,
              morningOpenTime: value.morningOpenTime || DOCTOR_SHIFT_DEFAULTS.morningOpen,
              morningCloseTime: value.morningCloseTime || DOCTOR_SHIFT_DEFAULTS.morningClose,
            })
          }
        >
          الفترة الصباحية
        </button>
        <div className="dwh-range">
          <ArabicTimePicker
            title="من"
            value={value.morningOpenTime || DOCTOR_SHIFT_DEFAULTS.morningOpen}
            isOpening
            disabled={!value.morningEnabled}
            onChange={(next) => onChange({ ...value, morningOpenTime: next })}
          />
          <ArabicTimePicker
            title="إلى"
            value={value.morningCloseTime || DOCTOR_SHIFT_DEFAULTS.morningClose}
            isOpening={false}
            disabled={!value.morningEnabled}
            onChange={(next) => onChange({ ...value, morningCloseTime: next })}
          />
        </div>
      </div>

      <div className={`dwh-card${value.eveningEnabled ? '' : ' dwh-card-off'}`}>
        <button
          type="button"
          className={`dwh-switch${value.eveningEnabled ? ' active' : ''}`}
          onClick={() =>
            onChange({
              ...value,
              eveningEnabled: !value.eveningEnabled,
              eveningOpenTime: value.eveningOpenTime || DOCTOR_SHIFT_DEFAULTS.eveningOpen,
              eveningCloseTime: value.eveningCloseTime || DOCTOR_SHIFT_DEFAULTS.eveningClose,
            })
          }
        >
          الفترة المسائية
        </button>
        <div className="dwh-range">
          <ArabicTimePicker
            title="من"
            value={value.eveningOpenTime || DOCTOR_SHIFT_DEFAULTS.eveningOpen}
            isOpening
            disabled={!value.eveningEnabled}
            onChange={(next) => onChange({ ...value, eveningOpenTime: next })}
          />
          <ArabicTimePicker
            title="إلى"
            value={value.eveningCloseTime || DOCTOR_SHIFT_DEFAULTS.eveningClose}
            isOpening={false}
            disabled={!value.eveningEnabled}
            onChange={(next) => onChange({ ...value, eveningCloseTime: next })}
          />
        </div>
      </div>

      <p className="wh-preview">سيظهر للزبون: {doctorShiftsPreview(value)}</p>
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
