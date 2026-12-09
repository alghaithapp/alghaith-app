-- كاشير «ماركت الغيث»: قوائم الشراء من التجار.
-- كل إدخال بضاعة يتبع قائمة شراء (تاجر، رقم اختياري، تاريخ، طريقة الدفع)،
-- وتُحفظ أصنافها بسعر الشراء، ودفعات التسديد للقوائم الآجلة.

create table if not exists public.kashier_suppliers (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  name text not null,
  phone text,
  created_at timestamptz not null default now()
);

create unique index if not exists uq_kashier_suppliers_name
  on public.kashier_suppliers (merchant_phone, lower(name));

create table if not exists public.kashier_purchases (
  id uuid primary key default gen_random_uuid(),
  merchant_phone text not null,
  supplier_id uuid not null references public.kashier_suppliers (id) on delete restrict,
  invoice_no text,
  invoice_date date not null,
  status text not null default 'open' check (status in ('open', 'closed')),
  -- cash = نقداً، credit = آجل، partial = قسم نقداً وقسم آجل
  payment_type text not null default 'cash' check (payment_type in ('cash', 'credit', 'partial')),
  total numeric(14, 0) not null default 0,
  paid numeric(14, 0) not null default 0,
  due_date date,
  created_by text,
  created_by_name text,
  created_at timestamptz not null default now(),
  closed_at timestamptz
);

create index if not exists idx_kashier_purchases_store
  on public.kashier_purchases (merchant_phone, created_at desc);
create index if not exists idx_kashier_purchases_supplier
  on public.kashier_purchases (supplier_id, created_at desc);

create table if not exists public.kashier_purchase_items (
  id uuid primary key default gen_random_uuid(),
  purchase_id uuid not null references public.kashier_purchases (id) on delete cascade,
  merchant_phone text not null,
  product_id text not null,
  product_name text,
  barcode text,
  qty integer not null check (qty > 0),
  unit_cost numeric(14, 0) not null check (unit_cost > 0),
  expires_on date,
  retail_price numeric(14, 0),
  wholesale_price numeric(14, 0),
  -- unified = سعر موحّد للقديم والجديد، layered = القديم بسعره والجديد بعد نفاده
  price_mode text,
  created_by_name text,
  created_at timestamptz not null default now()
);

create index if not exists idx_kashier_purchase_items_purchase
  on public.kashier_purchase_items (purchase_id, created_at);
create index if not exists idx_kashier_purchase_items_product
  on public.kashier_purchase_items (merchant_phone, product_id, created_at desc);

create table if not exists public.kashier_purchase_payments (
  id uuid primary key default gen_random_uuid(),
  purchase_id uuid not null references public.kashier_purchases (id) on delete cascade,
  merchant_phone text not null,
  amount numeric(14, 0) not null check (amount > 0),
  paid_on date not null,
  note text,
  created_by_name text,
  created_at timestamptz not null default now()
);

create index if not exists idx_kashier_purchase_payments_purchase
  on public.kashier_purchase_payments (purchase_id, created_at);

-- الوصول عبر السيرفر فقط (service role).
alter table public.kashier_suppliers enable row level security;
alter table public.kashier_purchases enable row level security;
alter table public.kashier_purchase_items enable row level security;
alter table public.kashier_purchase_payments enable row level security;
