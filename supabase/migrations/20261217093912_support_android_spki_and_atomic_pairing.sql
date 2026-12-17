alter table private.paired_devices drop constraint paired_devices_public_key_length;
alter table private.paired_devices
  add constraint paired_devices_public_key_spki_length
  check (octet_length(public_key) between 80 and 200);

create or replace function public.ia_personal_consume_device_pairing(
  p_code_hash bytea,
  p_public_key_spki bytea,
  p_key_fingerprint bytea,
  p_device_label text
)
returns table(device_id uuid, owner_id uuid)
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_owner_id uuid;
  v_device_id uuid;
begin
  if p_code_hash is null or octet_length(p_code_hash) <> 32
     or p_public_key_spki is null or octet_length(p_public_key_spki) not between 80 and 200
     or p_key_fingerprint is null or octet_length(p_key_fingerprint) <> 32
     or p_device_label is null or char_length(p_device_label) not between 1 and 80 then
    raise exception using errcode = '22023', message = 'invalid_pairing_request';
  end if;

  update private.device_pairing_sessions as s
     set consumed_at = clock_timestamp()
   where s.code_hash = p_code_hash
     and s.consumed_at is null
     and s.expires_at > clock_timestamp()
   returning s.owner_id into v_owner_id;

  if v_owner_id is null then
    raise exception using errcode = '28000', message = 'invalid_or_expired_pairing_code';
  end if;

  insert into private.paired_devices (owner_id, public_key, key_fingerprint, device_label, platform)
  values (v_owner_id, p_public_key_spki, p_key_fingerprint, p_device_label, 'android')
  returning id into v_device_id;

  return query select v_device_id, v_owner_id;
end;
$$;

revoke all on function public.ia_personal_consume_device_pairing(bytea, bytea, bytea, text) from public, anon, authenticated;
grant execute on function public.ia_personal_consume_device_pairing(bytea, bytea, bytea, text) to service_role;

comment on function public.ia_personal_consume_device_pairing(bytea, bytea, bytea, text) is
  'Atomically consumes one valid pairing challenge and registers the supplied Android P-256 SPKI public key. Execute only from a trusted Edge Function using service_role.';
