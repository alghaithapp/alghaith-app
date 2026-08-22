-- إلغاءات الكباتن بعد قبول الرحلة + مراجعة الإدارة للعقوبات.
-- NOTE: taxi_requests.id is text (not uuid).

CREATE TABLE IF NOT EXISTS public.taxi_driver_cancellations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id text NOT NULL REFERENCES public.taxi_requests(id) ON DELETE CASCADE,
  request_number text,
  driver_phone text NOT NULL,
  driver_name text,
  customer_phone text,
  reason text NOT NULL,
  taxi_type text,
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

CREATE INDEX IF NOT EXISTS idx_taxi_driver_cancellations_review
  ON public.taxi_driver_cancellations (review_status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_taxi_driver_cancellations_driver
  ON public.taxi_driver_cancellations (driver_phone, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_taxi_driver_cancellations_request
  ON public.taxi_driver_cancellations (request_id);
