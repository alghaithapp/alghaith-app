-- Fix account suspend so dedicated driver/courier profile tables stay in sync.
-- Without this, taxi pool queries that filter driver_profiles.is_suspended miss suspended captains.

CREATE OR REPLACE FUNCTION atomic_suspend_account(p_phone TEXT, p_is_suspended BOOLEAN)
RETURNS JSONB
SECURITY DEFINER
LANGUAGE plpgsql
AS $$
DECLARE
  v_state JSONB;
  v_profile JSONB;
BEGIN
  UPDATE merchant_profiles
  SET is_frozen = p_is_suspended,
      updated_at = NOW()
  WHERE phone = p_phone;

  -- Dedicated operator tables (source of truth for taxi/delivery pool filters).
  UPDATE driver_profiles
  SET is_suspended = p_is_suspended,
      available = CASE WHEN p_is_suspended THEN FALSE ELSE available END,
      updated_at = NOW()
  WHERE phone = p_phone;

  UPDATE courier_profiles
  SET is_suspended = p_is_suspended,
      available = CASE WHEN p_is_suspended THEN FALSE ELSE available END,
      updated_at = NOW()
  WHERE phone = p_phone;

  -- Force taxi presence offline while suspended.
  IF p_is_suspended THEN
    BEGIN
      UPDATE driver_locations
      SET is_online = FALSE,
          available = FALSE,
          updated_at = NOW()
      WHERE phone = p_phone;
    EXCEPTION
      WHEN undefined_table THEN
        NULL;
    END;

    BEGIN
      UPDATE taxi_driver_status
      SET is_online = FALSE,
          updated_at = NOW()
      WHERE phone = p_phone;
    EXCEPTION
      WHEN undefined_table THEN
        NULL;
    END;
  END IF;

  v_state := COALESCE((SELECT state FROM app_state WHERE phone = p_phone), '{}'::JSONB);
  v_state := jsonb_set(v_state, '{accountSuspended}', to_jsonb(p_is_suspended));
  IF p_is_suspended THEN
    v_state := jsonb_set(v_state, '{suspendedAt}', to_jsonb(NOW()));
  ELSE
    v_state := jsonb_set(v_state, '{suspendedAt}', 'null'::JSONB);
  END IF;

  IF v_state ? 'courierProfile' THEN
    v_profile := v_state->'courierProfile';
    IF v_profile ? 'name' THEN
      v_profile := jsonb_set(v_profile, '{isSuspended}', to_jsonb(p_is_suspended));
      v_profile := jsonb_set(v_profile, '{available}', to_jsonb(NOT p_is_suspended));
      v_state := jsonb_set(v_state, '{courierProfile}', v_profile);
    END IF;
  END IF;

  IF v_state ? 'driverProfile' THEN
    v_profile := v_state->'driverProfile';
    IF v_profile ? 'name' THEN
      v_profile := jsonb_set(v_profile, '{isSuspended}', to_jsonb(p_is_suspended));
      v_profile := jsonb_set(v_profile, '{available}', to_jsonb(NOT p_is_suspended));
      v_state := jsonb_set(v_state, '{driverProfile}', v_profile);
    END IF;
  END IF;

  INSERT INTO app_state (phone, state, updated_at)
  VALUES (p_phone, v_state, NOW())
  ON CONFLICT (phone)
  DO UPDATE SET state = v_state, updated_at = NOW();

  RETURN jsonb_build_object('success', true, 'phone', p_phone, 'is_suspended', p_is_suspended);
END;
$$;
