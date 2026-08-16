-- كيان مستقل لشكاوى التكسي
CREATE TABLE IF NOT EXISTS taxi_complaints (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  request_id uuid,
  customer_phone text,
  driver_phone text,
  note text,
  rating int,
  status text DEFAULT 'open',
  ref_no text,
  created_at timestamptz DEFAULT now(),
  resolved_at timestamptz,
  resolution_note text,
  resolved_by text
);
CREATE INDEX IF NOT EXISTS idx_taxi_complaints_status ON taxi_complaints(status);
CREATE INDEX IF NOT EXISTS idx_taxi_complaints_request ON taxi_complaints(request_id);
