-- Merchant work area (governorate / district / locality) for store settings.
alter table if exists public.merchant_profiles
  add column if not exists governorate text,
  add column if not exists district text,
  add column if not exists locality text;

comment on column public.merchant_profiles.governorate is 'Merchant presence governorate (Arabic name)';
comment on column public.merchant_profiles.district is 'Merchant presence district (Arabic name)';
comment on column public.merchant_profiles.locality is 'Merchant presence locality (Arabic name)';
