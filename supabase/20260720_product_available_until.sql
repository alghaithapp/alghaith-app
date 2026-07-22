-- مدة انتهاء عروض المنتجات (category = offers)
ALTER TABLE merchant_products
  ADD COLUMN IF NOT EXISTS available_until timestamptz;

CREATE INDEX IF NOT EXISTS idx_merchant_products_offers_expiry
  ON merchant_products (available_until)
  WHERE category = 'offers' AND available_until IS NOT NULL;
