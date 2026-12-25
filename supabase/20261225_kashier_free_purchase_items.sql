-- Merchandise received free of charge is a real stock receipt with zero supplier cost.
BEGIN;
ALTER TABLE public.kashier_purchase_items
  DROP CONSTRAINT IF EXISTS kashier_purchase_items_unit_cost_check;
ALTER TABLE public.kashier_purchase_items
  ADD CONSTRAINT kashier_purchase_items_unit_cost_check CHECK (unit_cost >= 0);
COMMIT;
