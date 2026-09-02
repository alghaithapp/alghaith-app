-- نشر الصيدليات من حساب الزبون (مستقل عن تسجيل التاجر).

CREATE TABLE IF NOT EXISTS public.customer_pharmacy_profiles (
  id text PRIMARY KEY,
  owner_phone text NOT NULL UNIQUE,
  store_name text NOT NULL,
  description text,
  address text,
  whatsapp text,
  clinic_phone text,
  open_time text,
  close_time text,
  latitude double precision,
  longitude double precision,
  cover_image_url text,
  logo_image_url text,
  profile_image_base64 text,
  is_open boolean DEFAULT true,
  is_approved boolean DEFAULT false,
  approval_status text DEFAULT 'pending',
  is_frozen boolean DEFAULT false,
  rejection_message_ar text,
  rejected_at timestamptz,
  legacy_phone text,
  migrated_from text DEFAULT 'merchant_profiles',
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_customer_pharmacy_owner
  ON public.customer_pharmacy_profiles (owner_phone);
CREATE INDEX IF NOT EXISTS idx_customer_pharmacy_approval
  ON public.customer_pharmacy_profiles (is_approved, approval_status);

COMMENT ON TABLE public.customer_pharmacy_profiles IS
  'صيدليات منشورة من حساب الزبون — مستقلة عن مسار تسجيل التاجر';
