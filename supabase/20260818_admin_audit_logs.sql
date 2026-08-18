-- سجل تدقيق لإجراءات لوحة الإدارة (تعديل طلبات / موافقات حسابات)

create table if not exists public.admin_audit_logs (
  id text primary key,
  actor_phone text,
  action text not null,
  entity_type text not null,
  entity_id text,
  summary_ar text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_admin_audit_logs_created_at
  on public.admin_audit_logs (created_at desc);

create index if not exists idx_admin_audit_logs_entity
  on public.admin_audit_logs (entity_type, entity_id, created_at desc);

alter table if exists public.admin_audit_logs enable row level security;
revoke all on table public.admin_audit_logs from anon, authenticated;
