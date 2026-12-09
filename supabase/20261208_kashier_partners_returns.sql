-- كاشير «ماركت الغيث»: المساهمون (بضاعة أمانة تُباع بنسبة) واسترجاع المنتجات.
-- منتجات المساهمين في جدول خاص: تظهر في الكاشير فقط ولا تدخل تطبيق الغيث.

create table if not exists public.kashier_partners (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  name text not null,
  phone text,
  -- نسبة الماركت من سعر البيع (مثلاً 15 = 15٪)
  commission_pct numeric(5, 2) not null default 0 check (commission_pct >= 0 and commission_pct <= 100),
  note text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create unique index if not exists uq_kashier_partners_name
  on public.kashier_partners (merchant_phone, lower(name));

create table if not exists public.kashier_partner_products (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  partner_id uuid not null references public.kashier_partners (id) on delete restrict,
  name_ar text not null,
  barcode text,
  price numeric(14, 0) not null check (price > 0),
  stock_quantity integer not null default 0 check (stock_quantity >= 0),
  expires_on date,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists uq_kashier_partner_products_barcode
  on public.kashier_partner_products (merchant_phone, barcode) where barcode is not null;
create index if not exists idx_kashier_partner_products_store
  on public.kashier_partner_products (merchant_phone, updated_at);
create index if not exists idx_kashier_partner_products_partner
  on public.kashier_partner_products (partner_id, created_at desc);

-- حركة بضاعة المساهم: in = استلام منه، out = إرجاع له.
create table if not exists public.kashier_partner_moves (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  partner_id uuid not null references public.kashier_partners (id) on delete restrict,
  product_id uuid not null references public.kashier_partner_products (id) on delete restrict,
  product_name text,
  kind text not null check (kind in ('in', 'out')),
  qty integer not null check (qty > 0),
  created_by_name text,
  created_at timestamptz not null default now()
);

create index if not exists idx_kashier_partner_moves_partner
  on public.kashier_partner_moves (partner_id, created_at desc);

create table if not exists public.kashier_partner_settlements (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  partner_id uuid not null references public.kashier_partners (id) on delete restrict,
  from_at timestamptz,
  to_at timestamptz not null,
  qty integer not null default 0,
  sales_total numeric(14, 0) not null default 0,
  commission_total numeric(14, 0) not null default 0,
  net numeric(14, 0) not null default 0,
  -- ملخص المنتجات المباعة وقت التسوية: [{productId, name, qty, total, commission}]
  items jsonb not null default '[]'::jsonb,
  note text,
  created_by_name text,
  created_at timestamptz not null default now()
);

create index if not exists idx_kashier_partner_settlements_partner
  on public.kashier_partner_settlements (partner_id, created_at desc);

-- بند لكل منتج مساهم في كل بيع، بالنسبة المتفق عليها وقت البيع.
create table if not exists public.kashier_partner_sales (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  partner_id uuid not null references public.kashier_partners (id) on delete restrict,
  product_id uuid not null,
  product_name text,
  sale_id text not null,
  qty integer not null check (qty > 0),
  unit_price numeric(14, 0) not null,
  line_total numeric(14, 0) not null,
  commission_pct numeric(5, 2) not null,
  commission numeric(14, 0) not null,
  staff_id text,
  cashier_name text,
  settlement_id uuid references public.kashier_partner_settlements (id) on delete set null,
  created_at timestamptz not null default now()
);

create unique index if not exists uq_kashier_partner_sales_line
  on public.kashier_partner_sales (sale_id, product_id);
create index if not exists idx_kashier_partner_sales_partner
  on public.kashier_partner_sales (partner_id, settlement_id, created_at);

-- قسم الماركت وقسم المساهمين من كل فاتورة (total = المجموع الكامل المدفوع).
alter table public.kashier_pos_sales add column if not exists store_total numeric;
alter table public.kashier_pos_sales add column if not exists partners_total numeric not null default 0;

-- استرجاع منتجات الماركت: تعود الكمية للمخزون ويُعاد المبلغ للزبون من الصندوق.
create table if not exists public.kashier_returns (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  product_id text not null,
  product_name text,
  barcode text,
  qty integer not null check (qty > 0),
  unit_price numeric(14, 0) not null default 0,
  amount numeric(14, 0) not null default 0 check (amount >= 0),
  staff_id text,
  cashier_name text,
  note text,
  created_at timestamptz not null default now()
);

create index if not exists idx_kashier_returns_store
  on public.kashier_returns (merchant_phone, created_at desc);
create index if not exists idx_kashier_returns_staff
  on public.kashier_returns (merchant_phone, staff_id, created_at desc);

-- الوصول عبر السيرفر فقط (service role).
alter table public.kashier_partners enable row level security;
alter table public.kashier_partner_products enable row level security;
alter table public.kashier_partner_moves enable row level security;
alter table public.kashier_partner_settlements enable row level security;
alter table public.kashier_partner_sales enable row level security;
alter table public.kashier_returns enable row level security;
