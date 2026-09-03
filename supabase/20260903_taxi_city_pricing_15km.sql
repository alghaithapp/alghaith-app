-- تسعيرة المدينة حتى 15 كم بدل 13 كم.
-- فوق 15 كم تبقى تسعيرة الكم الثابت (interGovernorateKmRate) من أول كيلومتر.
UPDATE public.app_configs
SET
  value = COALESCE(value, '{}'::jsonb)
    || '{"flatKmRateMinKm": 15, "interGovernorateMinKm": 15}'::jsonb,
  updated_at = NOW()
WHERE key = 'taxi_pricing';
