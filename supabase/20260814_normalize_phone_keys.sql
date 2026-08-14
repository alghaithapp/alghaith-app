-- 20260814_normalize_phone_keys.sql
-- توحيد صيغة أرقام الهواتف إلى +964 (الصيغة الكنسية) في الجداول المعنية بالإشعارات
-- حتى يتطابق تخزين device_tokens مع driver_locations دائماً ولا يفشل البحث عن التوكن.
-- آمن لإعادة التشغيل (idempotent). يُنصح بأخذ نسخة احتياطية قبل التنفيذ.
--
-- ملاحظة: driver_locations لا يحتوي عمود id (مفتاحه الأساسي phone)،
-- لذلك نستخدم ctid كمعرّف صف فريد في عمليات الحذف — يعمل على أي جدول.

-- 1) حذف التكرارات لنفس الرقم (بغض النظر عن الصيغة) مع الإبقاء على الأحدث.
--    يجب أن يتم قبل التوحيد حتى لا يكسر قيود uniqueness عند التحديث.
DELETE FROM device_tokens a
USING device_tokens b
WHERE a.ctid <> b.ctid
  AND right(regexp_replace(a.phone, '[^0-9]', '', 'g'), 10)
      = right(regexp_replace(b.phone, '[^0-9]', '', 'g'), 10)
  AND a.token = b.token
  AND (a.updated_at < b.updated_at
       OR (a.updated_at = b.updated_at AND a.ctid > b.ctid));

DELETE FROM driver_locations a
USING driver_locations b
WHERE a.ctid <> b.ctid
  AND right(regexp_replace(a.phone, '[^0-9]', '', 'g'), 10)
      = right(regexp_replace(b.phone, '[^0-9]', '', 'g'), 10)
  AND (a.updated_at < b.updated_at
       OR (a.updated_at = b.updated_at AND a.ctid > b.ctid));

-- 2) دالة توحيد الصيغة: أي صيغة (+964 / 964 / 07 / 7...) تصبح +964 + آخر 10 أرقام.
CREATE OR REPLACE FUNCTION normalize_phone_key(p text) RETURNS text AS $$
DECLARE
  digits text;
BEGIN
  IF p IS NULL OR btrim(p) = '' THEN RETURN p; END IF;
  digits := regexp_replace(p, '[^0-9]', '', 'g');
  IF length(digits) < 10 THEN RETURN btrim(p); END IF;
  RETURN '+964' || right(digits, 10);
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- 3) توحيد الصيغة في device_tokens.
--    نحدّث فقط إذا كانت الصيغة الكنسية موجودة في app_users (إن وُجد الجدول)
--    حتى لا نخالف الـ Foreign Key (phone -> app_users.phone).
DO $$
BEGIN
  IF to_regclass('public.app_users') IS NOT NULL THEN
    UPDATE device_tokens
    SET phone = normalize_phone_key(phone)
    WHERE phone IS NOT NULL
      AND phone <> normalize_phone_key(phone)
      AND EXISTS (
        SELECT 1 FROM app_users
        WHERE phone = normalize_phone_key(device_tokens.phone)
      );
  ELSE
    UPDATE device_tokens
    SET phone = normalize_phone_key(phone)
    WHERE phone IS NOT NULL AND phone <> normalize_phone_key(phone);
  END IF;
END $$;

-- 4) توحيد الصيغة في driver_locations (نفس الحماية من الـ Foreign Key).
DO $$
BEGIN
  IF to_regclass('public.app_users') IS NOT NULL THEN
    UPDATE driver_locations
    SET phone = normalize_phone_key(phone)
    WHERE phone IS NOT NULL
      AND phone <> normalize_phone_key(phone)
      AND EXISTS (
        SELECT 1 FROM app_users
        WHERE phone = normalize_phone_key(driver_locations.phone)
      );
  ELSE
    UPDATE driver_locations
    SET phone = normalize_phone_key(phone)
    WHERE phone IS NOT NULL AND phone <> normalize_phone_key(phone);
  END IF;
END $$;

-- 5) فهارس بحث سريع إن لم تكن موجودة.
CREATE INDEX IF NOT EXISTS idx_device_tokens_phone ON device_tokens(phone);
CREATE INDEX IF NOT EXISTS idx_driver_locations_phone ON driver_locations(phone);
