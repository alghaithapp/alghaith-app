-- ملف مهني لكل تخصص: نقل بيانات الزبون إلى merchant_service_profiles
-- (phone + service_id=professionals + service_sub_category=professional_category_id)

INSERT INTO public.merchant_service_profiles (
  phone,
  service_id,
  service_sub_category,
  store_name,
  description,
  professional_category_id,
  professional_info,
  profile_image_base64,
  work_sample_images_base64,
  open_time,
  close_time,
  is_approved,
  approval_status,
  is_open,
  created_at,
  updated_at
)
SELECT
  mp.phone,
  'professionals',
  TRIM(mp.professional_category_id),
  COALESCE(NULLIF(TRIM(mp.professional_info->>'name'), ''), NULLIF(TRIM(mp.store_name), '')),
  COALESCE(NULLIF(TRIM(mp.description), ''), NULLIF(TRIM(mp.professional_info->>'description'), '')),
  TRIM(mp.professional_category_id),
  COALESCE(mp.professional_info, '{}'::jsonb) ||
    '{"customer_professional": true, "customerProfessional": true}'::jsonb,
  COALESCE(
    NULLIF(TRIM(mp.profile_image_base64), ''),
    NULLIF(TRIM(mp.profile_image_url), ''),
    NULLIF(TRIM(mp.professional_info->>'profileImageBase64'), '')
  ),
  COALESCE(mp.work_sample_images_base64, '[]'::jsonb),
  COALESCE(
    NULLIF(TRIM(mp.open_time::text), ''),
    NULLIF(TRIM(mp.professional_info->>'openTime'), '')
  ),
  COALESCE(
    NULLIF(TRIM(mp.close_time::text), ''),
    NULLIF(TRIM(mp.professional_info->>'closeTime'), '')
  ),
  COALESCE(mp.is_approved, false),
  COALESCE(NULLIF(TRIM(mp.approval_status), ''), 'pending'),
  COALESCE(mp.is_open, true),
  COALESCE(mp.updated_at, NOW()),
  COALESCE(mp.updated_at, NOW())
FROM public.merchant_profiles mp
WHERE TRIM(COALESCE(mp.professional_category_id, '')) <> ''
  AND (
    COALESCE(mp.professional_info->>'customer_professional', 'false') = 'true'
    OR COALESCE(mp.professional_info->>'customerProfessional', 'false') = 'true'
    OR NOT EXISTS (
      SELECT 1
      FROM jsonb_array_elements_text(COALESCE(mp.service_ids, '[]'::jsonb)) AS t(value)
      WHERE TRIM(value) = 'professionals'
    )
  )
ON CONFLICT (phone, service_id, service_sub_category) DO UPDATE SET
  store_name = EXCLUDED.store_name,
  description = EXCLUDED.description,
  professional_category_id = EXCLUDED.professional_category_id,
  professional_info = EXCLUDED.professional_info,
  profile_image_base64 = EXCLUDED.profile_image_base64,
  work_sample_images_base64 = EXCLUDED.work_sample_images_base64,
  open_time = EXCLUDED.open_time,
  close_time = EXCLUDED.close_time,
  is_approved = EXCLUDED.is_approved,
  approval_status = EXCLUDED.approval_status,
  is_open = EXCLUDED.is_open,
  updated_at = NOW();
