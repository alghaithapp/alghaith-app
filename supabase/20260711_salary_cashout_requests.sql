-- Salary cashout / card top-up home-service requests.

create table if not exists public.salary_cashout_requests (
  id uuid primary key default gen_random_uuid(),
  customer_phone text not null,
  request_type text not null default 'salary_cashout'
    check (request_type in ('salary_cashout', 'card_topup')),
  contact_phone text,
  full_name text not null,
  amount_iqd integer not null check (amount_iqd > 0),
  customer_lat double precision not null,
  customer_lng double precision not null,
  address_text text,
  landmark text,
  status_key text not null default 'pending_outlet',
  outlet_phone text,
  courier_phone text,
  outlet_decided_at timestamptz,
  courier_accepted_at timestamptz,
  completed_at timestamptz,
  cancelled_at timestamptz,
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists salary_cashout_requests_customer_idx
  on public.salary_cashout_requests (customer_phone, created_at desc);

create index if not exists salary_cashout_requests_status_idx
  on public.salary_cashout_requests (status_key, created_at desc);

create index if not exists salary_cashout_requests_outlet_idx
  on public.salary_cashout_requests (outlet_phone, created_at desc);

create index if not exists salary_cashout_requests_courier_idx
  on public.salary_cashout_requests (courier_phone, created_at desc);

comment on table public.salary_cashout_requests is
  'Home salary cashout requests: customer -> outlet approve -> courier POS visit';
