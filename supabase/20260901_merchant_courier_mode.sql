-- Merchant courier mode: public (platform pool) vs private (store-linked fleet).
-- No time-based escalation: private orders stay private until a linked courier
-- accepts or admin/merchant intervenes.

ALTER TABLE public.merchant_profiles
  ADD COLUMN IF NOT EXISTS courier_mode text NOT NULL DEFAULT 'public';

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conname = 'merchant_profiles_courier_mode_check'
  ) THEN
    ALTER TABLE public.merchant_profiles
      ADD CONSTRAINT merchant_profiles_courier_mode_check
      CHECK (courier_mode IN ('public', 'private'));
  END IF;
END $$;

COMMENT ON COLUMN public.merchant_profiles.courier_mode IS
  'public = platform courier+driver pool; private = approved merchant_couriers only';

CREATE INDEX IF NOT EXISTS idx_merchant_profiles_courier_mode
  ON public.merchant_profiles (courier_mode);

UPDATE public.merchant_profiles
SET courier_mode = 'public'
WHERE courier_mode IS NULL OR btrim(courier_mode) = '';

CREATE TABLE IF NOT EXISTS public.merchant_couriers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  merchant_phone text NOT NULL
    REFERENCES public.app_users(phone) ON DELETE CASCADE,
  courier_phone text NOT NULL
    REFERENCES public.app_users(phone) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'approved', 'rejected', 'removed')),
  invited_by text NOT NULL DEFAULT 'merchant'
    CHECK (invited_by IN ('merchant', 'courier', 'admin')),
  display_name text,
  note text,
  approved_at timestamptz,
  rejected_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (merchant_phone, courier_phone)
);

CREATE INDEX IF NOT EXISTS idx_merchant_couriers_merchant_status
  ON public.merchant_couriers (merchant_phone, status);

CREATE INDEX IF NOT EXISTS idx_merchant_couriers_courier_status
  ON public.merchant_couriers (courier_phone, status);

DROP TRIGGER IF EXISTS trg_merchant_couriers_updated_at ON public.merchant_couriers;
CREATE TRIGGER trg_merchant_couriers_updated_at
  BEFORE UPDATE ON public.merchant_couriers
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.merchant_couriers ENABLE ROW LEVEL SECURITY;
