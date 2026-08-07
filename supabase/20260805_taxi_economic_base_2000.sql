-- التكسي الاقتصادي: الحد الأدنى 2,000 د.ع حتى 1.5 كم.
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
