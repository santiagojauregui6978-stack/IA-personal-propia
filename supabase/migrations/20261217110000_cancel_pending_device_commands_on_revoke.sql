create or replace function public.ia_personal_revoke_paired_device(
  p_owner_id uuid,
  p_device_id uuid
)
returns table(device_id uuid, status text, revoked_at timestamptz)
language plpgsql
set search_path = ''
as $function$
declare
  v_device_id uuid;
  v_status text;
  v_revoked_at timestamptz;
begin
  if p_owner_id is null or p_device_id is null then
    raise exception using errcode = '22023', message = 'invalid_device_request';
  end if;

  update private.paired_devices as d
     set status = 'revoked',
         revoked_at = clock_timestamp()
   where d.id = p_device_id
     and d.owner_id = p_owner_id
     and d.status = 'active'
  returning d.id, d.status, d.revoked_at
       into v_device_id, v_status, v_revoked_at;

  if not found then
    return;
  end if;

  update private.device_commands as c
     set status = 'cancelled',
         completed_at = clock_timestamp(),
         lease_token = null,
         lease_expires_at = null,
         result_code = 'device_revoked',
         result_detail = 'Orden cancelada porque el dispositivo fue revocado.'
   where c.device_id = p_device_id
     and c.owner_id = p_owner_id
     and c.status in ('queued', 'awaiting_confirmation', 'approved');

  return query select v_device_id, v_status, v_revoked_at;
end;
$function$;
