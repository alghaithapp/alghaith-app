-- Barcode support for bazaar cashier sync / POS lookup
-- merchant_products uses column "phone" (merchant account phone), not merchant_phone.

alter table public.merchant_products
  add column if not exists barcode text null;

create unique index if not exists merchant_products_phone_barcode_uidx
  on public.merchant_products (phone, barcode)
  where barcode is not null and length(trim(barcode)) > 0;

comment on column public.merchant_products.barcode is
  'Optional retail barcode for cashier POS lookup; app catalog may still use images.';
