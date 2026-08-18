import React from 'react';
import { ArabicTimePicker } from './ArabicTimePicker';
import {
  WORKING_HOURS_PRESETS,
  workingHoursPreview,
} from '../utils/workingHours';

interface WorkingHoursFieldProps {
  openTime: string;
  closeTime: string;
  onOpenTimeChange: (value: string) => void;
  onCloseTimeChange: (value: string) => void;
  label?: string;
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
      <div className="dwh-range">
        <ArabicTimePicker title="من" value={openTime} isOpening onChange={onOpenTimeChange} />
        <ArabicTimePicker
          title="إلى"
          value={closeTime}
          isOpening={false}
          onChange={onCloseTimeChange}
        />
      </div>
      <p className="wh-preview">الدوام: {workingHoursPreview(openTime, closeTime)}</p>
    </div>
  );
}
