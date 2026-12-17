create or replace function public.ia_personal_enqueue_device_command(
  p_owner_id uuid,
  p_device_id uuid,
  p_command_type text,
  p_payload jsonb,
  p_expires_at timestamptz,
  p_idempotency_key uuid
)
returns table(command_id uuid, command_status text, command_expires_at timestamptz)
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_command private.device_commands%rowtype;
begin
  if p_owner_id is null or p_device_id is null or p_idempotency_key is null
     or p_payload is null or jsonb_typeof(p_payload) <> 'object'
     or p_expires_at is null
     or p_expires_at <= clock_timestamp()
     or p_expires_at > clock_timestamp() + interval '5 minutes' then
    raise exception using errcode = '22023', message = 'invalid_device_command';
  end if;

  if p_command_type = 'open_app' then
    if (select count(*) from jsonb_object_keys(p_payload)) <> 1
       or coalesce(p_payload->>'package', '') not in ('com.whatsapp', 'com.android.chrome') then
      raise exception using errcode = '22023', message = 'unsupported_app_command';
    end if;
  elsif p_command_type = 'open_settings' then
    if (select count(*) from jsonb_object_keys(p_payload)) <> 1
       or coalesce(p_payload->>'screen', '') not in ('general', 'bluetooth') then
      raise exception using errcode = '22023', message = 'unsupported_settings_command';
    end if;
  elsif p_command_type in ('open_camera', 'open_alarms') then
    if p_payload <> '{}'::jsonb then
      raise exception using errcode = '22023', message = 'unexpected_command_payload';
    end if;
  else
    raise exception using errcode = '22023', message = 'unsupported_device_command';
  end if;

  if not exists (
    select 1 from private.paired_devices d
     where d.id = p_device_id and d.owner_id = p_owner_id and d.status = 'active'
  ) then
    raise exception using errcode = '28000', message = 'device_not_active_or_not_owned';
  end if;

  insert into private.device_commands(
    owner_id, device_id, command_type, payload, idempotency_key, expires_at
  )
  values (
    p_owner_id, p_device_id, p_command_type, p_payload, p_idempotency_key, p_expires_at
  )
  on conflict (owner_id, idempotency_key) do nothing;

  select c.* into v_command
    from private.device_commands c
   where c.owner_id = p_owner_id and c.idempotency_key = p_idempotency_key;

  if v_command.device_id <> p_device_id
     or v_command.command_type <> p_command_type
     or v_command.payload <> p_payload then
    raise exception using errcode = '23505', message = 'idempotency_key_conflict';
  end if;

  return query select v_command.id, v_command.status, v_command.expires_at;
end;
$$;

revoke all on function public.ia_personal_enqueue_device_command(uuid, uuid, text, jsonb, timestamptz, uuid) from public, anon, authenticated;
grant execute on function public.ia_personal_enqueue_device_command(uuid, uuid, text, jsonb, timestamptz, uuid) to service_role;
