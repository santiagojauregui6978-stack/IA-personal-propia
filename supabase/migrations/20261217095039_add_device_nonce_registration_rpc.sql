create or replace function public.ia_personal_register_device_nonce(
  p_device_id uuid,
  p_nonce_hash bytea,
  p_expires_at timestamptz
)
returns table(owner_id uuid)
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_owner_id uuid;
  v_inserted_owner uuid;
begin
  if p_device_id is null
     or p_nonce_hash is null
     or octet_length(p_nonce_hash) <> 32
     or p_expires_at is null
     or p_expires_at <= clock_timestamp()
     or p_expires_at > clock_timestamp() + interval '2 minutes' then
    raise exception using errcode = '22023', message = 'invalid_device_nonce';
  end if;

  select d.owner_id
    into v_owner_id
    from private.paired_devices as d
   where d.id = p_device_id
     and d.status = 'active'
   for update;

  if v_owner_id is null then
    raise exception using errcode = '28000', message = 'device_not_active';
  end if;

  delete from private.device_request_nonces as n
   where n.device_id = p_device_id
     and n.expires_at <= clock_timestamp();

  insert into private.device_request_nonces(device_id, owner_id, nonce_hash, expires_at)
  values (p_device_id, v_owner_id, p_nonce_hash, p_expires_at)
  on conflict (device_id, nonce_hash) do nothing
  returning owner_id into v_inserted_owner;

  if v_inserted_owner is null then
    raise exception using errcode = '23505', message = 'device_nonce_replayed';
  end if;

  update private.paired_devices as d
     set last_seen_at = clock_timestamp()
   where d.id = p_device_id
     and d.owner_id = v_owner_id
     and d.status = 'active';

  return query select v_owner_id;
end;
$$;

revoke all on function public.ia_personal_register_device_nonce(uuid, bytea, timestamptz) from public, anon, authenticated;
grant execute on function public.ia_personal_register_device_nonce(uuid, bytea, timestamptz) to service_role;

comment on function public.ia_personal_register_device_nonce(uuid, bytea, timestamptz) is
  'Atomically records a fresh nonce for an active paired device, rejects replay, and updates last_seen_at. Call only after Edge Function signature verification; service_role only.';
