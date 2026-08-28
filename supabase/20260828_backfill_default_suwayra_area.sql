-- تعبئة لمرة واحدة للحسابات القديمة: منطقة افتراضية الصويرة (واسط).
-- لا تغيّر من لديه محافظة/قضاء/منطقة مكتملة مسبقاً.

alter table if exists public.customer_profiles
  add column if not exists governorate text,
  add column if not exists district text,
  add column if not exists locality text;

update public.driver_profiles
set
  profile_payload = coalesce(profile_payload, '{}'::jsonb) || jsonb_build_object(
    'governorate', 'واسط',
    'district', 'الصويرة',
    'locality', 'الصويرة',
    'city', 'الصويرة',
    'area', coalesce(nullif(profile_payload->>'area', ''), 'الصويرة')
  ),
  updated_at = now()
where coalesce(profile_payload->>'governorate', '') = ''
   or coalesce(profile_payload->>'district', '') = ''
   or coalesce(profile_payload->>'locality', '') = '';

update public.courier_profiles
set
  profile_payload = coalesce(profile_payload, '{}'::jsonb) || jsonb_build_object(
    'governorate', 'واسط',
    'district', 'الصويرة',
    'locality', 'الصويرة',
    'city', 'الصويرة',
    'area', coalesce(nullif(profile_payload->>'area', ''), 'الصويرة')
  ),
  updated_at = now()
where coalesce(profile_payload->>'governorate', '') = ''
   or coalesce(profile_payload->>'district', '') = ''
   or coalesce(profile_payload->>'locality', '') = '';

update public.customer_profiles
set
  governorate = coalesce(nullif(governorate, ''), 'واسط'),
  district = coalesce(nullif(district, ''), 'الصويرة'),
  locality = coalesce(nullif(locality, ''), 'الصويرة'),
  address = coalesce(nullif(address, ''), 'الصويرة'),
  updated_at = now()
where coalesce(governorate, '') = ''
   or coalesce(district, '') = ''
   or coalesce(locality, '') = '';
