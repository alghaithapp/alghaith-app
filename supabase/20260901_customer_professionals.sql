-- نشر المهنيين المباشر للزبون: إزالة professionals من service_ids
-- مع الإبقاء على professional_info و professional_category_id للعرض في الدليل.

UPDATE merchant_profiles
SET
  service_ids = COALESCE(
    (
      SELECT jsonb_agg(to_jsonb(TRIM(value)))
      FROM jsonb_array_elements_text(COALESCE(service_ids, '[]'::jsonb)) AS t(value)
      WHERE TRIM(value) <> '' AND TRIM(value) <> 'professionals'
    ),
    '[]'::jsonb
  ),
  updated_at = NOW()
WHERE EXISTS (
  SELECT 1
  FROM jsonb_array_elements_text(COALESCE(service_ids, '[]'::jsonb)) AS t(value)
  WHERE TRIM(value) = 'professionals'
);

-- 2) إن كان النشاط الأساسي مهنيين: انقل لأول خدمة متبقية (primary_service_id NOT NULL)
UPDATE merchant_profiles
SET
  primary_service_id = COALESCE(
    NULLIF(TRIM(service_ids ->> 0), ''),
    'product'
  ),
  active_service_id = COALESCE(
    NULLIF(TRIM(service_ids ->> 0), ''),
    NULLIF(TRIM(active_service_id), ''),
    'product'
  ),
  updated_at = NOW()
WHERE TRIM(COALESCE(primary_service_id, '')) = 'professionals'
   OR TRIM(COALESCE(active_service_id, '')) = 'professionals';

-- علامة الزبون للملفات التي لها بيانات مهنية
UPDATE merchant_profiles
SET
  professional_info = COALESCE(professional_info, '{}'::jsonb) ||
    '{"customer_professional": true, "customerProfessional": true}'::jsonb,
  updated_at = NOW()
WHERE TRIM(COALESCE(professional_category_id, '')) <> ''
   OR TRIM(COALESCE(professional_info->>'name', '')) <> '';
