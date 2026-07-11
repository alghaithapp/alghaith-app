-- Product stock quantity for shopping inventory tracking.
-- NULL = unlimited / not tracked (legacy products).
-- 0 = out of stock (should also set is_available = false).

alter table if exists public.merchant_products
  add column if not exists stock_quantity integer;

comment on column public.merchant_products.stock_quantity is
  'Available units for shopping products. NULL = unlimited. 0 = sold out.';
