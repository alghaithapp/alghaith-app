import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import {
  Building2,
  Copy,
  Headphones,
  ImagePlus,
  MessageCircle,
  RefreshCw,
  Search,
  Send,
  Shield,
  X,
} from 'lucide-react';
import {
  loadSupportContext,
  loadSupportMessages,
  loadSupportThreads,
  markSupportThreadRead,
  sendSupportMessage,
  uploadChatMediaImage,
  type SupportChatMessage,
  type SupportChatThread,
  type SupportCustomerContext,
} from '../../../admin-api';
import { useAdminToken } from '../../context/AuthContext';
import { useSupportAlerts } from '../../context/SupportAlertsContext';
import { formatAdminShortDateTime } from '../../utils/formatNumbers';
import { SupportCustomerPanel } from './SupportCustomerPanel';
import { SupportMessageBubble } from './SupportMessageBubble';
import { SUPPORT_AGENT_NAME, threadTitle } from './supportChatUtils';

const PAGE_SIZE = 35;
const AGENT_DISPLAY_NAME = SUPPORT_AGENT_NAME;

function chronologicalFromDesc(rows: SupportChatMessage[]) {
  return [...rows].reverse();
}

function mergeUniqueMessages(
  existing: SupportChatMessage[],
  incoming: SupportChatMessage[],
  position: 'append' | 'prepend',
) {
  if (!incoming.length) return existing;
  const ids = new Set(existing.map((item) => item.id));
  const fresh = incoming.filter((item) => !ids.has(item.id));
  if (!fresh.length) return existing;
  return position === 'prepend' ? [...fresh, ...existing] : [...existing, ...fresh];
}

export function SupportChatPage() {
  const token = useAdminToken();
  const [searchParams] = useSearchParams();
  const [threads, setThreads] = useState<SupportChatThread[]>([]);
  const [messages, setMessages] = useState<SupportChatMessage[]>([]);
  const [customerContext, setCustomerContext] = useState<SupportCustomerContext | null>(null);
  const [selectedPhone, setSelectedPhone] = useState<string | null>(() => {
    const phone = searchParams.get('phone')?.trim();
    return phone || null;
  });
  const [draft, setDraft] = useState('');
  const [threadQuery, setThreadQuery] = useState('');
  const [unreadOnly, setUnreadOnly] = useState(false);
  const [loadingThreads, setLoadingThreads] = useState(true);
  const [loadingContext, setLoadingContext] = useState(false);
  const [initialLoading, setInitialLoading] = useState(false);
  const [loadingOlder, setLoadingOlder] = useState(false);
  const [hasMoreOlder, setHasMoreOlder] = useState(false);
  const [sending, setSending] = useState(false);
  const [uploadingImage, setUploadingImage] = useState(false);
  const [pendingImage, setPendingImage] = useState<{ file: File; preview: string } | null>(null);
  const [error, setError] = useState('');
  const [copiedPhone, setCopiedPhone] = useState(false);
  const messagesEndRef = useRef<HTMLDivElement | null>(null);
  const messagesScrollRef = useRef<HTMLDivElement | null>(null);
  const composeFormRef = useRef<HTMLFormElement | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const messagesRef = useRef<SupportChatMessage[]>([]);
  const isNearBottomRef = useRef(true);
  const selectedPhoneRef = useRef<string | null>(selectedPhone);
  const initialLoadingRef = useRef(false);
  const activeLoadPhoneRef = useRef<string | null>(null);
  const recentlyReadRef = useRef(new Map<string, number>());
  const { notifyThreadRead, refreshUnreadNow } = useSupportAlerts();

  const clearThreadUnreadLocal = useCallback(
    (phone: string) => {
      const key = String(phone || '').trim();
      if (!key) return 0;
      let cleared = 0;
      setThreads((prev) =>
        prev.map((item) => {
          if (item.thread_id !== key) return item;
          cleared = Number(item.unread_count) || 0;
          return { ...item, unread_count: 0, has_unread: false };
        }),
      );
      recentlyReadRef.current.set(key, Date.now());
      if (cleared > 0) notifyThreadRead(key, cleared);
      return cleared;
    },
    [notifyThreadRead],
  );

  const selectedThread = threads.find((item) => item.thread_id === selectedPhone) ?? null;

  const filteredThreads = useMemo(() => {
    const q = threadQuery.trim().toLowerCase();
    return threads.filter((thread) => {
      if (unreadOnly && !thread.has_unread) return false;
      if (!q) return true;
      const title = threadTitle(thread.other_party_name, thread.thread_id).toLowerCase();
      return title.includes(q) || thread.thread_id.includes(q);
    });
  }, [threads, threadQuery, unreadOnly]);

  const unreadTotal = useMemo(
    () => threads.reduce((sum, item) => sum + (item.has_unread ? item.unread_count : 0), 0),
    [threads],
  );

  useEffect(() => {
    messagesRef.current = messages;
  }, [messages]);

  useEffect(() => {
    selectedPhoneRef.current = selectedPhone;
  }, [selectedPhone]);

  useEffect(() => {
    initialLoadingRef.current = initialLoading;
  }, [initialLoading]);

  useEffect(() => {
    return () => {
      if (pendingImage?.preview.startsWith('blob:')) {
        URL.revokeObjectURL(pendingImage.preview);
      }
    };
  }, [pendingImage]);

  const scrollToBottom = useCallback((behavior: ScrollBehavior = 'smooth') => {
    requestAnimationFrame(() => {
      messagesEndRef.current?.scrollIntoView({ behavior });
    });
  }, []);

  const refreshThreads = useCallback(async () => {
    if (!token) return;
    setError('');
    try {
      const rows = await loadSupportThreads(token);
      const now = Date.now();
      setThreads(
        rows.map((row) => {
          const readAt = recentlyReadRef.current.get(row.thread_id);
          // تجنّب إعادة ظهور العداد بسبب سباق مع استطلاع القائمة بعد القراءة مباشرة.
          if (readAt && now - readAt < 20_000) {
            return { ...row, unread_count: 0, has_unread: false };
          }
          if (readAt && Number(row.unread_count) === 0) {
            recentlyReadRef.current.delete(row.thread_id);
          }
          return row;
        }),
      );
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذّر تحميل المحادثات.');
    } finally {
      setLoadingThreads(false);
    }
  }, [token]);

  const refreshContext = useCallback(async (phone: string) => {
    if (!token) return;
    setLoadingContext(true);
    try {
      const ctx = await loadSupportContext(token, phone);
      if (selectedPhoneRef.current !== phone) return;
      setCustomerContext(ctx);
    } catch (err: unknown) {
      if (selectedPhoneRef.current === phone) {
        setCustomerContext(null);
        setError(err instanceof Error ? err.message : 'تعذّر تحميل بيانات العميل.');
      }
    } finally {
      if (selectedPhoneRef.current === phone) {
        setLoadingContext(false);
      }
    }
  }, [token]);

  const markThreadReadLocal = useCallback(
    async (phone: string) => {
      if (!token) return;
      clearThreadUnreadLocal(phone);
      try {
        await markSupportThreadRead(token, phone);
        void refreshUnreadNow();
      } catch (err) {
        console.warn('mark support thread read failed:', err);
      }
    },
    [token, clearThreadUnreadLocal, refreshUnreadNow],
  );

  const loadInitialMessages = useCallback(
    async (phone: string, options: { forceSpinner?: boolean } = {}) => {
      if (!token) return;
      activeLoadPhoneRef.current = phone;
      const showSpinner = options.forceSpinner || messagesRef.current.length === 0;
      if (showSpinner) setInitialLoading(true);
      setError('');
      setHasMoreOlder(false);
      try {
        const rows = await loadSupportMessages(token, phone, { limit: PAGE_SIZE });
        if (activeLoadPhoneRef.current !== phone) return;
        setMessages(chronologicalFromDesc(rows));
        setHasMoreOlder(rows.length >= PAGE_SIZE);
        await markThreadReadLocal(phone);
        isNearBottomRef.current = true;
        scrollToBottom('auto');
      } catch (err: unknown) {
        if (activeLoadPhoneRef.current !== phone) return;
        setError(err instanceof Error ? err.message : 'تعذّر تحميل الرسائل.');
        setMessages([]);
      } finally {
        if (activeLoadPhoneRef.current === phone && showSpinner) {
          setInitialLoading(false);
        }
      }
    },
    [token, markThreadReadLocal, scrollToBottom],
  );

  const pollNewMessages = useCallback(async () => {
    const phone = selectedPhoneRef.current;
    if (!token || !phone || initialLoadingRef.current) return;
    try {
      const current = messagesRef.current;
      const last = current[current.length - 1];
      const rows = await loadSupportMessages(token, phone, {
        limit: PAGE_SIZE,
        ...(last?.created_at ? { after: last.created_at } : {}),
      });
      if (!rows.length || selectedPhoneRef.current !== phone) return;
      const incoming = chronologicalFromDesc(rows);
      setMessages((prev) => mergeUniqueMessages(prev, incoming, 'append'));
      if (isNearBottomRef.current) scrollToBottom();
      // أي رسالة جديدة أثناء فتح المحادثة تُعلَّم مقروءة فوراً.
      void markThreadReadLocal(phone);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذّر تحديث الرسائل.');
    }
  }, [token, scrollToBottom, markThreadReadLocal]);

  const loadOlderMessages = useCallback(async () => {
    if (!token || !selectedPhone || loadingOlder || !hasMoreOlder) return;
    const first = messagesRef.current[0];
    if (!first) return;

    setLoadingOlder(true);
    const scrollEl = messagesScrollRef.current;
    const prevScrollHeight = scrollEl?.scrollHeight ?? 0;

    try {
      const rows = await loadSupportMessages(token, selectedPhone, {
        limit: PAGE_SIZE,
        before: first.created_at,
      });
      const older = chronologicalFromDesc(rows);
      setHasMoreOlder(rows.length >= PAGE_SIZE);
      setMessages((prev) => mergeUniqueMessages(prev, older, 'prepend'));
      requestAnimationFrame(() => {
        if (scrollEl) scrollEl.scrollTop = scrollEl.scrollHeight - prevScrollHeight;
      });
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذّر تحميل الرسائل الأقدم.');
    } finally {
      setLoadingOlder(false);
    }
  }, [token, selectedPhone, loadingOlder, hasMoreOlder]);

  const handleMessagesScroll = useCallback(() => {
    const el = messagesScrollRef.current;
    if (!el) return;
    isNearBottomRef.current = el.scrollHeight - el.scrollTop - el.clientHeight < 96;
    if (el.scrollTop <= 24 && hasMoreOlder && !loadingOlder && !initialLoading) {
      void loadOlderMessages();
    }
  }, [hasMoreOlder, loadingOlder, initialLoading, loadOlderMessages]);

  useEffect(() => {
    const phone = searchParams.get('phone')?.trim();
    if (phone) setSelectedPhone(phone);
    const orderRef = searchParams.get('order')?.trim();
    if (orderRef) {
      setDraft((prev) =>
        prev.trim()
          ? prev
          : `السلام عليكم، تواصل من إدارة تطبيق الغيث بخصوص طلبكم رقم ${orderRef}.`,
      );
    }
  }, [searchParams]);

  useEffect(() => {
    refreshThreads();
    const timer = window.setInterval(refreshThreads, 8000);
    return () => window.clearInterval(timer);
  }, [refreshThreads]);

  useEffect(() => {
    if (!selectedPhone) {
      activeLoadPhoneRef.current = null;
      setMessages([]);
      setHasMoreOlder(false);
      setCustomerContext(null);
      setPendingImage(null);
      setInitialLoading(false);
      return;
    }
    activeLoadPhoneRef.current = selectedPhone;
    setMessages([]);
    setCustomerContext(null);
    setInitialLoading(true);
    void loadInitialMessages(selectedPhone);
    void refreshContext(selectedPhone);
  }, [selectedPhone, loadInitialMessages, refreshContext]);

  useEffect(() => {
    if (!selectedPhone) return undefined;
    const timer = window.setInterval(() => {
      void pollNewMessages();
    }, 5000);
    return () => window.clearInterval(timer);
  }, [selectedPhone, pollNewMessages]);

  const clearPendingImage = () => {
    if (pendingImage?.preview.startsWith('blob:')) {
      URL.revokeObjectURL(pendingImage.preview);
    }
    setPendingImage(null);
    if (fileInputRef.current) fileInputRef.current.value = '';
  };

  const handleImagePick = (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    if (!file) return;
    if (!file.type.startsWith('image/')) {
      setError('يرجى اختيار ملف صورة فقط.');
      return;
    }
    if (file.size > 8 * 1024 * 1024) {
      setError('حجم الصورة يجب أن لا يتجاوز 8 ميغابايت.');
      return;
    }
    clearPendingImage();
    setPendingImage({ file, preview: URL.createObjectURL(file) });
    setError('');
  };

  const handleCopyPhone = async () => {
    if (!selectedPhone) return;
    try {
      await navigator.clipboard.writeText(selectedPhone);
      setCopiedPhone(true);
      window.setTimeout(() => setCopiedPhone(false), 1800);
    } catch {
      setError('تعذّر نسخ رقم الهاتف.');
    }
  };

  const handleSend = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!token || !selectedPhone || sending || initialLoading) return;

    const text = draft.trim();
    const imageToSend = pendingImage;
    if (!text && !imageToSend) return;

    setSending(true);
    setError('');
    try {
      if (imageToSend) {
        setUploadingImage(true);
        const url = await uploadChatMediaImage(token, imageToSend.file, selectedPhone);
        const savedImage = await sendSupportMessage(token, selectedPhone, url, {
          senderName: AGENT_DISPLAY_NAME,
          messageType: 'image',
        });
        setMessages((prev) => mergeUniqueMessages(prev, [savedImage], 'append'));
        clearPendingImage();
      }

      if (text) {
        const savedText = await sendSupportMessage(token, selectedPhone, text, {
          senderName: AGENT_DISPLAY_NAME,
          messageType: 'text',
        });
        setDraft('');
        setMessages((prev) => mergeUniqueMessages(prev, [savedText], 'append'));
      }

      isNearBottomRef.current = true;
      scrollToBottom();
      await refreshThreads();
      await refreshContext(selectedPhone);
    } catch (err: unknown) {
      setError(err instanceof Error ? err.message : 'تعذّر إرسال الرسالة.');
    } finally {
      setSending(false);
      setUploadingImage(false);
    }
  };

  const headerName = selectedThread
    ? threadTitle(selectedThread.other_party_name, selectedThread.thread_id)
    : selectedPhone;

  return (
    <div className="adm-support-chat-page">
      <div className="adm-page-header">
        <div className="adm-support-page-title">
          <div className="adm-support-page-icon">
            <Headphones size={22} />
          </div>
          <div>
            <h1>مركز دعم العملاء</h1>
            <p className="adm-support-page-desc">
              محادثات رسمية بين فريق الغيث والعملاء — مع سياق كامل للحساب والطلبات
            </p>
          </div>
        </div>
        <div className="adm-page-header-actions">
          {unreadTotal > 0 ? (
            <span className="adm-support-header-badge">{unreadTotal} غير مقروء</span>
          ) : null}
          <button
            type="button"
            className="adm-btn adm-btn-ghost"
            onClick={() => {
              refreshThreads();
              if (selectedPhone) {
                void loadInitialMessages(selectedPhone, { forceSpinner: false });
                void refreshContext(selectedPhone);
              }
            }}
            style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}
          >
            <RefreshCw size={16} />
            تحديث
          </button>
        </div>
      </div>

      <div className="adm-support-desk-banner">
        <Shield size={16} />
        <span>
          هذه ليست دردشة عامة — كل محادثة مرتبطة برقم عميل مسجّل في التطبيق وتُحفظ لأغراض الدعم والمتابعة.
        </span>
        <Link to="/admin/notifications" className="adm-support-desk-banner-link">
          رسائل جماعية
        </Link>
      </div>

      {error ? (
        <div className="adm-alert adm-alert-error" style={{ marginBottom: 12 }}>
          {error}
        </div>
      ) : null}

      <div className="adm-card adm-support-chat-shell">
        <aside className="adm-support-chat-threads">
          <div className="adm-support-chat-threads-head">
            <div>
              <strong>صندوق الوارد</strong>
              <span className="adm-support-chat-threads-meta">
                {loadingThreads ? 'جاري التحميل…' : `${filteredThreads.length} محادثة`}
              </span>
            </div>
          </div>

          <div className="adm-support-thread-filters">
            <div className="adm-support-thread-search">
              <Search size={15} />
              <input
                type="search"
                className="adm-input adm-input-sm"
                placeholder="بحث بالاسم أو الرقم…"
                value={threadQuery}
                onChange={(e) => setThreadQuery(e.target.value)}
              />
            </div>
            <label className="adm-support-filter-unread">
              <input
                type="checkbox"
                checked={unreadOnly}
                onChange={(e) => setUnreadOnly(e.target.checked)}
              />
              غير المقروء فقط
            </label>
          </div>

          <div className="adm-support-chat-threads-list">
            {!loadingThreads && filteredThreads.length === 0 ? (
              <p className="adm-support-threads-empty">
                {threads.length === 0
                  ? 'لا توجد محادثات بعد. عندما يرسل عميل رسالة من التطبيق ستظهر هنا.'
                  : 'لا توجد نتائج مطابقة للبحث.'}
              </p>
            ) : null}
            {filteredThreads.map((thread) => {
              const active = thread.thread_id === selectedPhone;
              const title = threadTitle(thread.other_party_name, thread.thread_id);
              return (
                <button
                  key={thread.thread_id}
                  type="button"
                  className={`adm-support-chat-thread${active ? ' is-active' : ''}${thread.has_unread ? ' has-unread' : ''}`}
                  onClick={() => {
                    clearThreadUnreadLocal(thread.thread_id);
                    setSelectedPhone(thread.thread_id);
                  }}
                >
                  <div className="adm-support-chat-thread-row">
                    <div className="adm-support-thread-avatar">{title.slice(0, 1)}</div>
                    <div style={{ minWidth: 0, flex: 1 }}>
                      <div className="adm-support-chat-thread-title">{title}</div>
                      <div className="adm-support-chat-thread-phone">{thread.thread_id}</div>
                    </div>
                    {thread.has_unread ? (
                      <span className="adm-support-chat-unread">{thread.unread_count}</span>
                    ) : null}
                  </div>
                  <div className="adm-support-chat-thread-preview">{thread.last_message || '—'}</div>
                  <div className="adm-support-chat-thread-time">
                    {formatAdminShortDateTime(thread.last_at)}
                  </div>
                </button>
              );
            })}
          </div>
        </aside>

        <section className="adm-support-chat-panel">
          {!selectedPhone ? (
            <div className="adm-support-chat-empty">
              <Building2 size={44} strokeWidth={1.3} />
              <h3>اختر محادثة عميل</h3>
              <p>من القائمة على اليمين لبدء الرد وعرض سجل العميل</p>
            </div>
          ) : (
            <>
              <div className="adm-support-chat-head">
                <div className="adm-support-chat-head-main">
                  <div className="adm-support-chat-head-badges">
                    <span className="adm-support-channel-badge">قناة: تطبيق الغيث</span>
                    <span className="adm-support-official-badge">محادثة دعم رسمية</span>
                  </div>
                  <div className="adm-support-chat-head-title">{headerName}</div>
                  <div className="adm-support-chat-head-meta">
                    <span className="adm-support-chat-head-phone" dir="ltr">
                      {selectedPhone}
                    </span>
                    <button type="button" className="adm-support-copy-phone" onClick={() => void handleCopyPhone()}>
                      <Copy size={13} />
                      {copiedPhone ? 'تم النسخ' : 'نسخ الرقم'}
                    </button>
                    {customerContext ? (
                      <span className="adm-support-head-role">{customerContext.roleLabel}</span>
                    ) : null}
                  </div>
                </div>
                <div className="adm-support-chat-head-side">
                  <span className="adm-support-responding-as">
                    <MessageCircle size={14} />
                    الرد باسم: {AGENT_DISPLAY_NAME}
                  </span>
                </div>
              </div>

              {initialLoading && messages.length === 0 ? (
                <div className="adm-support-chat-loading">جاري تحميل سجل المحادثة…</div>
              ) : (
                <div
                  ref={messagesScrollRef}
                  className="adm-support-chat-messages adm-support-chat-transcript"
                  onScroll={handleMessagesScroll}
                >
                  {hasMoreOlder ? (
                    <div className="adm-support-chat-load-older">
                      <button
                        type="button"
                        className="adm-btn adm-btn-ghost adm-btn-sm"
                        disabled={loadingOlder}
                        onClick={() => void loadOlderMessages()}
                      >
                        {loadingOlder ? 'جاري التحميل…' : 'تحميل رسائل أقدم'}
                      </button>
                    </div>
                  ) : messages.length > 0 ? (
                    <div className="adm-support-chat-history-start">بداية السجل المحمّل</div>
                  ) : (
                    <div className="adm-support-chat-history-start">لا توجد رسائل بعد — ابدأ الرد أدناه</div>
                  )}

                  {messages.map((msg) => (
                    <SupportMessageBubble key={msg.id} msg={msg} />
                  ))}
                  <div ref={messagesEndRef} />
                </div>
              )}

              {pendingImage ? (
                <div className="adm-support-compose-preview">
                  <img src={pendingImage.preview} alt="معاينة قبل الإرسال" />
                  <button type="button" className="adm-support-compose-preview-remove" onClick={clearPendingImage}>
                    <X size={16} />
                  </button>
                </div>
              ) : null}

              <form ref={composeFormRef} className="adm-support-chat-compose" onSubmit={handleSend}>
                <input
                  ref={fileInputRef}
                  type="file"
                  accept="image/*"
                  className="adm-support-file-input"
                  onChange={handleImagePick}
                />
                <button
                  type="button"
                  className="adm-btn adm-btn-ghost adm-support-attach-btn"
                  disabled={initialLoading || sending || uploadingImage}
                  onClick={() => fileInputRef.current?.click()}
                  title="إرفاق صورة"
                >
                  <ImagePlus size={18} />
                </button>
                <textarea
                  className="adm-input"
                  rows={2}
                  value={draft}
                  onChange={(e) => setDraft(e.target.value)}
                  placeholder="اكتب ردك الرسمي للعميل… (Enter للإرسال، Shift+Enter سطر جديد)"
                  disabled={initialLoading}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' && !e.shiftKey) {
                      e.preventDefault();
                      composeFormRef.current?.requestSubmit();
                    }
                  }}
                />
                <button
                  type="submit"
                  className="adm-btn adm-btn-primary"
                  disabled={sending || uploadingImage || (!draft.trim() && !pendingImage) || initialLoading}
                  style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}
                >
                  <Send size={16} />
                  {uploadingImage ? 'جاري الرفع…' : sending ? 'جاري الإرسال…' : 'إرسال'}
                </button>
              </form>
            </>
          )}
        </section>

        <SupportCustomerPanel
          context={customerContext}
          loading={loadingContext}
          onRefresh={() => {
            if (selectedPhone) void refreshContext(selectedPhone);
          }}
        />
      </div>
    </div>
  );
}
