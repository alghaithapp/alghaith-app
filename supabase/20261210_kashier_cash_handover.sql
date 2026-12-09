-- كاشير «ماركت الغيث»: تسليم الصندوق للمدير نهاية اليوم وذمة الموظف.
-- إغلاق النظام يحفظ تفاصيل الصندوق، والمدير يستلم النقد ويصفّر حساب الموظف.
-- النقص بين المتوقع والمستلم يُسجّل ذمة على الموظف، والتسديد ينقصها.

alter table public.kashier_shifts
  add column if not exists cash_sales numeric,
  add column if not exists card_sales numeric,
  add column if not exists refunds_total numeric,
  add column if not exists partners_total numeric,
  add column if not exists received_at timestamptz,
  add column if not exists received_cash numeric,
  add column if not exists received_by_name text,
  add column if not exists received_note text;

create index if not exists idx_kashier_shifts_handover
  on public.kashier_shifts (merchant_phone, received_at, closed_at);

-- حركات ذمة الموظف: shortage = نقص في صندوق، payment = تسديد.
create table if not exists public.kashier_staff_debts (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  staff_id uuid not null,
  cashier_name text not null default '',
  kind text not null check (kind in ('shortage', 'payment')),
  amount numeric(14, 0) not null check (amount > 0),
  shift_id uuid references public.kashier_shifts (id) on delete set null,
  note text,
  created_by_name text,
  created_at timestamptz not null default now()
);

-- نقص الصندوق الواحد يُسجّل مرة واحدة.
create unique index if not exists uq_kashier_staff_debts_shift
  on public.kashier_staff_debts (shift_id) where kind = 'shortage';
create index if not exists idx_kashier_staff_debts_staff
  on public.kashier_staff_debts (merchant_phone, staff_id, created_at desc);

revoke all on table public.kashier_staff_debts from anon, authenticated;
alter table if exists public.kashier_staff_debts enable row level security;
