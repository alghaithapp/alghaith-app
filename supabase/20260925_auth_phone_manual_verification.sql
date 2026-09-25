-- أكواد دخول يدوية للأرقام المحلية التي تبدأ بـ 09.
-- لا يتم إرسال هذه الأرقام إلى OTPIQ؛ يعرض الكود في لوحة الإدارة
-- ويرسله الأدمن لصاحب الرقم يدوياً.

CREATE TABLE IF NOT EXISTS public.auth_phone_verification_requests (
  id text PRIMARY KEY,
  phone text NOT NULL,
  phone_display text,
  channel text NOT NULL DEFAULT 'sms',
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

CREATE INDEX IF NOT EXISTS idx_auth_phone_verifications_pending
  ON public.auth_phone_verification_requests (status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_auth_phone_verifications_phone
  ON public.auth_phone_verification_requests (phone, created_at DESC);

COMMENT ON TABLE public.auth_phone_verification_requests IS
  'طلبات أكواد الدخول اليدوية للأرقام المحلية التي تبدأ بـ 09.';

DROP TRIGGER IF EXISTS trg_auth_phone_verifications_updated_at
  ON public.auth_phone_verification_requests;

CREATE TRIGGER trg_auth_phone_verifications_updated_at
BEFORE UPDATE ON public.auth_phone_verification_requests
FOR EACH ROW
EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.auth_phone_verification_requests
  ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.auth_phone_verification_requests
  FROM anon, authenticated;

SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public'
  AND table_name = 'auth_phone_verification_requests';
