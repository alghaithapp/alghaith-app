-- Feature flags config key (remote toggles without app store update)
INSERT INTO app_configs (key, value, label)
VALUES (
  'feature_flags',
  '{}'::jsonb,
  'أعلام الميزات — تشغيل/إيقاف عن بُعد'
)
ON CONFLICT (key) DO NOTHING;
