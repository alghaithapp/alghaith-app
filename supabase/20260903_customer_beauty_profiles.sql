-- تعميم نشر الصحة والجمال من حساب الزبون (كل التخصصات، ليس الصيدلية فقط).

ALTER TABLE public.customer_pharmacy_profiles
  ADD COLUMN IF NOT EXISTS service_sub_category text DEFAULT 'صيدلية';

ALTER TABLE public.customer_pharmacy_profiles
  ADD COLUMN IF NOT EXISTS beauty_meta jsonb DEFAULT '{}'::jsonb;

UPDATE public.customer_pharmacy_profiles
SET service_sub_category = 'صيدلية'
WHERE service_sub_category IS NULL OR btrim(service_sub_category) = '';

-- السماح بأكثر من منشور لكل هاتف (تخصص مختلف لكل صف)
ALTER TABLE public.customer_pharmacy_profiles
  DROP CONSTRAINT IF EXISTS customer_pharmacy_profiles_owner_phone_key;

CREATE UNIQUE INDEX IF NOT EXISTS idx_customer_beauty_owner_sub
  ON public.customer_pharmacy_profiles (owner_phone, service_sub_category);

CREATE INDEX IF NOT EXISTS idx_customer_beauty_sub
  ON public.customer_pharmacy_profiles (service_sub_category);

COMMENT ON COLUMN public.customer_pharmacy_profiles.service_sub_category IS
  'تخصص الصحة والجمال: صيدلية / أطباء وعيادات / مختبرات طبية / صالون نسائي / صالون رجالي';
COMMENT ON COLUMN public.customer_pharmacy_profiles.beauty_meta IS
  'حقول إضافية (تخصصات الطبيب، أيام الدوام، …)';
