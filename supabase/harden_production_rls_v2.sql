-- =============================================================================
-- harden_production_rls_v2.sql
-- =============================================================================
-- سياسة الحماية لهذه المنصة:
--   • العملاء (Flutter/Web) لا يقرأون Postgres مباشرة عبر anon/authenticated
--   • الباكند يستخدم service_role (يتجاوز RLS)
--   • لذلك لا نحتاج سياسات صفّية USING (...) — بل Deny-all:
--       REVOKE ALL من anon/authenticated + ENABLE ROW LEVEL SECURITY بدون policies
--
-- شغّل في Supabase SQL Editor بعد نشر الباكند.
-- آمن لإعادة التشغيل (idempotent).
-- =============================================================================

begin;

-- دالة مساعدة: قفل جدول إن وُجد
create or replace function public._alghaith_lock_table(tbl regclass)
returns void
language plpgsql
as $$
begin
  execute format('revoke all on table %s from anon, authenticated', tbl);
  execute format('alter table %s enable row level security', tbl);
  -- لا نضيف CREATE POLICY — بدون سياسات = لا وصول لـ anon/authenticated
end;
$$;

-- الجداول الأساسية + كل جداول العمل المعروفة
do $$
declare
  t text;
  tables text[] := array[
    'app_users',
    'merchant_profiles',
    'merchant_products',
    'customer_profiles',
    'customer_addresses',
    'customer_favorites',
    'customer_orders',
    'app_state',
    'otp_requests',
    'chat_messages',
    'taxi_requests',
    'taxi_driver_status',
    'driver_profiles',
    'courier_profiles',
    'driver_locations',
    'merchant_reviews',
    'merchant_offers',
    'admin_roles',
    'admin_permissions',
    'admin_notifications',
    'app_configs',
    'media_assets',
    'device_tokens',
    'push_inbox_state',
    'notification_outbox',
    'user_notifications',
    'voice_call_logs',
    'salary_cashout_requests',
    'kashier_staff',
    'kashier_pos_sales',
    'kashier_shifts',
    'taxi_push_audit'
  ];
begin
  foreach t in array tables loop
    if to_regclass('public.' || t) is not null then
      perform public._alghaith_lock_table(('public.' || t)::regclass);
      raise notice 'locked public.%', t;
    else
      raise notice 'skip missing public.%', t;
    end if;
  end loop;
end $$;

-- إزالة سياسات واسعة قديمة إن وُجدت (من إصدارات سابقة)
do $$
declare
  r record;
begin
  for r in
    select schemaname, tablename, policyname
    from pg_policies
    where schemaname = 'public'
      and policyname like 'anon_full_access_%'
  loop
    execute format('drop policy if exists %I on %I.%I', r.policyname, r.schemaname, r.tablename);
  end loop;
end $$;

-- تنظيف الدالة المساعدة (اختيارية — نبقيها لإعادة الاستخدام)
comment on function public._alghaith_lock_table(regclass) is
  'Revoke anon/authenticated + enable RLS (deny-all). Backend uses service_role.';

comment on table public.chat_messages is
  'Deny-all RLS. Live updates must go through Railway/VPS after Node auth — not direct anon Realtime.';

commit;

-- =============================================================================
-- تحقق سريع بعد التشغيل:
--   select c.relname, c.relrowsecurity
--   from pg_class c
--   join pg_namespace n on n.oid = c.relnamespace
--   where n.nspname = 'public' and c.relkind = 'r'
--   order by 1;
-- =============================================================================
