import React, { useEffect } from 'react';

interface ImageLightboxProps {
  src: string;
  alt?: string;
  onClose: () => void;
}

export function ImageLightbox({ src, alt = '', onClose }: ImageLightboxProps) {
  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose();
    };
    document.addEventListener('keydown', onKeyDown);
    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.removeEventListener('keydown', onKeyDown);
      document.body.style.overflow = prevOverflow;
    };
  }, [onClose]);

  return (
    <div className="adm-lightbox" onClick={onClose} role="dialog" aria-modal="true" aria-label="عرض الصورة">
      <button type="button" className="adm-lightbox-close" onClick={onClose} aria-label="إغلاق">
        ×
      </button>
      <div className="adm-lightbox-body" onClick={(e) => e.stopPropagation()}>
        <img src={src} alt={alt} className="adm-lightbox-img" />
        <div className="adm-lightbox-actions">
          <a href={src} target="_blank" rel="noreferrer" className="adm-btn adm-btn-secondary">
            فتح في تبويب جديد
          </a>
        </div>
      </div>
    </div>
  );
}

interface ClickableImageThumbProps {
  src: string;
  alt?: string;
  className?: string;
  buttonClassName?: string;
}

export function ClickableImageThumb({
  src,
  alt = '',
  className = 'adm-product-thumb',
  buttonClassName = 'adm-product-thumb-btn',
}: ClickableImageThumbProps) {
  const [open, setOpen] = React.useState(false);

  return (
    <>
      <button
        type="button"
        className={buttonClassName}
        onClick={() => setOpen(true)}
        title="عرض بالحجم الكامل"
        aria-label="عرض الصورة بالحجم الكامل"
      >
        <img src={src} alt={alt} className={className} loading="lazy" />
        <span className="adm-product-thumb-hint" aria-hidden>
          ⤢
        </span>
      </button>
      {open ? <ImageLightbox src={src} alt={alt} onClose={() => setOpen(false)} /> : null}
    </>
  );
}
