import React, { useRef, useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { LoaderCircle, RefreshCw, Upload, X } from 'lucide-react';
import {
  saveOperatorDocuments,
  uploadOperatorDocumentImage,
} from '../../../admin-api';
import type {
  CourierSummary,
  DriverSummary,
  OperatorDocumentKey,
} from '../../../admin-types';
import { ClickableImageThumb } from '../../components/ImageLightbox';
import { useAdminToken } from '../../context/AuthContext';
import { operatorDocumentItems, type OperatorKind } from './operatorUtils';

type Props = {
  kind: OperatorKind;
  row: DriverSummary | CourierSummary;
  canEdit: boolean;
};

const MAX_SIZE = 5 * 1024 * 1024;

export function OperatorDocumentsPanel({ kind, row, canEdit }: Props) {
  const token = useAdminToken();
  const qc = useQueryClient();
  const inputs = useRef<Record<string, HTMLInputElement | null>>({});
  const [busyKey, setBusyKey] = useState<OperatorDocumentKey | 'remove' | null>(
    null,
  );
  const [error, setError] = useState('');

  const items = operatorDocumentItems(kind, row);
  const queryKey = kind === 'driver' ? 'drivers' : 'couriers';
  const refresh = () => qc.invalidateQueries({ queryKey: [queryKey] });

  const save = async (documents: Partial<Record<OperatorDocumentKey, string>>) => {
    await saveOperatorDocuments(token, {
      phone: row.phone,
      kind,
      documents,
    });
    await refresh();
  };

  const handleFile = async (key: OperatorDocumentKey, file: File) => {
    if (file.size > MAX_SIZE) {
      setError('الحد الأقصى لحجم الصورة 5 ميغابايت');
      return;
    }
    setBusyKey(key);
    setError('');
    try {
      const url = await uploadOperatorDocumentImage(token, file, kind, row.phone);
      await save({ [key]: url });
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'فشل رفع المستند');
    } finally {
      setBusyKey(null);
    }
  };

  const remove = async (key: OperatorDocumentKey, label: string) => {
    if (!window.confirm(`حذف مستند "${label}"؟`)) return;
    setBusyKey('remove');
    setError('');
    try {
      await save({ [key]: '' });
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : 'فشل حذف المستند');
    } finally {
      setBusyKey(null);
    }
  };

  return (
    <div>
      <div className="adm-media-grid">
        {items.map((item) => (
          <figure key={item.key} className="adm-media-card">
            {item.url ? (
              <ClickableImageThumb
                src={item.url}
                alt={item.label}
                className="adm-media-preview"
                buttonClassName="adm-media-open-btn"
              />
            ) : (
              <div
                className="adm-media-preview"
                style={{
                  display: 'flex',
                  alignItems: 'center',
                  justifyContent: 'center',
                  color: 'var(--adm-muted)',
                  border: '1px dashed var(--adm-border)',
                  borderRadius: 8,
                  minHeight: 120,
                }}
              >
                لا صورة
              </div>
            )}
            <figcaption>{item.label}</figcaption>
            {canEdit ? (
              <div style={{ display: 'flex', gap: 6, marginTop: 6 }}>
                <input
                  ref={(el) => {
                    inputs.current[item.key] = el;
                  }}
                  type="file"
                  accept="image/*"
                  hidden
                  onChange={(e) => {
                    const file = e.target.files?.[0];
                    if (file) void handleFile(item.key, file);
                    e.target.value = '';
                  }}
                />
                <button
                  type="button"
                  className="adm-btn adm-btn-xs adm-btn-secondary"
                  disabled={busyKey !== null}
                  onClick={() => inputs.current[item.key]?.click()}
                >
                  {busyKey === item.key ? (
                    <LoaderCircle size={11} className="spin" />
                  ) : item.url ? (
                    <RefreshCw size={11} />
                  ) : (
                    <Upload size={11} />
                  )}
                  {item.url ? ' استبدال' : ' رفع'}
                </button>
                {item.url ? (
                  <button
                    type="button"
                    className="adm-btn adm-btn-xs adm-btn-danger"
                    disabled={busyKey !== null}
                    onClick={() => void remove(item.key, item.label)}
                  >
                    <X size={11} /> حذف
                  </button>
                ) : null}
              </div>
            ) : null}
          </figure>
        ))}
      </div>
      {items.every((item) => !item.url) && !canEdit ? (
        <p style={{ margin: '8px 0 0', color: 'var(--adm-muted)' }}>
          لا توجد صور مرفوعة.
        </p>
      ) : null}
      {error ? (
        <p className="adm-error" style={{ marginTop: 10 }}>
          {error}
        </p>
      ) : null}
    </div>
  );
}
