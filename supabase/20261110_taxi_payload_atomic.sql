-- ============================================================================
-- ذرّية حمولة طلب التكسي (request_payload) — إصلاح فقدان بيانات عدّاد الرحلة
--
-- المشكلة التي حُلّت هنا:
--   كانت الكتابات على taxi_requests.request_payload تتم بأسلوب
--   «اقرأ الصف كاملاً ← عدّل ← اكتب الحمولة كاملة» من عدة مسارات متزامنة
--   (تحديث موقع الكابتن كل ثوانٍ، تحديث الحالة، تذكير الإكمال، ...).
--   أي كتابة قرأت الصف قبل انتقال الحالة (picked_up) وكتبت بعده كانت تعيد
--   الحمولة القديمة فتمسح meterStartedAt / pickedUpAt / tripDistanceKm.
--   النتيجة الفعلية: رحلة مفتوحة (TX-144137) استمرت 42 دقيقة ومسافتها 0 كم
--   وأجرتها 2,000 د.ع (أجرة البداية فقط) لأن العداد لم يعمل إطلاقاً.
--
-- الحل:
--   1) taxi_haversine_km            — دالة مسافة نقية (immutable).
--   2) taxi_apply_driver_location   — تحديث موقع الكابتن + تجميع العداد داخل
--                                     قفل صف واحد (FOR UPDATE)، ودمج جزئي
--                                     للحمولة (||) لا يمسّ أي حقل آخر.
--   3) taxi_apply_status_transition — انتقال الحالة يدمج فقط حقول الانتقال.
--   4) taxi_merge_request_payload   — دمج جزئي عام لبقية المسارات الخفيفة.
--
-- آمنة لإعادة التنفيذ (idempotent).
-- ============================================================================

-- ── 1) المسافة بالكيلومتر بين نقطتين ───────────────────────────────────────
create or replace function public.taxi_haversine_km(
  p_lat1 double precision,
  p_lng1 double precision,
  p_lat2 double precision,
  p_lng2 double precision
) returns double precision
language sql
immutable
parallel safe
as $$
  select 6371.0 * 2 * asin(
    least(1.0, sqrt(
        power(sin(radians(p_lat2 - p_lat1) / 2), 2)
      + cos(radians(p_lat1)) * cos(radians(p_lat2))
        * power(sin(radians(p_lng2 - p_lng1) / 2), 2)
    ))
  );
$$;

comment on function public.taxi_haversine_km(double precision, double precision, double precision, double precision)
  is 'Haversine distance in km — used by the open-trip meter.';

-- ── 2) تحديث موقع الكابتن + تجميع عدّاد الرحلة المفتوحة (ذرّي) ──────────────
create or replace function public.taxi_apply_driver_location(
  p_request_id text,
  p_lat double precision,
  p_lng double precision,
  p_live_eta_seconds integer default null,
  p_live_eta_km double precision default null,
  p_patch jsonb default '{}'::jsonb,
  p_max_hop_km double precision default 5
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row taxi_requests%rowtype;
  v_payload jsonb;
  v_patch jsonb;
  v_now timestamptz := now();
  v_km double precision;
  v_prev_lat double precision;
  v_prev_lng double precision;
  v_hop double precision;
  v_gps_jumps integer;
  v_base double precision;
  v_per_km double precision;
  v_per_min double precision;
  v_free_km double precision;
  v_minutes integer := 0;
  v_charge_at timestamptz;
  v_started_at timestamptz;
  v_meter_fare double precision;
begin
  if p_request_id is null or btrim(p_request_id) = '' then
    raise exception 'REQUEST_NOT_FOUND';
  end if;
  if p_lat is null or p_lng is null
     or abs(p_lat) > 90 or abs(p_lng) > 180
     or abs(p_lat) < 0.0000001 or abs(p_lng) < 0.0000001 then
    raise exception 'INVALID_COORDINATES';
  end if;

  -- قفل الصف: يمنع تراكب تحديثات الموقع مع انتقال الحالة أو مع بعضها.
  select * into v_row from taxi_requests where id = p_request_id for update;
  if not found then
    raise exception 'REQUEST_NOT_FOUND';
  end if;

  v_payload := coalesce(v_row.request_payload, '{}'::jsonb);

  -- الحقول التي حسبها التطبيق/الخادم أولاً (أعلام الإشعارات، eta…)
  v_patch := coalesce(p_patch, '{}'::jsonb)
    || jsonb_build_object(
         'driverLat', p_lat,
         'driverLng', p_lng,
         'driverLocationUpdatedAt', v_now,
         'updatedAt', v_now
       );

  if p_live_eta_seconds is not null then
    v_patch := v_patch || jsonb_build_object('liveEtaSeconds', p_live_eta_seconds);
  end if;
  if p_live_eta_km is not null then
    v_patch := v_patch || jsonb_build_object('liveEtaDistanceKm', p_live_eta_km);
  end if;

  v_started_at := nullif(btrim(coalesce(v_payload->>'meterStartedAt', '')), '')::timestamptz;

  -- التجميع فقط في رحلة مفتوحة وبعد «صعد زبون».
  -- serviceKind يُفحص أيضاً حتى تشمل رحلات قديمة لم تُكتب فيها tripMode.
  if v_row.status_key = 'picked_up'
     and (coalesce(v_payload->>'tripMode', '') = 'open'
          or coalesce(v_payload->>'serviceKind', '') = 'open_trip')
     and v_started_at is not null then

    v_base := coalesce(nullif(btrim(coalesce(v_payload->>'tripMeterBase', '')), '')::double precision, 2000);
    v_per_km := coalesce(nullif(btrim(coalesce(v_payload->>'tripPerKm', '')), '')::double precision, 340);
    v_per_min := coalesce(nullif(btrim(coalesce(v_payload->>'tripPerMin', '')), '')::double precision, 100);
    v_free_km := coalesce(nullif(btrim(coalesce(v_payload->>'tripFreeKm', '')), '')::double precision, 1.2);

    v_km := coalesce(nullif(btrim(coalesce(v_payload->>'tripDistanceKm', '')), '')::double precision, 0);
    v_prev_lat := nullif(btrim(coalesce(v_payload->>'tripLastLat', '')), '')::double precision;
    v_prev_lng := nullif(btrim(coalesce(v_payload->>'tripLastLng', '')), '')::double precision;
    v_gps_jumps := coalesce(nullif(btrim(coalesce(v_payload->>'tripMeterGpsJumps', '')), '')::integer, 0);

    if v_prev_lat is not null and v_prev_lng is not null
       and abs(v_prev_lat - p_lat) > 0.0000001 then
      v_hop := taxi_haversine_km(v_prev_lat, v_prev_lng, p_lat, p_lng);
      if v_hop is not null and v_hop > 0 and v_hop <= coalesce(p_max_hop_km, 5) then
        v_km := v_km + v_hop;
      elsif v_hop is not null and v_hop > coalesce(p_max_hop_km, 5) then
        -- قفزة GPS غير واقعية: لا تُحمَّل على الزبون، وتُسجَّل للمراجعة.
        v_gps_jumps := v_gps_jumps + 1;
        v_patch := v_patch || jsonb_build_object('tripMeterGpsJumps', v_gps_jumps);
      end if;
    end if;

    v_charge_at := nullif(btrim(coalesce(v_payload->>'meterChargeStartedAt', '')), '')::timestamptz;
    if v_charge_at is null and v_km >= v_free_km then
      -- أول لحظة يتجاوز فيها العداد المسافة المجانية: يبدأ عدّ الوقت.
      v_charge_at := v_now;
    end if;

    if v_charge_at is not null then
      v_minutes := greatest(
        floor(extract(epoch from (v_now - v_charge_at)) / 60)::integer,
        0
      );
    elsif v_free_km < 1 then
      -- رحلات قديمة (freeKm < 1): الوقت من بداية العداد كما كان.
      v_minutes := greatest(
        floor(extract(epoch from (v_now - v_started_at)) / 60)::integer,
        0
      );
    end if;

    v_meter_fare := greatest(
      v_base + v_per_km * greatest(v_km - v_free_km, 0) + v_per_min * v_minutes,
      v_base
    );

    v_patch := v_patch || jsonb_build_object(
      'tripDistanceKm', round(v_km::numeric, 3),
      'tripLastLat', p_lat,
      'tripLastLng', p_lng,
      'meterFare', round(v_meter_fare)::integer
    );

    if v_charge_at is not null then
      v_patch := v_patch || jsonb_build_object('meterChargeStartedAt', v_charge_at);
    end if;
  end if;

  update taxi_requests
     set request_payload = v_payload || v_patch,
         updated_at = v_now
   where id = p_request_id
  returning * into v_row;

  return to_jsonb(v_row);
end;
$$;

comment on function public.taxi_apply_driver_location(text, double precision, double precision, integer, double precision, jsonb, double precision)
  is 'Atomic driver-location patch + open-trip meter accumulation under a row lock.';

-- ── 3) انتقال حالة الرحلة بدمج جزئي للحمولة ────────────────────────────────
create or replace function public.taxi_apply_status_transition(
  p_request_id text,
  p_expected_status text default null,
  p_expected_status_alt text default null,
  p_status_key text default null,
  p_patch jsonb default '{}'::jsonb,
  p_completed_at timestamptz default null,
  p_cash_collected boolean default null,
  p_cancellation_reason text default null,
  p_fare integer default null,
  p_fare_economic integer default null,
  p_fare_super integer default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row taxi_requests%rowtype;
  v_now timestamptz := now();
begin
  if p_request_id is null or btrim(p_request_id) = '' then
    raise exception 'REQUEST_NOT_FOUND';
  end if;

  select * into v_row from taxi_requests where id = p_request_id for update;
  if not found then
    raise exception 'REQUEST_NOT_FOUND';
  end if;

  -- تحقق شرطي من الحالة الحالية: يمنع تراكب انتقالين على نفس الرحلة.
  -- p_expected_status_alt يغطي الحالة القديمة in_progress (تُعامل كـ picked_up).
  if p_expected_status is not null
     and v_row.status_key is distinct from p_expected_status
     and v_row.status_key is distinct from coalesce(p_expected_status_alt, p_expected_status) then
    raise exception 'STATUS_CHANGED';
  end if;

  update taxi_requests
     set status_key = coalesce(p_status_key, status_key),
         request_payload = coalesce(v_row.request_payload, '{}'::jsonb) || coalesce(p_patch, '{}'::jsonb),
         completed_at = coalesce(p_completed_at, completed_at),
         cash_collected = coalesce(p_cash_collected, cash_collected),
         cancellation_reason = coalesce(p_cancellation_reason, cancellation_reason),
         fare = coalesce(p_fare, fare),
         fare_economic = coalesce(p_fare_economic, fare_economic),
         fare_super = coalesce(p_fare_super, fare_super),
         updated_at = v_now
   where id = p_request_id
  returning * into v_row;

  return to_jsonb(v_row);
end;
$$;

comment on function public.taxi_apply_status_transition(text, text, text, text, jsonb, timestamptz, boolean, text, integer, integer, integer)
  is 'Atomic taxi status transition that merges only the transition keys into request_payload.';

-- ── 4) دمج جزئي عام (تذكير الإكمال، أعلام خفيفة…) ──────────────────────────
create or replace function public.taxi_merge_request_payload(
  p_request_id text,
  p_patch jsonb
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_row taxi_requests%rowtype;
  v_now timestamptz := now();
begin
  if p_request_id is null or btrim(p_request_id) = ''
     or p_patch is null or p_patch = '{}'::jsonb then
    return null;
  end if;

  select * into v_row from taxi_requests where id = p_request_id for update;
  if not found then
    return null;
  end if;

  update taxi_requests
     set request_payload = coalesce(v_row.request_payload, '{}'::jsonb) || p_patch,
         updated_at = v_now
   where id = p_request_id
  returning * into v_row;

  return to_jsonb(v_row);
end;
$$;

comment on function public.taxi_merge_request_payload(text, jsonb)
  is 'Merge selected keys into taxi_requests.request_payload without overwriting other keys.';

-- ── الصلاحيات: للخادم فقط (service_role) ───────────────────────────────────
revoke all on function public.taxi_haversine_km(double precision, double precision, double precision, double precision) from public, anon, authenticated;
revoke all on function public.taxi_apply_driver_location(text, double precision, double precision, integer, double precision, jsonb, double precision) from public, anon, authenticated;
revoke all on function public.taxi_apply_status_transition(text, text, text, text, jsonb, timestamptz, boolean, text, integer, integer, integer) from public, anon, authenticated;
revoke all on function public.taxi_merge_request_payload(text, jsonb) from public, anon, authenticated;

grant execute on function public.taxi_haversine_km(double precision, double precision, double precision, double precision) to service_role;
grant execute on function public.taxi_apply_driver_location(text, double precision, double precision, integer, double precision, jsonb, double precision) to service_role;
grant execute on function public.taxi_apply_status_transition(text, text, text, text, jsonb, timestamptz, boolean, text, integer, integer, integer) to service_role;
grant execute on function public.taxi_merge_request_payload(text, jsonb) to service_role;
