-- Iraq admin areas config key (Wasit tree for registration picker)
INSERT INTO app_configs (key, value, label)
VALUES (
  'iraq_admin_areas',
  '{}'::jsonb,
  'التقسيم الإداري — محافظة/قضاء/ناحية'
)
ON CONFLICT (key) DO NOTHING;
