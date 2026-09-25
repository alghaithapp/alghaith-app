-- التحقق اليدوي من رقم متجر التسوق من الخارج.
-- لا يتم إرسال الكود إلى OTPIQ؛ يولده Backend ويصل إلى لوحة الإدارة فقط.
-- يجب تنفيذ هذا الملف بعد migration 20260924_customer_global_stores.sql.

CREATE TABLE IF NOT EXISTS public.customer_global_store_phone_verifications (
  id text PRIMARY KEY,
  store_id text NOT NULL
    REFERENCES public.customer_global_stores(id)
    ON DELETE CASCADE,
  phone text NOT NULL,
  code_ciphertext text NOT NULL,
  code_last4 char(4),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'verified', 'expired')),
  attempts integer NOT NULL DEFAULT 0,
  expires_at timestamptz NOT NULL,
  sent_at timestamptz,
  verified_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.customer_global_stores
  ADD COLUMN IF NOT EXISTS phone_verification_status text NOT NULL DEFAULT 'pending';

ALTER TABLE public.customer_global_stores
  ADD COLUMN IF NOT EXISTS phone_verified_at timestamptz;

CREATE INDEX IF NOT EXISTS idx_global_store_phone_verifications_pending
  ON public.customer_global_store_phone_verifications (status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_global_store_phone_verifications_store
  ON public.customer_global_store_phone_verifications (store_id, created_at DESC);

COMMENT ON TABLE public.customer_global_store_phone_verifications IS
  'طلبات التحقق اليدوي من أرقام المتاجر؛ الكود مشفّر ولا يظهر إلا للأدمن.';

DROP TRIGGER IF EXISTS trg_global_store_phone_verifications_updated_at
  ON public.customer_global_store_phone_verifications;

CREATE TRIGGER trg_global_store_phone_verifications_updated_at
BEFORE UPDATE ON public.customer_global_store_phone_verifications
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.customer_global_store_phone_verifications
  ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.customer_global_store_phone_verifications
  FROM anon, authenticated;
