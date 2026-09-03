-- إصلاح إشعار «تاجر جديد» الخاطئ: الطبيب/المهني/الكوفي كان يُصنَّف «تاجر»
-- لأن trigger يُطلق على كل إدراج في merchant_profiles دون فحص نوع الخدمة.
--
-- الصق المحتوى كاملاً في Supabase → SQL Editor ثم Run.

CREATE OR REPLACE FUNCTION public.notify_admin_new_merchant()
RETURNS TRIGGER AS $$
DECLARE
  v_type  TEXT;
  v_title TEXT;
  v_body  TEXT;
BEGIN
  -- تصنيف حسب الخدمة الأساسية المخزّنة في merchant_profiles
  CASE
    WHEN NEW.primary_service_id IN ('professionals', 'beauty') THEN
      v_type  := 'new_professional';
      v_title := 'مهني جديد';
      v_body  := 'مهني/طبيب جديد سجل في المنصة: ' || COALESCE(NEW.store_name, 'غير معروف');
    WHEN NEW.primary_service_id = 'real_estate' THEN
      v_type  := 'new_real_estate';
      v_title := 'إعلان عقار جديد';
      v_body  := 'إعلان عقار جديد سجل في المنصة: ' || COALESCE(NEW.store_name, 'غير معروف');
    WHEN NEW.primary_service_id IN ('tourism', 'offers', 'used') THEN
      v_type  := 'new_listing';
      v_title := 'تسجيل جديد';
      v_body  := 'تسجيل جديد على المنصة: ' || COALESCE(NEW.store_name, 'غير معروف');
    ELSE
      -- product / restaurant / bazar_ghaith وغيرها = تاجر فعلي
      v_type  := 'new_merchant';
      v_title := 'تاجر جديد';
      v_body  := 'تاجر جديد سجل في المنصة: ' || COALESCE(NEW.store_name, 'غير معروف');
  END CASE;

  INSERT INTO public.admin_notifications (type, title, body, data)
  VALUES (
    v_type,
    v_title,
    v_body,
    jsonb_build_object('phone', NEW.phone, 'merchantPhone', NEW.phone)
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- إن وُجد trigger قديم بأي اسم على merchant_profiles يُستبدل:
DROP TRIGGER IF EXISTS trg_admin_notify_merchant_insert ON public.merchant_profiles;
DROP TRIGGER IF EXISTS trg_admin_notify_new_merchant ON public.merchant_profiles;
CREATE TRIGGER trg_admin_notify_merchant_insert
  AFTER INSERT ON public.merchant_profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.notify_admin_new_merchant();
