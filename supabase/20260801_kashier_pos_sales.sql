-- POS sales + product cost for bazaar cashiers
-- Run in Supabase SQL Editor.

alter table if exists public.merchant_products
  add column if not exists cost_price numeric null;

comment on column public.merchant_products.cost_price is
  'Optional unit cost for cashier inventory / reports';

create table if not exists public.kashier_pos_sales (
  id text primary key,
  merchant_phone text not null,
  total numeric not null default 0,
  payment_method text not null default 'cash',
  items jsonb not null default '[]'::jsonb,
  cashier_name text,
  created_at timestamptz not null default now()
);

create index if not exists idx_kashier_pos_sales_merchant_created
  on public.kashier_pos_sales (merchant_phone, created_at desc);

revoke all on table public.kashier_pos_sales from anon, authenticated;
alter table if exists public.kashier_pos_sales enable row level security;
