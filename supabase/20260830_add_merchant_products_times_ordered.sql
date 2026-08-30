-- إضافة عدّاد طلبات حقيقي لمنتجات المتاجر/المطاعم لقسم «الأكثر طلباً».
-- يُحدَّث تلقائياً عند إنشاء طلب زبون يحتوي المنتج.

ALTER TABLE merchant_products
  ADD COLUMN IF NOT EXISTS times_ordered bigint NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS idx_merchant_products_times_ordered
  ON merchant_products (times_ordered DESC);
