-- Per-service merchant profiles: separate data per activity (restaurant, product, professionals, beauty, …)
-- without overwriting other roles on the same phone account.
-- Idempotent: safe to re-run.

-- ── Prerequisites on merchant_profiles (live DB may be missing some columns) ──
ALTER TABLE IF EXISTS public.merchant_profiles
  ADD COLUMN IF NOT EXISTS service_sub_category text,
  ADD COLUMN IF NOT EXISTS restaurant_category text,
  ADD COLUMN IF NOT EXISTS product_sections jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS profile_image_url text,
  ADD COLUMN IF NOT EXISTS profile_image_base64 text,
  ADD COLUMN IF NOT EXISTS professional_category_id text,
  ADD COLUMN IF NOT EXISTS professional_info jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS work_sample_images_base64 jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS doctor_phone text,
  ADD COLUMN IF NOT EXISTS clinic_phone text,
  ADD COLUMN IF NOT EXISTS show_phone_to_customers boolean,
  ADD COLUMN IF NOT EXISTS show_whatsapp_to_customers boolean,
  ADD COLUMN IF NOT EXISTS active_service_id text,
  ADD COLUMN IF NOT EXISTS service_ids jsonb NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS is_approved boolean,
  ADD COLUMN IF NOT EXISTS approval_status text,
  ADD COLUMN IF NOT EXISTS is_open boolean DEFAULT true,
  ADD COLUMN IF NOT EXISTS delivery_fee integer DEFAULT 0,
  ADD COLUMN IF NOT EXISTS delivery_areas text,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();

CREATE TABLE IF NOT EXISTS merchant_service_profiles (
  phone                      TEXT NOT NULL,
  service_id                 TEXT NOT NULL,
  service_sub_category       TEXT NOT NULL DEFAULT '',
  store_name                 TEXT,
  description                TEXT,
  restaurant_category        TEXT,
  professional_category_id   TEXT,
  professional_info          JSONB NOT NULL DEFAULT '{}'::jsonb,
  cover_image_url            TEXT,
  logo_image_url             TEXT,
  profile_image_url          TEXT,
  profile_image_base64       TEXT,
  work_sample_images_base64  JSONB NOT NULL DEFAULT '[]'::jsonb,
  open_time                  TEXT,
  close_time                 TEXT,
  doctor_phone               TEXT,
  clinic_phone               TEXT,
  delivery_fee               INTEGER NOT NULL DEFAULT 0,
  delivery_areas             TEXT,
  product_sections           JSONB NOT NULL DEFAULT '[]'::jsonb,
  show_phone_to_customers      BOOLEAN,
  show_whatsapp_to_customers   BOOLEAN,
  is_approved                BOOLEAN,
  approval_status            TEXT,
  is_open                    BOOLEAN,
  created_at                 TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                 TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (phone, service_id, service_sub_category)
);

CREATE INDEX IF NOT EXISTS idx_merchant_service_profiles_phone
  ON merchant_service_profiles (phone);

CREATE INDEX IF NOT EXISTS idx_merchant_service_profiles_service
  ON merchant_service_profiles (service_id);

-- Backfill: one row per service_id on existing merchant accounts.
INSERT INTO merchant_service_profiles (
  phone,
  service_id,
  service_sub_category,
  store_name,
  description,
  restaurant_category,
  professional_category_id,
  professional_info,
  cover_image_url,
  logo_image_url,
  profile_image_url,
  profile_image_base64,
  work_sample_images_base64,
  open_time,
  close_time,
  doctor_phone,
  clinic_phone,
  delivery_fee,
  delivery_areas,
  product_sections,
  show_phone_to_customers,
  show_whatsapp_to_customers,
  is_approved,
  approval_status,
  is_open,
  updated_at
)
SELECT
  mp.phone,
  svc.service_id,
  CASE
    WHEN svc.service_id = 'beauty' THEN COALESCE(NULLIF(TRIM(mp.service_sub_category), ''), '')
    ELSE ''
  END AS service_sub_category,
  mp.store_name,
  mp.description,
  COALESCE(
    NULLIF(TRIM(mp.restaurant_category), ''),
    CASE
      WHEN svc.service_id = 'restaurant' THEN NULLIF(TRIM(mp.service_sub_category), '')
      ELSE NULL
    END
  ) AS restaurant_category,
  mp.professional_category_id,
  COALESCE(mp.professional_info, '{}'::jsonb),
  mp.cover_image_url,
  mp.logo_image_url,
  mp.profile_image_url,
  mp.profile_image_base64,
  COALESCE(mp.work_sample_images_base64, '[]'::jsonb),
  mp.open_time,
  mp.close_time,
  mp.doctor_phone,
  mp.clinic_phone,
  COALESCE(mp.delivery_fee, 0),
  mp.delivery_areas,
  COALESCE(mp.product_sections, '[]'::jsonb),
  mp.show_phone_to_customers,
  mp.show_whatsapp_to_customers,
  mp.is_approved,
  mp.approval_status,
  mp.is_open,
  COALESCE(mp.updated_at, now())
FROM merchant_profiles mp
CROSS JOIN LATERAL (
  SELECT DISTINCT TRIM(value) AS service_id
  FROM jsonb_array_elements_text(
    CASE
      WHEN mp.service_ids IS NOT NULL
           AND jsonb_typeof(mp.service_ids) = 'array'
           AND jsonb_array_length(mp.service_ids) > 0
        THEN mp.service_ids
      WHEN NULLIF(TRIM(mp.primary_service_id), '') IS NOT NULL
        THEN jsonb_build_array(TRIM(mp.primary_service_id))
      ELSE jsonb_build_array('restaurant')
    END
  ) AS value
  WHERE TRIM(value) <> ''
) svc
WHERE NULLIF(TRIM(mp.phone), '') IS NOT NULL
ON CONFLICT (phone, service_id, service_sub_category) DO NOTHING;

-- Ensure active-service row exists with full data even if service_ids was empty/wrong.
INSERT INTO merchant_service_profiles (
  phone,
  service_id,
  service_sub_category,
  store_name,
  description,
  restaurant_category,
  professional_category_id,
  professional_info,
  cover_image_url,
  logo_image_url,
  profile_image_url,
  profile_image_base64,
  work_sample_images_base64,
  open_time,
  close_time,
  doctor_phone,
  clinic_phone,
  delivery_fee,
  delivery_areas,
  product_sections,
  show_phone_to_customers,
  show_whatsapp_to_customers,
  is_approved,
  approval_status,
  is_open,
  updated_at
)
SELECT
  mp.phone,
  COALESCE(NULLIF(TRIM(mp.active_service_id), ''), NULLIF(TRIM(mp.primary_service_id), ''), 'restaurant'),
  CASE
    WHEN COALESCE(NULLIF(TRIM(mp.active_service_id), ''), mp.primary_service_id) = 'beauty'
      THEN COALESCE(NULLIF(TRIM(mp.service_sub_category), ''), '')
    ELSE ''
  END,
  mp.store_name,
  mp.description,
  COALESCE(
    NULLIF(TRIM(mp.restaurant_category), ''),
    CASE
      WHEN COALESCE(NULLIF(TRIM(mp.active_service_id), ''), mp.primary_service_id) = 'restaurant'
        THEN NULLIF(TRIM(mp.service_sub_category), '')
      ELSE NULL
    END
  ),
  mp.professional_category_id,
  COALESCE(mp.professional_info, '{}'::jsonb),
  mp.cover_image_url,
  mp.logo_image_url,
  mp.profile_image_url,
  mp.profile_image_base64,
  COALESCE(mp.work_sample_images_base64, '[]'::jsonb),
  mp.open_time,
  mp.close_time,
  mp.doctor_phone,
  mp.clinic_phone,
  COALESCE(mp.delivery_fee, 0),
  mp.delivery_areas,
  COALESCE(mp.product_sections, '[]'::jsonb),
  mp.show_phone_to_customers,
  mp.show_whatsapp_to_customers,
  mp.is_approved,
  mp.approval_status,
  mp.is_open,
  COALESCE(mp.updated_at, now())
FROM merchant_profiles mp
WHERE NULLIF(TRIM(mp.phone), '') IS NOT NULL
ON CONFLICT (phone, service_id, service_sub_category) DO UPDATE SET
  store_name = EXCLUDED.store_name,
  description = EXCLUDED.description,
  restaurant_category = EXCLUDED.restaurant_category,
  professional_category_id = EXCLUDED.professional_category_id,
  professional_info = EXCLUDED.professional_info,
  cover_image_url = EXCLUDED.cover_image_url,
  logo_image_url = EXCLUDED.logo_image_url,
  profile_image_url = EXCLUDED.profile_image_url,
  profile_image_base64 = EXCLUDED.profile_image_base64,
  work_sample_images_base64 = EXCLUDED.work_sample_images_base64,
  open_time = EXCLUDED.open_time,
  close_time = EXCLUDED.close_time,
  doctor_phone = EXCLUDED.doctor_phone,
  clinic_phone = EXCLUDED.clinic_phone,
  delivery_fee = EXCLUDED.delivery_fee,
  delivery_areas = EXCLUDED.delivery_areas,
  product_sections = EXCLUDED.product_sections,
  show_phone_to_customers = EXCLUDED.show_phone_to_customers,
  show_whatsapp_to_customers = EXCLUDED.show_whatsapp_to_customers,
  is_approved = EXCLUDED.is_approved,
  approval_status = EXCLUDED.approval_status,
  is_open = EXCLUDED.is_open,
  updated_at = EXCLUDED.updated_at;
