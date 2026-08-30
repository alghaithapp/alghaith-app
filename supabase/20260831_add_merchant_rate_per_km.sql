-- أجرة التوصيل لكل كم يختارها التاجر (ضمن نطاق المنصة).
-- بازار ومطاعم الغيث تبقى على المعادلة الحالية ولا تعتمد على هذا الحقل في سلة البازار.

alter table if exists public.merchant_profiles
  add column if not exists rate_per_km integer;

alter table if exists public.merchant_service_profiles
  add column if not exists rate_per_km integer;

comment on column public.merchant_profiles.rate_per_km is
  'أجرة التوصيل لكل كيلومتر (د.ع) ضمن نطاق المنصة';

comment on column public.merchant_service_profiles.rate_per_km is
  'أجرة التوصيل لكل كيلومتر لكل خدمة (د.ع)';
