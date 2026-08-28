-- إلغاءات مندوب/كابتن التوصيل بعد قبول الطلب + مراجعة الإدارة للعقوبات.

CREATE TABLE IF NOT EXISTS public.delivery_assignee_cancellations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id text NOT NULL REFERENCES public.customer_orders(id) ON DELETE CASCADE,
  order_number text,
  assignee_phone text NOT NULL,
  assignee_name text,
  assignee_role text NOT NULL DEFAULT 'delivery'
    CHECK (assignee_role IN ('driver', 'delivery')),
  customer_phone text,
  merchant_phone text,
  merchant_store_name text,
  reason text NOT NULL,
  status_at_cancel text,
  review_status text NOT NULL DEFAULT 'pending'
    CHECK (review_status IN ('pending', 'approved', 'rejected')),
  reviewed_at timestamptz,
  reviewed_by text,
  review_note text,
  penalty_applied boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_delivery_assignee_cancellations_review
  ON public.delivery_assignee_cancellations (review_status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_delivery_assignee_cancellations_assignee
  ON public.delivery_assignee_cancellations (assignee_phone, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_delivery_assignee_cancellations_order
  ON public.delivery_assignee_cancellations (order_id);
