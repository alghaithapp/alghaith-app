import React from 'react';

interface Props {
  page: number;
  pageSize: number;
  total: number;
  onPageChange: (page: number) => void;
}

/** ترقيم صفحات موحّد لقوائم لوحة الأدمن: سابق / مؤشر / تالي. */
export function AdminPagination({ page, pageSize, total, onPageChange }: Props) {
  if (total <= pageSize) return null;
  const pages = Math.max(1, Math.ceil(total / pageSize));
  return (
    <div
      style={{
        display: 'flex',
        gap: 8,
        justifyContent: 'center',
        marginTop: 12,
        alignItems: 'center',
      }}
    >
      <button
        type="button"
        className="adm-btn"
        disabled={page <= 1}
        onClick={() => onPageChange(Math.max(1, page - 1))}
      >
        ‹ السابق
      </button>
      <span style={{ color: 'var(--adm-muted)', fontSize: 13 }}>
        صفحة {page} من {pages} · {total}
      </span>
      <button
        type="button"
        className="adm-btn"
        disabled={page * pageSize >= total}
        onClick={() => onPageChange(page + 1)}
      >
        التالي ›
      </button>
    </div>
  );
}
