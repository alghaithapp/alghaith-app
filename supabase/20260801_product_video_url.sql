-- Product video URL for merchant products (alongside image)
alter table if exists public.merchant_products
  add column if not exists video_url text null;

comment on column public.merchant_products.video_url is
  'Optional product promo/demo video URL (R2/CDN); image remains separate';
