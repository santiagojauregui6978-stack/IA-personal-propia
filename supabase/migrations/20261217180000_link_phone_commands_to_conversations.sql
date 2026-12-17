alter table private.device_commands
  add column if not exists conversation_id uuid;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'device_commands_conversation_id_fkey'
      and conrelid = 'private.device_commands'::regclass
  ) then
    alter table private.device_commands
      add constraint device_commands_conversation_id_fkey
      foreign key (conversation_id) references private.conversations(id)
      on delete set null;
  end if;
end
$$;

create index if not exists device_commands_owner_conversation_created_idx
  on private.device_commands(owner_id, conversation_id, created_at desc)
  where conversation_id is not null;

create or replace function public.ia_personal_enqueue_device_command_for_conversation(
  p_owner_id uuid, p_device_id uuid, p_conversation_id uuid,
  p_command_type text, p_payload jsonb, p_expires_at timestamptz,
  p_idempotency_key uuid
)
returns table(command_id uuid, command_status text, command_expires_at timestamptz)
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_command private.device_commands%rowtype;
begin
  if p_owner_id is null or p_device_id is null or p_conversation_id is null
     or p_idempotency_key is null or p_payload is null
     or jsonb_typeof(p_payload) <> 'object'
     or p_expires_at is null
     or p_expires_at <= clock_timestamp()
     or p_expires_at > clock_timestamp() + interval '5 minutes' then
    raise exception using errcode = '22023', message = 'invalid_device_command';
  end if;

  if not exists (
    select 1 from private.conversations c
     where c.id = p_conversation_id and c.owner_id = p_owner_id
  ) then
    raise exception using errcode = '28000', message = 'conversation_not_owned';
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
    owner_id, device_id, conversation_id, command_type, payload, idempotency_key, expires_at
  )
  values (
    p_owner_id, p_device_id, p_conversation_id, p_command_type, p_payload, p_idempotency_key, p_expires_at
  )
  on conflict (owner_id, idempotency_key) do nothing;

  select c.* into v_command
    from private.device_commands c
   where c.owner_id = p_owner_id and c.idempotency_key = p_idempotency_key;

  if v_command.device_id <> p_device_id
     or v_command.conversation_id is distinct from p_conversation_id
     or v_command.command_type <> p_command_type
     or v_command.payload <> p_payload then
    raise exception using errcode = '23505', message = 'idempotency_key_conflict';
  end if;

  return query select v_command.id, v_command.status, v_command.expires_at;
end;
$function$;

revoke all on function public.ia_personal_enqueue_device_command_for_conversation(uuid,uuid,uuid,text,jsonb,timestamptz,uuid) from public, anon, authenticated;
grant execute on function public.ia_personal_enqueue_device_command_for_conversation(uuid,uuid,uuid,text,jsonb,timestamptz,uuid) to service_role;

create or replace function public.ia_personal_get_latest_device_command_status(
  p_owner_id uuid, p_conversation_id uuid
)
returns table(
  command_id uuid, command_status text, created_at timestamptz,
  expires_at timestamptz, approved_at timestamptz, completed_at timestamptz,
  result_code text, result_detail text, device_label text
)
language sql
security invoker
set search_path = ''
as $function$
  select c.id, c.status, c.created_at, c.expires_at, c.approved_at,
         c.completed_at, c.result_code, c.result_detail, d.device_label
    from private.device_commands c
    join private.conversations v
      on v.id = c.conversation_id and v.owner_id = c.owner_id
    join private.paired_devices d
      on d.id = c.device_id and d.owner_id = c.owner_id
   where c.owner_id = p_owner_id and c.conversation_id = p_conversation_id
   order by c.created_at desc
   limit 1;
$function$;

revoke all on function public.ia_personal_get_latest_device_command_status(uuid,uuid) from public, anon, authenticated;
grant execute on function public.ia_personal_get_latest_device_command_status(uuid,uuid) to service_role;
