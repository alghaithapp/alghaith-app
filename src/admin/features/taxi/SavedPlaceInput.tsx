import React, { useMemo, useRef, useState } from 'react';
import type { TaxiSavedPlace } from '../../../admin-types';

type Props = {
  label: string;
  value: string;
  places: TaxiSavedPlace[];
  loading: boolean;
  loadError: string;
  placeholder: string;
  onFocus: () => void;
  onSelect: (place: TaxiSavedPlace) => void;
};

const MAX_RESULTS = 12;

/** توحيد الكتابة العربية حتى لا تمنع الهمزات والتاء المربوطة إيجاد المكان. */
function normalizeArabic(text: string) {
  return text
    .toLowerCase()
    .replace(/[ً-ٰٟـ]/g, '')
    .replace(/[أإآٱ]/g, 'ا')
    .replace(/ى/g, 'ي')
    .replace(/ة/g, 'ه')
    .replace(/ؤ/g, 'و')
    .replace(/ئ/g, 'ي')
    .replace(/[٠-٩]/g, (digit) => String(digit.charCodeAt(0) - 0x0660))
    .replace(/\s+/g, ' ')
    .trim();
}

function rankPlaces(places: TaxiSavedPlace[], query: string) {
  const needle = normalizeArabic(query);
  if (!needle) return places.filter((place) => place.quickPick).slice(0, MAX_RESULTS);
  const words = needle.split(' ');
  return places
    .map((place) => {
      const name = normalizeArabic(place.name);
      const text = `${name} ${normalizeArabic(place.subtitle || '')}`;
      if (!words.every((word) => text.includes(word))) return null;
      const score = name === needle ? 0 : name.startsWith(needle) ? 1 : name.includes(needle) ? 2 : 3;
      return { place, score };
    })
    .filter((item): item is { place: TaxiSavedPlace; score: number } => item !== null)
    .sort((a, b) => a.score - b.score || a.place.name.localeCompare(b.place.name, 'ar'))
    .slice(0, MAX_RESULTS)
    .map((item) => item.place);
}

/** حقل كتابة يبحث في الأماكن المحفوظة. النص وحده لا يغيّر النقطة — يجب اختيار مكان. */
export function SavedPlaceInput({
  label,
  value,
  places,
  loading,
  loadError,
  placeholder,
  onFocus,
  onSelect,
}: Props) {
  const inputRef = useRef<HTMLInputElement>(null);
  const [draft, setDraft] = useState<string | null>(null);
  const [active, setActive] = useState(0);
  const open = draft !== null;
  const results = useMemo(() => rankPlaces(places, draft || ''), [places, draft]);

  function select(place: TaxiSavedPlace) {
    onSelect(place);
    setDraft(null);
    inputRef.current?.blur();
  }

  function handleKeyDown(event: React.KeyboardEvent<HTMLInputElement>) {
    if (!open) return;
    if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault();
      const step = event.key === 'ArrowDown' ? 1 : -1;
      setActive((index) => Math.min(Math.max(index + step, 0), Math.max(results.length - 1, 0)));
    } else if (event.key === 'Enter') {
      event.preventDefault();
      if (results[active]) select(results[active]);
    } else if (event.key === 'Escape') {
      inputRef.current?.blur();
    }
  }

  const message = loading
    ? 'جاري تحميل الأماكن المحفوظة…'
    : loadError
      ? loadError
      : draft?.trim()
        ? 'لا يوجد مكان محفوظ بهذا الاسم — حدّده على الخريطة.'
        : 'اكتب اسم المكان للبحث.';

  return (
    <div style={{ position: 'relative', gridColumn: '1 / -1' }}>
      <label style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
        <span style={{ fontSize: 12, fontWeight: 700 }}>{label}</span>
        <input
          ref={inputRef}
          className="adm-input"
          role="combobox"
          aria-expanded={open}
          autoComplete="off"
          value={draft ?? value}
          placeholder={value || placeholder}
          onFocus={() => {
            onFocus();
            setActive(0);
            setDraft('');
          }}
          onChange={(e) => {
            setActive(0);
            setDraft(e.target.value);
          }}
          onBlur={() => setDraft(null)}
          onKeyDown={handleKeyDown}
        />
      </label>
      {open ? (
        <div className="adm-place-suggest" role="listbox" onMouseDown={(e) => e.preventDefault()}>
          {results.map((place, index) => (
            <button
              key={place.id}
              type="button"
              role="option"
              aria-selected={index === active}
              className={index === active ? 'is-active' : undefined}
              onClick={() => select(place)}
            >
              <strong>{place.name}</strong>
              {place.subtitle ? <span>{place.subtitle}</span> : null}
            </button>
          ))}
          {results.length === 0 ? <p>{message}</p> : null}
        </div>
      ) : null}
    </div>
  );
}
