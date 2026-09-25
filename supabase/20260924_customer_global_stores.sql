-- التسوق من الخارج كنظام متاجر: متجر + منتجات.
-- المتجر لا يحتاج موافقة الإدارة. كل منتج يحتاج موافقة قبل عرضه.
-- التطبيق يتعامل مع هذه الجداول عبر Backend فقط (service role).

CREATE TABLE IF NOT EXISTS public.customer_global_stores (
  id text PRIMARY KEY,
  owner_phone text NOT NULL REFERENCES public.app_users(phone) ON DELETE CASCADE,
  store_name text NOT NULL,
  store_name_en text,
  description text,
  description_en text,
  address text,
  whatsapp text NOT NULL,
  phone text NOT NULL,
  cover_image_url text,
  logo_image_url text,
  latitude double precision,
  longitude double precision,
  is_open boolean NOT NULL DEFAULT true,
  is_frozen boolean NOT NULL DEFAULT false,
  is_verified boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (owner_phone)
);

CREATE INDEX IF NOT EXISTS idx_customer_global_stores_owner
  ON public.customer_global_stores (owner_phone);
CREATE INDEX IF NOT EXISTS idx_customer_global_stores_visible
  ON public.customer_global_stores (is_frozen, created_at DESC);

COMMENT ON TABLE public.customer_global_stores IS
  'متاجر التسوق من الخارج — تُنشأ من حساب الزبون ولا تحتاج موافقة المتجر.';

DROP TRIGGER IF EXISTS trg_customer_global_stores_updated_at ON public.customer_global_stores;
CREATE TRIGGER trg_customer_global_stores_updated_at
  BEFORE UPDATE ON public.customer_global_stores
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TABLE IF NOT EXISTS public.customer_global_store_products (
  id text PRIMARY KEY,
  store_id text NOT NULL REFERENCES public.customer_global_stores(id) ON DELETE CASCADE,
  owner_phone text NOT NULL REFERENCES public.app_users(phone) ON DELETE CASCADE,
  name_ar text NOT NULL,
  name_en text,
  description_ar text,
  description_en text,
  price numeric NOT NULL DEFAULT 0 CHECK (price >= 0),
  category text NOT NULL DEFAULT 'global_shopping',
  sub_category text NOT NULL DEFAULT 'global_abroad',
  image text NOT NULL DEFAULT '',
  image_url text,
  image_base64 text,
  gallery_images_base64 jsonb NOT NULL DEFAULT '[]'::jsonb,
  video_url text,
  is_available boolean NOT NULL DEFAULT true,
  stock_quantity integer,
  is_approved boolean NOT NULL DEFAULT false,
  approval_status text NOT NULL DEFAULT 'pending',
  rejection_message_ar text,
  rejected_at timestamptz,
  times_ordered integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_customer_global_store_products_store
  ON public.customer_global_store_products (store_id);
CREATE INDEX IF NOT EXISTS idx_customer_global_store_products_owner
  ON public.customer_global_store_products (owner_phone);
CREATE INDEX IF NOT EXISTS idx_customer_global_store_products_approval
  ON public.customer_global_store_products (approval_status, is_approved, created_at);
CREATE INDEX IF NOT EXISTS idx_customer_global_store_products_visible
  ON public.customer_global_store_products (store_id, is_approved, is_available);

COMMENT ON TABLE public.customer_global_store_products IS
  'منتجات متاجر التسوق من الخارج — تحتاج موافقة الإدارة قبل العرض.';

DROP TRIGGER IF EXISTS trg_customer_global_store_products_updated_at
  ON public.customer_global_store_products;
CREATE TRIGGER trg_customer_global_store_products_updated_at
  BEFORE UPDATE ON public.customer_global_store_products
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- لا تُمنح صلاحيات مباشرة لـ anon / authenticated؛ كل الوصول يتم عبر Node/Backend.
ALTER TABLE public.customer_global_stores ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_global_store_products ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.customer_global_stores FROM anon, authenticated;
REVOKE ALL ON TABLE public.customer_global_store_products FROM anon, authenticated;
