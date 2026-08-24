-- تمييز سبب فشل قبول طلب التكسي: إلغاء زبون vs أخذه كابتن آخر.

CREATE OR REPLACE FUNCTION public.accept_taxi_request(
  p_request_id text,
  p_driver_phone text,
  p_driver_name text,
  p_vehicle_info text,
  p_payload_updates jsonb
) RETURNS jsonb
SECURITY DEFINER
LANGUAGE plpgsql
AS $$
DECLARE
  v_row taxi_requests%ROWTYPE;
  v_payload jsonb;
BEGIN
  -- قفل صف الطلب: يمنع قبولين متزامنين لنفس الطلب.
  SELECT * INTO v_row
  FROM taxi_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'REQUEST_NOT_FOUND';
  END IF;

  IF v_row.status_key <> 'pending' THEN
    IF v_row.status_key IN ('cancelled', 'canceled') THEN
      RAISE EXCEPTION 'REQUEST_CANCELLED_BY_CUSTOMER';
    ELSIF v_row.status_key IN (
      'accepted', 'on_way', 'arrived', 'picked_up', 'cancel_requested',
      'return_waiting', 'return_on_way', 'return_arrived', 'completed', 'done', 'finished'
    ) THEN
      RAISE EXCEPTION 'REQUEST_TAKEN_BY_OTHER_DRIVER';
    ELSE
      RAISE EXCEPTION 'REQUEST_NOT_AVAILABLE';
    END IF;
  END IF;

  -- منع قبول طلب جديد والسائق لديه رحلة نشطة.
  IF EXISTS (
    SELECT 1 FROM taxi_requests
    WHERE driver_phone = p_driver_phone
      AND status_key = ANY (ARRAY[
        'accepted','arrived','picked_up','cancel_requested','on_way',
        'return_waiting','return_on_way','return_arrived'
      ])
      AND id <> p_request_id
  ) THEN
    RAISE EXCEPTION 'DRIVER_BUSY';
  END IF;

  v_payload := COALESCE(v_row.request_payload, '{}'::jsonb)
             || COALESCE(p_payload_updates, '{}'::jsonb);

  UPDATE taxi_requests
  SET status_key = 'accepted',
      driver_phone = p_driver_phone,
      driver_name = p_driver_name,
      vehicle_info = p_vehicle_info,
      request_payload = v_payload,
      accepted_at = COALESCE((p_payload_updates->>'acceptedAt')::timestamptz, now()),
      updated_at = now()
  WHERE id = p_request_id
  RETURNING * INTO v_row;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.accept_taxi_request(text, text, text, text, jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_taxi_request(text, text, text, text, jsonb) TO service_role, anon, authenticated;
