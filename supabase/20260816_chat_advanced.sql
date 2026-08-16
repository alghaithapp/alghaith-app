-- ميزات المحادثة المتقدمة: تفاعلات، اقتباس (رد)، حذف رسالة
ALTER TABLE public.chat_messages
  ADD COLUMN IF NOT EXISTS reactions jsonb,
  ADD COLUMN IF NOT EXISTS reply_to uuid,
  ADD COLUMN IF NOT EXISTS deleted_at timestamptz,
  ADD COLUMN IF NOT EXISTS deleted_by text;

CREATE INDEX IF NOT EXISTS idx_chat_messages_reply_to ON public.chat_messages(reply_to);
