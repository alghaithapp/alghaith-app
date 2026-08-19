create table if not exists public.kashier_shifts (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  staff_id uuid,
  department text not null default 'grocery',
  cashier_name text not null default '',
  opening_cash numeric not null default 0,
  closing_cash numeric,
  expected_cash numeric,
  sales_total numeric not null default 0,
  settlement_total numeric not null default 0,
  orders_count integer not null default 0,
  notes text,
  opened_at timestamptz not null default now(),
  closed_at timestamptz
);

create index if not exists idx_kashier_shifts_merchant_open
  on public.kashier_shifts (merchant_phone, closed_at);

revoke all on table public.kashier_shifts from anon, authenticated;
alter table if exists public.kashier_shifts enable row level security;
