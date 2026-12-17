create or replace function public.ia_personal_claim_device_command(p_device_id uuid)
returns table(
  command_id uuid,
  command_type text,
  payload jsonb,
  lease_token uuid,
  command_expires_at timestamptz,
  requires_confirmation boolean
)
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_command_id uuid;
begin
  if p_device_id is null then
    raise exception using errcode = '22023', message = 'invalid_device_id';
  end if;

  if not exists (
    select 1 from private.paired_devices d
     where d.id = p_device_id and d.status = 'active'
  ) then
    raise exception using errcode = '28000', message = 'device_not_active';
  end if;

  select c.id into v_command_id
    from private.device_commands c
   where c.device_id = p_device_id
     and c.expires_at > clock_timestamp()
     and (
       c.status = 'queued'
       or (
         c.status in ('awaiting_confirmation', 'approved')
         and c.lease_expires_at <= clock_timestamp()
       )
     )
   order by c.created_at, c.id
   limit 1
   for update skip locked;

  if v_command_id is null then
    return;
  end if;

  return query
  update private.device_commands c
     set status = 'awaiting_confirmation',
         delivered_at = coalesce(c.delivered_at, clock_timestamp()),
         approved_at = null,
         lease_token = gen_random_uuid(),
         lease_expires_at = clock_timestamp() + interval '2 minutes'
   where c.id = v_command_id
   returning c.id, c.command_type, c.payload, c.lease_token, c.expires_at, c.requires_confirmation;
end;
$$;

revoke all on function public.ia_personal_claim_device_command(uuid) from public, anon, authenticated;
grant execute on function public.ia_personal_claim_device_command(uuid) to service_role;
