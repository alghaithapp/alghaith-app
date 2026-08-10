-- إصلاح خطأ atomic_set_driver_online:
-- "there is no unique or exclusion constraint matching the ON CONFLICT specification"
--
-- السبب: جدولا driver_profiles و taxi_driver_status لا يوجد بهما قيد فريد
-- على عمود phone، لذلك يفشل ON CONFLICT (phone) داخل الدالة الذرية.
-- النتيجة: تحديث حالة "متصل/غير متصل" لا يعمل عبر الدالة، ويبقى السائق
-- عالقاً في "غير متصل" ويؤخر ظهور الطلبات.
--
-- التشغيل: Supabase → SQL Editor → الصق → Run (مرة واحدة فقط).

-- ── 1) أمان: إزالة أي صفوف مكررة (إن وُجدت) مع الاحتفاظ بالأحدث ──
DELETE FROM public.driver_profiles a
USING public.driver_profiles b
WHERE a.phone = b.phone
  AND (a.updated_at < b.updated_at OR (a.updated_at = b.updated_at AND a.ctid < b.ctid));

DELETE FROM public.taxi_driver_status a
USING public.taxi_driver_status b
WHERE a.phone = b.phone
  AND (a.updated_at < b.updated_at OR (a.updated_at = b.updated_at AND a.ctid < b.ctid));

-- ── 2) إضافة القيد الفريد على driver_profiles.phone (إن لم يوجد) ──
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_index i
    JOIN pg_class t ON t.oid = i.indrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = ANY(i.indkey)
    WHERE n.nspname = 'public'
      AND t.relname = 'driver_profiles'
      AND a.attname = 'phone'
      AND i.indisunique
  ) THEN
    ALTER TABLE public.driver_profiles
      ADD CONSTRAINT driver_profiles_phone_key UNIQUE (phone);
  END IF;
END;
$$;

-- ── 3) إضافة القيد الفريد على taxi_driver_status.phone (إن لم يوجد) ──
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_index i
    JOIN pg_class t ON t.oid = i.indrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = ANY(i.indkey)
    WHERE n.nspname = 'public'
      AND t.relname = 'taxi_driver_status'
      AND a.attname = 'phone'
      AND i.indisunique
  ) THEN
    ALTER TABLE public.taxi_driver_status
      ADD CONSTRAINT taxi_driver_status_phone_key UNIQUE (phone);
  END IF;
END;
$$;
