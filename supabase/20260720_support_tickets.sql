-- Support tickets for admin ops console
create table if not exists public.support_tickets (
  id uuid primary key,
  user_phone text not null,
  subject text not null default 'تذكرة دعم',
  status text not null default 'open',
  priority text not null default 'normal',
  category text not null default 'general',
  related_order_id text null,
  related_taxi_request_id text null,
  assignee_phone text null,
  notes text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists support_tickets_user_phone_idx
  on public.support_tickets (user_phone);

create index if not exists support_tickets_status_updated_idx
  on public.support_tickets (status, updated_at desc);
