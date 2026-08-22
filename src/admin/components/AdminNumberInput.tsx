import React, { useEffect, useState } from 'react';
import { toWesternDigits } from '../utils/formatNumbers';

type Props = Omit<React.InputHTMLAttributes<HTMLInputElement>, 'type' | 'onChange' | 'value'> & {
  value: number | string;
  onValueChange: (value: number) => void;
};

/** حقل رقمي يعرض دائماً أرقاماً إنجليزية 0-9 (يتجنب أرقام النظام العربي). */
export function AdminNumberInput({ value, onValueChange, className, ...rest }: Props) {
  const [text, setText] = useState(() => toWesternDigits(String(value ?? '')));

  useEffect(() => {
    setText(toWesternDigits(String(value ?? '')));
  }, [value]);

  return (
    <input
      {...rest}
      className={className || 'adm-input'}
      type="text"
      inputMode="decimal"
      lang="en"
      dir="ltr"
      autoComplete="off"
      value={text}
      onChange={(e) => {
        const western = toWesternDigits(e.target.value).replace(/[^\d.-]/g, '');
        setText(western);
        if (western === '' || western === '-' || western === '.' || western === '-.') return;
        const parsed = Number(western);
        if (Number.isFinite(parsed)) onValueChange(parsed);
      }}
      onBlur={() => {
        setText(toWesternDigits(String(value ?? '')));
      }}
    />
  );
}
