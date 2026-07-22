-- Three Alghaith Bazaar department merchant accounts (separate phones for cashiers)
-- Run in Supabase SQL editor after barcode migration.

-- Phones (international format used by the app):
-- منزلية: 9647701001001
-- غذائية: 9647701001002
-- الكفيل: 9647701001003

insert into public.app_users (phone, full_name, role, updated_at)
values
  ('9647701001001', 'كاشير بازار الغيث - المنزلية', 'merchant', now()),
  ('9647701001002', 'كاشير بازار الغيث - الغذائية', 'merchant', now()),
  ('9647701001003', 'كاشير بازار الغيث - الكفيل', 'merchant', now())
on conflict (phone) do update
set
  full_name = excluded.full_name,
  role = excluded.role,
  updated_at = now();

insert into public.merchant_profiles as mp (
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
values
  (
    '9647701001001',
    'بازار الغيث - قسم المنزلية',
    'مواد منزلية — بازار الغيث',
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
  ),
  (
    '9647701001002',
    'بازار الغيث - قسم الغذائية',
    'مواد غذائية — بازار الغيث',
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
  ),
  (
    '9647701001003',
    'بازار الغيث - قسم الكفيل',
    'منتجات الكفيل (مجمدة ومعلبة) — بازار الغيث',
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
  )
on conflict (phone) do update
set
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
