-- نشر العقارات المباشر للزبون: الإبقاء على كل إعلانات merchant_products
-- مع إزالة خدمة real_estate من حسابات التجار وملء بيانات التواصل للعرض.

-- 1) تواصل الإعلان (اسم/هاتف) حتى تظهر بعد إزالة ملف التاجر من الفلتر
UPDATE merchant_products p
SET
  action_label_en = COALESCE(
    NULLIF(TRIM(p.action_label_en), ''),
    NULLIF(TRIM(p.phone), '')
  ),
  action_label_ar = COALESCE(
    NULLIF(TRIM(p.action_label_ar), ''),
    (
      SELECT NULLIF(TRIM(mp.store_name), '')
      FROM merchant_profiles mp
      WHERE mp.phone = p.phone
      LIMIT 1
    ),
    'عقارات'
  )
WHERE TRIM(COALESCE(p.category, '')) = 'real_estate';

-- 2) إزالة real_estate من service_ids
UPDATE merchant_profiles
SET
  service_ids = COALESCE(
    (
      SELECT jsonb_agg(to_jsonb(TRIM(value)))
      FROM jsonb_array_elements_text(COALESCE(service_ids, '[]'::jsonb)) AS t(value)
      WHERE TRIM(value) <> '' AND TRIM(value) <> 'real_estate'
    ),
    '[]'::jsonb
  ),
  updated_at = NOW()
WHERE EXISTS (
  SELECT 1
  FROM jsonb_array_elements_text(COALESCE(service_ids, '[]'::jsonb)) AS t(value)
  WHERE TRIM(value) = 'real_estate'
);

-- 3) إن كان النشاط الأساسي عقارات: انقل لأول خدمة متبقية أو أوقف كمتجر عقارات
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
WHERE TRIM(COALESCE(primary_service_id, '')) = 'real_estate'
   OR TRIM(COALESCE(active_service_id, '')) = 'real_estate';

-- ملاحظة: لا تُحذف صفوف merchant_products للعقارات — تُدار من «عقاراتي المنشورة» برقم الهاتف.
