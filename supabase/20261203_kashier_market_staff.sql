-- كاشير «ماركت الغيث»: كل بيع يُنسب لحساب الموظف، وإيقاف الموظف أو تغيير
-- كلمة مروره يُبطل جلسته فوراً.

alter table public.kashier_pos_sales
  add column if not exists staff_id uuid;

create index if not exists idx_kashier_pos_sales_staff_created
  on public.kashier_pos_sales (merchant_phone, staff_id, created_at desc);

alter table public.kashier_staff
  add column if not exists token_valid_after timestamptz not null default now();

create index if not exists idx_kashier_shifts_staff_open
  on public.kashier_shifts (merchant_phone, staff_id, closed_at);
