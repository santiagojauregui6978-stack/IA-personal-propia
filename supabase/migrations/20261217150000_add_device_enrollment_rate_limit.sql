create table if not exists private.device_enroll_rate_limits (
  source_hash bytea primary key,
  window_started_at timestamptz not null,
  request_count integer not null check (request_count >= 1),
  updated_at timestamptz not null,
  constraint device_enroll_rate_source_hash_length check (octet_length(source_hash) = 32)
);

create index if not exists device_enroll_rate_limits_updated_idx
  on private.device_enroll_rate_limits (updated_at);

alter table private.device_enroll_rate_limits enable row level security;
revoke all on table private.device_enroll_rate_limits from public, anon, authenticated;
grant all on table private.device_enroll_rate_limits to service_role;

create or replace function public.ia_personal_check_device_enroll_rate_limit(p_source_hash bytea)
returns table(allowed boolean, retry_after_seconds integer)
language plpgsql
set search_path = ''
as $function$
declare
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_window timestamptz;
  v_count integer;
begin
  if p_source_hash is null or pg_catalog.octet_length(p_source_hash) <> 32 then
    raise exception using errcode = '22023', message = 'invalid_rate_limit_key';
  end if;

  insert into private.device_enroll_rate_limits (
    source_hash, window_started_at, request_count, updated_at
  )
  values (p_source_hash, v_now, 1, v_now)
  on conflict (source_hash) do update
    set window_started_at = case
          when private.device_enroll_rate_limits.window_started_at <= v_now - interval '10 minutes'
            then v_now
          else private.device_enroll_rate_limits.window_started_at
        end,
        request_count = case
          when private.device_enroll_rate_limits.window_started_at <= v_now - interval '10 minutes'
            then 1
          else private.device_enroll_rate_limits.request_count + 1
        end,
        updated_at = v_now
  returning device_enroll_rate_limits.window_started_at,
            device_enroll_rate_limits.request_count
       into v_window, v_count;

  delete from private.device_enroll_rate_limits
   where updated_at < v_now - interval '30 days'
     and source_hash <> p_source_hash;

  return query
    select v_count <= 10,
           case
             when v_count <= 10 then 0
             else greatest(1, pg_catalog.ceil(extract(epoch from (v_window + interval '10 minutes' - v_now)))::integer)
           end;
end;
$function$;

revoke all on function public.ia_personal_check_device_enroll_rate_limit(bytea) from public, anon, authenticated;
grant execute on function public.ia_personal_check_device_enroll_rate_limit(bytea) to service_role;

create or replace function public.ia_personal_create_device_pairing_session(
  p_owner_id uuid,
  p_code_hash bytea,
  p_expires_at timestamptz
)
returns table(pairing_session_id uuid)
language plpgsql
set search_path = ''
as $function$
declare
  v_id uuid;
begin
  if p_owner_id is null
     or p_code_hash is null
     or pg_catalog.octet_length(p_code_hash) <> 32
     or p_expires_at is null
     or p_expires_at <= pg_catalog.clock_timestamp()
     or p_expires_at > pg_catalog.clock_timestamp() + interval '6 minutes' then
    raise exception using errcode = '22023', message = 'invalid_pairing_session';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(p_owner_id::text), 0);

  delete from private.device_pairing_sessions
   where owner_id = p_owner_id;

  insert into private.device_pairing_sessions(owner_id, code_hash, expires_at)
  values (p_owner_id, p_code_hash, p_expires_at)
  returning id into v_id;

  return query select v_id;
end;
$function$;

revoke all on function public.ia_personal_create_device_pairing_session(uuid, bytea, timestamptz) from public, anon, authenticated;
grant execute on function public.ia_personal_create_device_pairing_session(uuid, bytea, timestamptz) to service_role;