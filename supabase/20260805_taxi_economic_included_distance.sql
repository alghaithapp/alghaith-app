-- التكسي الاقتصادي: الحد الأدنى 1,500 د.ع حتى 1.5 كم.
-- يبقى الحد المشترك للتكتك والواز 2 كم.
UPDATE public.app_configs
SET
  value = jsonb_set(
    COALESCE(value, '{}'::jsonb),
    '{economic}',
    COALESCE(value->'economic', '{}'::jsonb)
      || '{"base": 2000, "extraKm": 500, "min": 2000, "includedKm": 1.5}'::jsonb,
    true
  ),
  updated_at = NOW()
WHERE key = 'taxi_pricing';

INSERT INTO public.app_configs (key, value, label)
SELECT
  'taxi_pricing',
  '{
    "tuktuk": {"base": 1000, "extraKm": 250, "min": 1000},
    "wazz": {"base": 1500, "extraKm": 300, "min": 1500},
    "economic": {"base": 2000, "extraKm": 500, "min": 2000, "includedKm": 1.5},
    "includedKm": 2.0,
    "longDistanceThresholdKm": 15.0,
    "longDistanceExtraKm": 400,
    "roundingStep": 250
  }'::jsonb,
  'أسعار التكسي'
WHERE NOT EXISTS (
  SELECT 1 FROM public.app_configs WHERE key = 'taxi_pricing'
);
