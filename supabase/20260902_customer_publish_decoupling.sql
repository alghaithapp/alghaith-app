-- فصل نشر الزبون عن حساب التاجر (بدون حذف بيانات قديمة).
-- الجداول الجديدة تستقبل النسخ؛ merchant_* تبقى أرشيفاً حياً حتى موافقة لاحقة.

-- ═══════════════════════════════════════════════════════════════════════════
-- 1) إعلانات الزبون: عقارات / مستعمل / عروض
-- ═══════════════════════════════════════════════════════════════════════════
CREATE TABLE IF NOT EXISTS public.customer_listings (
  id text PRIMARY KEY,
  domain text NOT NULL CHECK (domain IN ('real_estate', 'used', 'offers')),
  owner_phone text NOT NULL,
  category text NOT NULL,
  service_id text,
  sub_category text,
  listing_mode text,
  name_ar text,
  name_en text,
  description_ar text,
  description_en text,
  price numeric DEFAULT 0,
  is_available boolean DEFAULT true,
  stock_quantity integer,
  image text,
  image_url text,
  image_base64 text,
  gallery_images_base64 jsonb,
  video_url text,
  action_label_en text,
  action_label_ar text,
  neighborhood text,
  facade text,
  floor_count integer,
  area_square_meter numeric,
  prep_minutes integer,
  available_until timestamptz,
  is_approved boolean DEFAULT false,
  approval_status text DEFAULT 'pending',
  rejection_message_ar text,
  rejected_at timestamptz,
  merchant_user_id uuid,
  legacy_id text,
  migrated_from text DEFAULT 'merchant_products',
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_customer_listings_domain
  ON public.customer_listings (domain);
CREATE INDEX IF NOT EXISTS idx_customer_listings_owner_phone
  ON public.customer_listings (owner_phone);
CREATE INDEX IF NOT EXISTS idx_customer_listings_category
  ON public.customer_listings (category);
CREATE INDEX IF NOT EXISTS idx_customer_listings_listing_mode
  ON public.customer_listings (listing_mode);
CREATE INDEX IF NOT EXISTS idx_customer_listings_approval
  ON public.customer_listings (is_approved, approval_status);
CREATE INDEX IF NOT EXISTS idx_customer_listings_available_until
  ON public.customer_listings (available_until);

COMMENT ON TABLE public.customer_listings IS
  'إعلانات الزبون المستقلة عن merchant_products (عقارات/مستعمل/عروض)';

-- ═══════════════════════════════════════════════════════════════════════════
-- 2) ملفات المهنيين
-- ═══════════════════════════════════════════════════════════════════════════
CREATE TABLE IF NOT EXISTS public.customer_professional_profiles (
  id text PRIMARY KEY,
  owner_phone text NOT NULL,
  profession_id text NOT NULL,
  store_name text,
  description text,
  address text,
  open_time text,
  close_time text,
  whatsapp text,
  latitude double precision,
  longitude double precision,
  cover_image_url text,
  logo_image_url text,
  profile_image_base64 text,
  professional_info jsonb DEFAULT '{}'::jsonb,
  is_open boolean DEFAULT true,
  is_approved boolean DEFAULT false,
  approval_status text DEFAULT 'pending',
  is_frozen boolean DEFAULT false,
  rejection_message_ar text,
  rejected_at timestamptz,
  legacy_id text,
  migrated_from text DEFAULT 'merchant_service_profiles',
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  UNIQUE (owner_phone, profession_id)
);

CREATE INDEX IF NOT EXISTS idx_customer_professional_owner
  ON public.customer_professional_profiles (owner_phone);
CREATE INDEX IF NOT EXISTS idx_customer_professional_profession
  ON public.customer_professional_profiles (profession_id);
CREATE INDEX IF NOT EXISTS idx_customer_professional_approval
  ON public.customer_professional_profiles (is_approved, approval_status);

COMMENT ON TABLE public.customer_professional_profiles IS
  'ملفات المهنيين من نشر الزبون — مستقلة عن merchant_service_profiles';

-- ═══════════════════════════════════════════════════════════════════════════
-- 3) مطاعم / كوفيات + منيو
-- ═══════════════════════════════════════════════════════════════════════════
CREATE TABLE IF NOT EXISTS public.customer_restaurant_profiles (
  id text PRIMARY KEY,
  owner_phone text NOT NULL UNIQUE,
  store_name text NOT NULL,
  description text,
  address text,
  restaurant_category text,
  restaurant_cuisine text,
  service_sub_category text,
  whatsapp text,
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

CREATE INDEX IF NOT EXISTS idx_customer_restaurant_owner
  ON public.customer_restaurant_profiles (owner_phone);
CREATE INDEX IF NOT EXISTS idx_customer_restaurant_category
  ON public.customer_restaurant_profiles (restaurant_category);
CREATE INDEX IF NOT EXISTS idx_customer_restaurant_approval
  ON public.customer_restaurant_profiles (is_approved, approval_status);

CREATE TABLE IF NOT EXISTS public.customer_restaurant_products (
  id text PRIMARY KEY,
  restaurant_id text REFERENCES public.customer_restaurant_profiles(id) ON DELETE CASCADE,
  owner_phone text NOT NULL,
  name_ar text,
  name_en text,
  description_ar text,
  description_en text,
  price numeric DEFAULT 0,
  category text DEFAULT 'restaurant',
  service_id text DEFAULT 'restaurant',
  sub_category text,
  section_id text,
  is_available boolean DEFAULT true,
  stock_quantity integer,
  image text,
  image_url text,
  image_base64 text,
  is_approved boolean DEFAULT false,
  approval_status text DEFAULT 'pending',
  rejection_message_ar text,
  rejected_at timestamptz,
  times_ordered integer DEFAULT 0,
  legacy_id text,
  migrated_from text DEFAULT 'merchant_products',
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_customer_restaurant_products_owner
  ON public.customer_restaurant_products (owner_phone);
CREATE INDEX IF NOT EXISTS idx_customer_restaurant_products_restaurant
  ON public.customer_restaurant_products (restaurant_id);
CREATE INDEX IF NOT EXISTS idx_customer_restaurant_products_approval
  ON public.customer_restaurant_products (is_approved, approval_status);

COMMENT ON TABLE public.customer_restaurant_profiles IS
  'ملفات المطاعم/الكوفيات من نشر الزبون — مستقلة عن merchant_profiles';
COMMENT ON TABLE public.customer_restaurant_products IS
  'منيو المطاعم المنشور من الزبون — مستقلة عن merchant_products';
