-- =============================================================================
-- enable_app_realtime.sql
-- =============================================================================
-- تفعيل Realtime من التطبيق لطلبات التكسي فقط، بأضيق نطاق ممكن:
--   • إضافة taxi_requests إلى publication supabase_realtime.
--   • السماح لـ anon (مفتاح التطبيق) بقراءة صفوف status_key = 'pending' فقط
--     (قائمة الطلبات المعلقة التي يراها الكابتن لحظة صدورها).
--   • لا نفتح chat_messages ولا بقية الجداول — تبقى deny-all (الخصوصية).
--   • تبقى الجداول الأخرى مقفولة كما في harden_production_rls_v2.sql.
--
-- شغّل في Supabase → SQL Editor. آمن لإعادة التشغيل (idempotent).
-- =============================================================================

begin;

-- 1) تفعيل نشر التغييرات على taxi_requests (بدون تكرار)
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'taxi_requests'
  ) then
    alter publication supabase_realtime add table taxi_requests;
  end if;
end $$;

-- 2) إعادة منح SELECT لـ anon (harden rls كان قد سحبه) — لصفوف محددة فقط
grant select on taxi_requests to anon;

-- 3) سياسة قراءة anon للطلبات المعلقة فقط (ما يحتاجه الكابتن لحظياً)
drop policy if exists anon_read_pending_taxi on taxi_requests;
create policy anon_read_pending_taxi
  on taxi_requests
  for select
  to anon
  using (status_key = 'pending');

-- 4) تأكد أن RLS مفعّل (لا تعتمد على الميجريشن السابق)
alter table taxi_requests enable row level security;

commit;

-- =============================================================================
-- تحقق بعد التشغيل:
--   select schemaname, tablename from pg_publication_tables
--   where pubname = 'supabase_realtime';
--   select policyname, cmd, roles from pg_policies
--   where tablename = 'taxi_requests';
-- =============================================================================
