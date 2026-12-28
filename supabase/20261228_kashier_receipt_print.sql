create table if not exists public.kashier_receipt_print_devices (
  merchant_phone text primary key,
  device_id uuid not null unique,
  token_hash text not null,
  printer text not null,
  checked_at timestamptz not null default now()
);

create table if not exists public.kashier_receipt_print_jobs (
  merchant_phone text not null,
  id uuid not null,
  device_id uuid not null,
  document_key text not null,
  document jsonb not null,
  copies integer not null check (copies between 1 and 20),
  status text not null default 'pending' check (status in ('pending','claimed','submitted','review_required')),
  submitted_copies integer not null default 0 check (submitted_copies >= 0 and submitted_copies <= copies),
  error text,
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  finished_at timestamptz,
  primary key (merchant_phone, id)
);
create index if not exists idx_kashier_receipt_print_pending on public.kashier_receipt_print_jobs (merchant_phone, device_id, status, created_at);
alter table public.kashier_receipt_print_devices enable row level security;
alter table public.kashier_receipt_print_jobs enable row level security;
revoke all on public.kashier_receipt_print_devices, public.kashier_receipt_print_jobs from anon, authenticated;
grant select, insert, update, delete on public.kashier_receipt_print_devices, public.kashier_receipt_print_jobs to service_role;
