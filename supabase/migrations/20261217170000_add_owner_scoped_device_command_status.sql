create or replace function public.ia_personal_get_device_command_status(
  p_owner_id uuid,
  p_command_id uuid
)
returns table(
  command_id uuid,
  command_status text,
  created_at timestamptz,
  expires_at timestamptz,
  approved_at timestamptz,
  completed_at timestamptz,
  result_code text,
  result_detail text,
  device_label text
)
language sql
security invoker
set search_path = ''
as $function$
  select c.id,
         c.status,
         c.created_at,
         c.expires_at,
         c.approved_at,
         c.completed_at,
         c.result_code,
         c.result_detail,
         d.device_label
    from private.device_commands c
    join private.paired_devices d
      on d.id = c.device_id and d.owner_id = c.owner_id
   where c.id = p_command_id
     and c.owner_id = p_owner_id
   limit 1;
$function$;

revoke all on function public.ia_personal_get_device_command_status(uuid,uuid) from public, anon, authenticated;
grant execute on function public.ia_personal_get_device_command_status(uuid,uuid) to service_role;
