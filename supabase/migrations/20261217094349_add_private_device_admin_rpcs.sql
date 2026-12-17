create or replace function public.ia_personal_create_device_pairing_session(
  p_owner_id uuid,
  p_code_hash bytea,
  p_expires_at timestamptz
)
returns table(pairing_session_id uuid)
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if p_owner_id is null or p_code_hash is null or octet_length(p_code_hash) <> 32
     or p_expires_at is null or p_expires_at <= clock_timestamp()
     or p_expires_at > clock_timestamp() + interval '6 minutes' then
    raise exception using errcode = '22023', message = 'invalid_pairing_session';
  end if;
  delete from private.device_pairing_sessions
   where owner_id = p_owner_id and consumed_at is null;
  insert into private.device_pairing_sessions(owner_id, code_hash, expires_at)
  values (p_owner_id, p_code_hash, p_expires_at)
  returning id into v_id;
  return query select v_id;
end;
$$;

create or replace function public.ia_personal_list_paired_devices(p_owner_id uuid)
returns table(
  device_id uuid, device_label text, platform text, status text,
  created_at timestamptz, last_seen_at timestamptz, revoked_at timestamptz
)
language sql
stable
security invoker
set search_path = ''
as $$
  select d.id, d.device_label, d.platform, d.status, d.created_at, d.last_seen_at, d.revoked_at
    from private.paired_devices as d
   where d.owner_id = p_owner_id
   order by d.created_at desc
   limit 50;
$$;

create or replace function public.ia_personal_revoke_paired_device(
  p_owner_id uuid, p_device_id uuid
)
returns table(device_id uuid, status text, revoked_at timestamptz)
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if p_owner_id is null or p_device_id is null then
    raise exception using errcode = '22023', message = 'invalid_device_request';
  end if;
  return query
    update private.paired_devices as d
       set status = 'revoked', revoked_at = clock_timestamp()
     where d.id = p_device_id and d.owner_id = p_owner_id and d.status = 'active'
    returning d.id, d.status, d.revoked_at;
end;
$$;

revoke all on function public.ia_personal_create_device_pairing_session(uuid, bytea, timestamptz) from public, anon, authenticated;
revoke all on function public.ia_personal_list_paired_devices(uuid) from public, anon, authenticated;
revoke all on function public.ia_personal_revoke_paired_device(uuid, uuid) from public, anon, authenticated;
grant execute on function public.ia_personal_create_device_pairing_session(uuid, bytea, timestamptz) to service_role;
grant execute on function public.ia_personal_list_paired_devices(uuid) to service_role;
grant execute on function public.ia_personal_revoke_paired_device(uuid, uuid) to service_role;

comment on function public.ia_personal_create_device_pairing_session(uuid, bytea, timestamptz) is
  'Creates a single active five-minute pairing challenge for an authenticated owner; callable only by trusted service_role Edge Functions.';
comment on function public.ia_personal_list_paired_devices(uuid) is
  'Lists only metadata for paired devices belonging to the supplied owner; callable only by trusted service_role Edge Functions.';
comment on function public.ia_personal_revoke_paired_device(uuid, uuid) is
  'Revokes an active device only when its owner matches; callable only by trusted service_role Edge Functions.';
