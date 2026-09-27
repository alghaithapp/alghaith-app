-- Prevent duplicate notifications (in-app inbox + admin dashboard bell).
--
-- Problem
-- -------
-- Taxi expanding-search waves re-notify the SAME request to the SAME driver
-- every 15 seconds (up to 10 waves over 5 minutes). Each wave:
--   1) inserted a NEW row into user_notifications with the SAME event_key
--      (`taxi:pool_new:<requestId>`) — the table had no uniqueness constraint;
--   2) re-broadcast `live:ops` to the admin room from BOTH the backend and the
--      vps-socket Supabase Realtime watcher.
-- Result: drivers saw up to ~10 identical notifications, and the admin bell
-- showed the same request twice.
--
-- Fix
-- ---
-- 1) user_notifications: unique on (phone, event_key) → repeated waves become
--    no-ops. Rows without an event_key stay unconstrained (partial index).
-- 2) admin_notifications: unique on data->>'id' for type='taxi_request' → one
--    bell entry per request regardless of how many sources insert it.
-- Both DELETEs clean up duplicates already present in production.

-- ── 1) user_notifications ───────────────────────────────────────────
DELETE FROM public.user_notifications a
USING public.user_notifications b
WHERE a.event_key IS NOT NULL
  AND a.event_key <> ''
  AND a.phone = b.phone
  AND a.event_key = b.event_key
  AND (a.created_at, a.id) < (b.created_at, b.id);

CREATE UNIQUE INDEX IF NOT EXISTS uq_user_notifications_phone_event_key
  ON public.user_notifications (phone, event_key)
  WHERE event_key IS NOT NULL AND event_key <> '';

-- ── 2) admin_notifications (taxi bell) ───────────────────────────────
DELETE FROM public.admin_notifications a
USING public.admin_notifications b
WHERE a.type = 'taxi_request'
  AND b.type = 'taxi_request'
  AND a.data ->> 'id' = b.data ->> 'id'
  AND a.data ->> 'id' IS NOT NULL
  AND a.data ->> 'id' <> ''
  AND (a.created_at, a.id) < (b.created_at, b.id);

CREATE UNIQUE INDEX IF NOT EXISTS uq_admin_notifications_taxi_request
  ON public.admin_notifications (data ->> 'id')
  WHERE type = 'taxi_request'
    AND data ->> 'id' IS NOT NULL
    AND data ->> 'id' <> '';
