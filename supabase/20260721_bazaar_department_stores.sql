-- Three Alghaith Bazaar department merchant accounts (separate phones for cashiers)
-- Run in Supabase SQL editor.
--
-- Phones (international format used by the app):
-- منزلية: 9647844258399 (07844258399)
-- غذائية: 9647844258400 (07844258400)
-- الكفيل: 9647844258477 (07844258477)

-- ---------------------------------------------------------------------------
-- Prerequisites: ensure columns exist on production tables
-- ---------------------------------------------------------------------------
alter table if exists public.app_users
  add column if not exists id uuid;

update public.app_users
set id = gen_random_uuid()
where id is null;

alter table if exists public.merchant_profiles
  add column if not exists is_frozen boolean not null default false;

alter table if exists public.merchant_profiles
  add column if not exists is_bazaar_member boolean not null default false;

alter table if exists public.merchant_profiles
  add column if not exists is_approved boolean not null default false,
  add column if not exists approval_status text not null default 'pending';

alter table if exists public.merchant_profiles
  add column if not exists user_id uuid;

create index if not exists idx_merchant_profiles_frozen
  on public.merchant_profiles (is_frozen)
  where is_frozen = true;

create index if not exists idx_merchant_profiles_bazaar
  on public.merchant_profiles (is_bazaar_member)
  where is_bazaar_member = true;

create index if not exists idx_merchant_profiles_approval_status
  on public.merchant_profiles (approval_status);

-- ---------------------------------------------------------------------------
-- Create / update app users (with uuid id for merchant_profiles.user_id)
-- ---------------------------------------------------------------------------
insert into public.app_users (id, phone, full_name, role, updated_at)
values
  (gen_random_uuid(), '9647844258399', 'كاشير بازار الغيث - المنزلية', 'merchant', now()),
  (gen_random_uuid(), '9647844258400', 'كاشير بازار الغيث - الغذائية', 'merchant', now()),
  (gen_random_uuid(), '9647844258477', 'كاشير بازار الغيث - الكفيل', 'merchant', now())
on conflict (phone) do update
set
  full_name = excluded.full_name,
  role = excluded.role,
  updated_at = now(),
  id = coalesce(public.app_users.id, excluded.id);

-- Backfill any remaining null ids for these phones
update public.app_users
set id = gen_random_uuid()
where phone in ('9647844258399', '9647844258400', '9647844258477')
  and id is null;

-- ---------------------------------------------------------------------------
-- Create / update merchant profiles linked via user_id
-- ---------------------------------------------------------------------------
insert into public.merchant_profiles as mp (
  user_id,
  phone,
  store_name,
  description,
  primary_service_id,
  service_ids,
  active_service_id,
  is_open,
  is_frozen,
  is_approved,
  approval_status,
  is_bazaar_member,
  address,
  updated_at
)
select
  u.id,
  v.phone,
  v.store_name,
  v.description,
  'bazar_ghaith',
  '["bazar_ghaith"]'::jsonb,
  'bazar_ghaith',
  true,
  false,
  true,
  'approved',
  true,
  'مجمع بازار الغيث',
  now()
from (
  values
    ('9647844258399', 'بازار الغيث - قسم المنزلية', 'مواد منزلية — بازار الغيث'),
    ('9647844258400', 'بازار الغيث - قسم الغذائية', 'مواد غذائية — بازار الغيث'),
    ('9647844258477', 'بازار الغيث - قسم الكفيل', 'منتجات الكفيل (مجمدة ومعلبة) — بازار الغيث')
) as v(phone, store_name, description)
join public.app_users u on u.phone = v.phone
on conflict (phone) do update
set
  user_id = coalesce(mp.user_id, excluded.user_id),
  store_name = excluded.store_name,
  description = excluded.description,
  primary_service_id = excluded.primary_service_id,
  service_ids = excluded.service_ids,
  active_service_id = excluded.active_service_id,
  is_open = true,
  is_frozen = false,
  is_approved = true,
  approval_status = 'approved',
  is_bazaar_member = true,
  address = excluded.address,
  updated_at = now();
