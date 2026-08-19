-- POS store flag + staff PINs for Alghaith cashier desktop.

alter table if exists public.merchant_profiles
  add column if not exists pos_enabled boolean not null default false;

alter table if exists public.merchant_profiles
  add column if not exists pos_config jsonb not null default '{}'::jsonb;

comment on column public.merchant_profiles.pos_enabled is
  'When true, marketplace orders wait for cashier prep and COD settlement.';

create table if not exists public.kashier_staff (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  username text not null,
  pin_hash text not null,
  role text not null,
  department text not null default 'both',
  display_name text not null default '',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (merchant_phone, username)
);

create index if not exists idx_kashier_staff_merchant
  on public.kashier_staff (merchant_phone);

alter table if exists public.kashier_pos_sales
  add column if not exists department text;

revoke all on table public.kashier_staff from anon, authenticated;
alter table if exists public.kashier_staff enable row level security;
