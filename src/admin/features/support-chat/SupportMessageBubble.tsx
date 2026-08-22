import React, { useState } from 'react';
import { ImageIcon, Mic, Phone, Smile, X } from 'lucide-react';
import type { SupportChatMessage } from '../../../admin-api';
import { formatAdminShortDateTime } from '../../utils/formatNumbers';
import { isCustomerMessage, messageTypeLabel, SUPPORT_AGENT_NAME } from './supportChatUtils';

function parseVoiceContent(content: string) {
  const trimmed = content.trim();
  if (!trimmed) return { url: '', duration: '' };
  try {
    const parsed = JSON.parse(trimmed) as { url?: string; duration?: string | number };
    return {
      url: String(parsed.url || '').trim(),
      duration: parsed.duration != null ? String(parsed.duration) : '',
    };
  } catch {
    return { url: trimmed.startsWith('http') ? trimmed : '', duration: '' };
  }
}

function parseCallContent(content: string) {
  const trimmed = content.trim();
  if (!trimmed) return 'مكالمة';
  try {
    const parsed = JSON.parse(trimmed) as { status?: string; duration?: string | number };
    const status = String(parsed.status || '').trim();
    const duration = parsed.duration != null ? String(parsed.duration) : '';
    if (status && duration) return `${status} · ${duration} ث`;
    return status || duration || 'مكالمة';
  } catch {
    return trimmed.length > 80 ? 'مكالمة' : trimmed;
  }
}

export function SupportMessageBubble({ msg }: { msg: SupportChatMessage }) {
  const [lightbox, setLightbox] = useState<string | null>(null);
  const fromCustomer = isCustomerMessage(msg);
  const deleted = Boolean(msg.deleted_at);
  const type = String(msg.message_type || 'text').trim();
  const label = fromCustomer ? 'العميل' : SUPPORT_AGENT_NAME;
  const readHint = fromCustomer && msg.read_at ? ' · مقروءة' : '';

  let body: React.ReactNode = msg.content;

  if (deleted) {
    body = <span className="adm-support-msg-deleted">تم حذف هذه الرسالة</span>;
  } else if (type === 'image') {
    body = (
      <button
        type="button"
        className="adm-support-msg-image-btn"
        onClick={() => setLightbox(msg.content)}
      >
        <img src={msg.content} alt="صورة من المحادثة" className="adm-support-msg-image" loading="lazy" />
      </button>
    );
  } else if (type === 'voice') {
    const voice = parseVoiceContent(msg.content);
    body = (
      <div className="adm-support-msg-media">
        <Mic size={16} />
        <span>رسالة صوتية{voice.duration ? ` · ${voice.duration} ث` : ''}</span>
        {voice.url ? (
          <a href={voice.url} target="_blank" rel="noreferrer" className="adm-support-msg-link">
            تشغيل
          </a>
        ) : null}
      </div>
    );
  } else if (type === 'sticker') {
    body = (
      <div className="adm-support-msg-sticker">
        <Smile size={14} />
        <span>{msg.content || 'ملصق'}</span>
      </div>
    );
  } else if (type === 'call') {
    body = (
      <div className="adm-support-msg-media">
        <Phone size={16} />
        <span>{parseCallContent(msg.content)}</span>
      </div>
    );
  } else if (type !== 'text') {
    body = (
      <div className="adm-support-msg-media">
        <ImageIcon size={16} />
        <span>{messageTypeLabel(type)}</span>
        {msg.content ? <span className="adm-support-msg-fallback">{msg.content}</span> : null}
      </div>
    );
  }

  return (
    <>
      <article className={`adm-support-msg${fromCustomer ? ' is-customer' : ' is-agent'}`}>
        <header className="adm-support-msg-head">
          <span className="adm-support-msg-party">{label}</span>
          {fromCustomer && msg.sender_name ? (
            <span className="adm-support-msg-name">{msg.sender_name}</span>
          ) : null}
          <span className="adm-support-msg-type">{messageTypeLabel(type)}</span>
        </header>
        <div className="adm-support-msg-body">{body}</div>
        <footer className="adm-support-msg-foot">
          {formatAdminShortDateTime(msg.created_at)}
          {readHint}
        </footer>
      </article>

      {lightbox ? (
        <div className="adm-support-lightbox" role="dialog" aria-modal="true">
          <button type="button" className="adm-support-lightbox-close" onClick={() => setLightbox(null)}>
            <X size={22} />
          </button>
          <img src={lightbox} alt="معاينة الصورة" className="adm-support-lightbox-img" />
        </div>
      ) : null}
    </>
  );
}
