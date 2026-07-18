-- تحديث تسعيرة التكسي:
-- بعد 15 كم: +400 د.ع لكل كم
-- بدون سقف أعلى للأجرة
-- الرحلات فوق 10 كم اقتصادي فقط (منطق التطبيق/السيرفر)
UPDATE public.app_configs
SET
  value = COALESCE(value, '{}'::jsonb)
    || '{
      "includedKm": 2.0,
      "longDistanceThresholdKm": 15.0,
      "longDistanceExtraKm": 400,
      "roundingStep": 250
    }'::jsonb
    - 'maxFare',
  updated_at = NOW()
WHERE key = 'taxi_pricing';

INSERT INTO public.app_configs (key, value, label)
SELECT
  'taxi_pricing',
  '{
    "tuktuk": {"base": 1000, "extraKm": 250, "min": 1000},
    "wazz": {"base": 1500, "extraKm": 300, "min": 1500},
    "economic": {"base": 1500, "extraKm": 500, "min": 1500},
    "includedKm": 2.0,
    "longDistanceThresholdKm": 15.0,
    "longDistanceExtraKm": 400,
    "roundingStep": 250
  }'::jsonb,
  'أسعار التكسي'
WHERE NOT EXISTS (
  SELECT 1 FROM public.app_configs WHERE key = 'taxi_pricing'
);
