-- إصلاح atomic_approve_driver: كانت الدالة تنفذ INSERT بدون user_id
-- بينما عمود driver_profiles.user_id هو NOT NULL → يفشل رفض/قبول السائق
-- من لوحة الإدارة بـ "null value in column user_id violates not-null constraint".
--
-- التشغيل: الصق المحتوى كاملاً في Supabase SQL Editor ثم Run.

CREATE OR REPLACE FUNCTION atomic_approve_driver(p_phone TEXT, p_approved BOOLEAN)
RETURNS JSONB
SECURITY DEFINER
LANGUAGE plpgsql
AS $$
DECLARE
  v_status   TEXT;
  v_profile  JSONB;
  v_user_id  UUID;
BEGIN
  v_status := CASE WHEN p_approved THEN 'approved' ELSE 'pending' END;

  v_profile := COALESCE(
    (SELECT profile_payload FROM driver_profiles WHERE phone = p_phone),
    '{}'::JSONB
  );
  v_profile := jsonb_set(v_profile, '{isApproved}', to_jsonb(p_approved));
  v_profile := jsonb_set(v_profile, '{approvalStatus}', to_jsonb(v_status));
  IF p_approved THEN
    v_profile := v_profile - 'rejectionReasonKey' - 'rejectionMessageAr' - 'rejectedAt';
  END IF;

  -- ربط user_id من app_users (العمود NOT NULL في driver_profiles).
  -- نجرب الصيغ المختلفة للرقم: +964… , 964… , 07… , بدون مفتاح.
  SELECT id INTO v_user_id
  FROM app_users
  WHERE phone IN (
    p_phone,
    replace(p_phone, '+', ''),
    '0' || right(regexp_replace(p_phone, '[^0-9]', '', 'g'), 9),
    right(regexp_replace(p_phone, '[^0-9]', '', 'g'), 9)
  )
  LIMIT 1;

  INSERT INTO driver_profiles (
    phone, user_id, approval_status, is_approved, profile_payload, updated_at
  )
  VALUES (
    p_phone, v_user_id, v_status, p_approved, v_profile, NOW()
  )
  ON CONFLICT (phone)
  DO UPDATE SET
    user_id          = COALESCE(EXCLUDED.user_id, driver_profiles.user_id),
    approval_status  = v_status,
    is_approved      = p_approved,
    profile_payload  = v_profile,
    updated_at       = NOW();

  RETURN jsonb_build_object('success', true, 'phone', p_phone, 'approved', p_approved);
END;
$$;
