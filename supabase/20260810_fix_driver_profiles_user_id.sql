-- إصلاح الخطأ التالي بعد إضافة القيد الفريد:
-- "null value in column user_id of relation driver_profiles violates not-null constraint"
--
-- السبب: عمود user_id في driver_profiles مقيّد بـ NOT NULL في الإنتاج، بينما
-- الدالة atomic_set_driver_online تُنشئ صفاً جديداً (سائق بلا سجل سابق) دون
-- تعيين user_id → فشل الحفظ → يبقى السائق "غير متصل".
--
-- التشغيل: Supabase → SQL Editor → الصق → Run (مرة واحدة فقط).

-- ── 1) السماح بقيمة فارغة لـ user_id (الـ Backend يربطه عند التوفر) ──
ALTER TABLE public.driver_profiles
  ALTER COLUMN user_id DROP NOT NULL;

-- ── 2) إعادة بناء الدالة لتحدد user_id من app_users عند الإنشاء ──
CREATE OR REPLACE FUNCTION public.atomic_set_driver_online(p_phone TEXT, p_is_online BOOLEAN)
RETURNS JSONB
SECURITY DEFINER
LANGUAGE plpgsql
AS $$
DECLARE
  v_profile JSONB;
  v_user_id UUID;
BEGIN
  v_profile := COALESCE(
    (SELECT profile_payload FROM driver_profiles WHERE phone = p_phone),
    '{}'::JSONB
  );
  v_profile := jsonb_set(v_profile, '{available}', to_jsonb(p_is_online));
  v_profile := jsonb_set(v_profile, '{updatedAt}', to_jsonb(NOW()));

  SELECT id INTO v_user_id FROM app_users WHERE phone = p_phone;

  INSERT INTO driver_profiles (
    phone, available, profile_payload, updated_at, user_id
  )
  VALUES (
    p_phone, p_is_online, v_profile, NOW(), v_user_id
  )
  ON CONFLICT (phone)
  DO UPDATE SET
    available = p_is_online,
    profile_payload = v_profile,
    updated_at = NOW();

  INSERT INTO taxi_driver_status (phone, is_online, updated_at)
  VALUES (p_phone, p_is_online, NOW())
  ON CONFLICT (phone)
  DO UPDATE SET is_online = p_is_online, updated_at = NOW();

  RETURN jsonb_build_object('success', true, 'phone', p_phone, 'is_online', p_is_online);
END;
$$;
