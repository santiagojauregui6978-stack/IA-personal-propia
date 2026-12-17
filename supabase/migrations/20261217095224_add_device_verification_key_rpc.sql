create or replace function public.ia_personal_get_device_verification_key(p_device_id uuid)
returns table(public_key bytea, status text)
language sql
stable
security invoker
set search_path = ''
as $$
  select d.public_key, d.status
    from private.paired_devices as d
   where d.id = p_device_id
   limit 1;
$$;

revoke all on function public.ia_personal_get_device_verification_key(uuid) from public, anon, authenticated;
grant execute on function public.ia_personal_get_device_verification_key(uuid) to service_role;

comment on function public.ia_personal_get_device_verification_key(uuid) is
  'Returns the stored public key and status for a device ID to a trusted Edge Function; never callable by anon or authenticated clients.';
