-- Atomic taxi push audit + dedicated audit table
-- Fixes lost-update races when create + presence_recovery write concurrently.
-- NOTE: taxi_requests.id is text (not uuid).

create table if not exists public.taxi_push_audit (
  id uuid primary key default gen_random_uuid(),
  request_id text not null references public.taxi_requests(id) on delete cascade,
  trigger text not null default 'create',
  target_count integer not null default 0,
  fcm_sent integer not null default 0,
  fcm_failed integer not null default 0,
  targets jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_taxi_push_audit_request_created
  on public.taxi_push_audit (request_id, created_at asc);

revoke all on table public.taxi_push_audit from anon, authenticated;
alter table if exists public.taxi_push_audit enable row level security;

comment on table public.taxi_push_audit is
  'Per-wave taxi driver push audit. Append-only; avoids races on taxi_requests.request_payload.';

-- Append one wave atomically: insert row + merge into request_payload under row lock.
create or replace function public.append_taxi_request_push_audit(
  p_request_id text,
  p_wave jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  current_payload jsonb;
  audit jsonb;
  wave jsonb;
  wave_id uuid;
  wave_at timestamptz;
begin
  if p_request_id is null or btrim(p_request_id) = '' then
    return null;
  end if;

  wave_id := coalesce((p_wave->>'id')::uuid, gen_random_uuid());
  begin
    wave_at := coalesce((p_wave->>'at')::timestamptz, now());
  exception when others then
    wave_at := now();
  end;
  wave := coalesce(p_wave, '{}'::jsonb)
    || jsonb_build_object(
      'id', wave_id::text,
      'at', coalesce(nullif(trim(p_wave->>'at'), ''), wave_at::text)
    );

  insert into public.taxi_push_audit (
    id,
    request_id,
    trigger,
    target_count,
    fcm_sent,
    fcm_failed,
    targets,
    created_at
  ) values (
    wave_id,
    p_request_id,
    coalesce(nullif(trim(wave->>'trigger'), ''), 'create'),
    coalesce((wave->>'targetCount')::integer, 0),
    coalesce((wave->>'fcmSent')::integer, 0),
    coalesce((wave->>'fcmFailed')::integer, 0),
    coalesce(wave->'targets', '[]'::jsonb),
    wave_at
  )
  on conflict (id) do nothing;

  select coalesce(request_payload, '{}'::jsonb)
    into current_payload
  from public.taxi_requests
  where id = p_request_id
  for update;

  if not found then
    return wave;
  end if;

  audit := coalesce(current_payload->'driverPushAudit', '[]'::jsonb);
  if jsonb_typeof(audit) is distinct from 'array' then
    audit := '[]'::jsonb;
  end if;

  audit := audit || jsonb_build_array(wave);
  while jsonb_array_length(audit) > 40 loop
    audit := audit #- '{0}';
  end loop;

  update public.taxi_requests
  set
    request_payload = jsonb_set(current_payload, '{driverPushAudit}', audit, true),
    updated_at = now()
  where id = p_request_id;

  return wave;
end;
$$;

revoke all on function public.append_taxi_request_push_audit(text, jsonb) from public, anon, authenticated;
grant execute on function public.append_taxi_request_push_audit(text, jsonb) to service_role;

-- Drop old uuid signature if it was created in a partial attempt.
drop function if exists public.append_taxi_request_push_audit(uuid, jsonb);

comment on function public.append_taxi_request_push_audit(text, jsonb) is
  'Atomically append a taxi push audit wave (table + request_payload) under FOR UPDATE.';
