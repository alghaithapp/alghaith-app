-- فهارس أداء للتحسينات الأخيرة:
-- 1) فلتر القسم الجديد في الكتالوج (listCatalogProducts يحمّل حسب category على مستوى SQL)
-- 2) مهلة 24 ساعة لتنظيف توكنات الإشعارات (تستخدم updated_at)
-- 3) استعلامات المحادثات حسب المحادثة والترتيب الزمني

CREATE INDEX IF NOT EXISTS idx_merchant_products_category
  ON public.merchant_products(category);

CREATE INDEX IF NOT EXISTS idx_merchant_products_sub_category
  ON public.merchant_products(sub_category);

CREATE INDEX IF NOT EXISTS idx_device_tokens_phone_updated
  ON public.device_tokens(phone, updated_at DESC);

CREATE INDEX IF NOT EXISTS idx_chat_messages_thread
  ON public.chat_messages(thread_type, thread_id, created_at DESC);
