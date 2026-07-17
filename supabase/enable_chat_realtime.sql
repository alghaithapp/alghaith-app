-- تفعيل Realtime لجدول المحادثات (تحديث فوري داخل شاشة المحادثة)
-- ملاحظة: مضمّن أيضاً في supabase/chat_messages.sql
-- شغّل في Supabase → SQL Editor
--
-- تحذير أمني: بعد تشغيل harden_production_rls_v2.sql (deny-all RLS)،
-- اشتراكات العميل بـ anon key لن تستلم تغيّرات Postgres.
-- المسار الآمن للتحديث الفوري: VPS Socket بعد تفويض Node، أو polling.

ALTER PUBLICATION supabase_realtime ADD TABLE chat_messages;

-- تحقق:
-- SELECT schemaname, tablename
-- FROM pg_publication_tables
-- WHERE pubname = 'supabase_realtime' AND tablename = 'chat_messages';
