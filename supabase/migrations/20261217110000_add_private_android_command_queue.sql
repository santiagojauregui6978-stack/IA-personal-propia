create table private.device_commands (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  device_id uuid not null,
  command_type text not null,
  payload jsonb not null default '{}'::jsonb,
  status text not null default 'queued',
  requires_confirmation boolean not null default true,
  idempotency_key uuid not null,
  created_at timestamptz not null default clock_timestamp(),
  expires_at timestamptz not null,
  delivered_at timestamptz,
  lease_token uuid,
  lease_expires_at timestamptz,
  approved_at timestamptz,
  completed_at timestamptz,
  result_code text,
  result_detail text,
  constraint device_commands_device_owner_fkey
    foreign key (device_id, owner_id)
    references private.paired_devices(id, owner_id) on delete cascade,
  constraint device_commands_type_check
    check (command_type in ('open_app', 'open_camera', 'open_settings', 'open_alarms')),
  constraint device_commands_payload_object_check
    check (jsonb_typeof(payload) = 'object'),
  constraint device_commands_status_check
    check (status in ('queued', 'awaiting_confirmation', 'approved', 'rejected', 'executing', 'completed', 'failed', 'cancelled', 'expired')),
  constraint device_commands_expiry_check
    check (expires_at > created_at),
  constraint device_commands_lease_pair_check
    check ((lease_token is null and lease_expires_at is null) or (lease_token is not null and lease_expires_at is not null)),
  constraint device_commands_result_detail_length
    check (result_detail is null or char_length(result_detail) <= 500),
  constraint device_commands_result_code_length
    check (result_code is null or char_length(result_code) <= 80),
  constraint device_commands_owner_idempotency_key
    unique (owner_id, idempotency_key)
);

create index device_commands_device_queue_idx
  on private.device_commands (device_id, created_at)
  where status in ('queued', 'awaiting_confirmation');

create index device_commands_owner_created_idx
  on private.device_commands (owner_id, created_at desc);

alter table private.device_commands enable row level security;
revoke all on table private.device_commands from public, anon, authenticated;
grant all on table private.device_commands to service_role;

comment on table private.device_commands is
  'Private, short-lived allowlisted commands for paired Android devices. Every command requires local user confirmation; no arbitrary shell, URLs, intents, or code payloads are accepted.';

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

  if not exists (
    select 1 from private.paired_devices d
     where d.id = p_device_id and d.owner_id = p_owner_id and d.status = 'active'
  ) then
    raise exception using errcode = '28000', message = 'device_not_active_or_not_owned';
  end if;

  if p_command_type = 'open_app' then
    if jsonb_object_length(p_payload) <> 1
       or p_payload->>'package' not in ('com.whatsapp', 'com.android.chrome') then
      raise exception using errcode = '22023', message = 'unsupported_app_command';
    end if;
  elsif p_command_type = 'open_settings' then
    if jsonb_object_length(p_payload) <> 1
       or p_payload->>'screen' not in ('general', 'bluetooth') then
      raise exception using errcode = '22023', message = 'unsupported_settings_command';
    end if;
  elsif p_command_type in ('open_camera', 'open_alarms') then
    if p_payload <> '{}'::jsonb then
      raise exception using errcode = '22023', message = 'unexpected_command_payload';
    end if;
  else
    raise exception using errcode = '22023', message = 'unsupported_device_command';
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
       or (c.status = 'awaiting_confirmation' and c.lease_expires_at <= clock_timestamp())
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
         lease_token = gen_random_uuid(),
         lease_expires_at = clock_timestamp() + interval '2 minutes'
   where c.id = v_command_id
   returning c.id, c.command_type, c.payload, c.lease_token, c.expires_at, c.requires_confirmation;
end;
$$;

revoke all on function public.ia_personal_claim_device_command(uuid) from public, anon, authenticated;
grant execute on function public.ia_personal_claim_device_command(uuid) to service_role;

create or replace function public.ia_personal_set_device_command_state(
  p_device_id uuid,
  p_command_id uuid,
  p_lease_token uuid,
  p_new_status text,
  p_result_code text default null,
  p_result_detail text default null
)
returns table(command_status text)
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_current_status text;
begin
  if p_device_id is null or p_command_id is null or p_lease_token is null
     or p_new_status not in ('approved', 'rejected', 'executing', 'completed', 'failed')
     or (p_result_code is not null and char_length(p_result_code) > 80)
     or (p_result_detail is not null and char_length(p_result_detail) > 500) then
    raise exception using errcode = '22023', message = 'invalid_device_command_transition';
  end if;

  select c.status into v_current_status
    from private.device_commands c
    join private.paired_devices d
      on d.id = c.device_id and d.owner_id = c.owner_id
   where c.id = p_command_id
     and c.device_id = p_device_id
     and d.status = 'active'
     and c.lease_token = p_lease_token
     and c.lease_expires_at > clock_timestamp()
     and c.expires_at > clock_timestamp()
   for update of c;

  if v_current_status is null then
    raise exception using errcode = '28000', message = 'device_command_lease_invalid';
  end if;

  if not (
    (v_current_status = 'awaiting_confirmation' and p_new_status in ('approved', 'rejected'))
    or (v_current_status = 'approved' and p_new_status = 'executing')
    or (v_current_status = 'executing' and p_new_status in ('completed', 'failed'))
  ) then
    raise exception using errcode = '22023', message = 'device_command_transition_not_allowed';
  end if;

  update private.device_commands c
     set status = p_new_status,
         approved_at = case when p_new_status = 'approved' then clock_timestamp() else c.approved_at end,
         completed_at = case when p_new_status in ('rejected', 'completed', 'failed') then clock_timestamp() else c.completed_at end,
         result_code = coalesce(p_result_code, c.result_code),
         result_detail = coalesce(p_result_detail, c.result_detail),
         lease_token = case when p_new_status in ('rejected', 'completed', 'failed') then null else c.lease_token end,
         lease_expires_at = case when p_new_status in ('rejected', 'completed', 'failed') then null else c.lease_expires_at end
   where c.id = p_command_id;

  return query select p_new_status;
end;
$$;

revoke all on function public.ia_personal_set_device_command_state(uuid, uuid, uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.ia_personal_set_device_command_state(uuid, uuid, uuid, text, text, text) to service_role;

comment on function public.ia_personal_enqueue_device_command(uuid, uuid, text, jsonb, timestamptz, uuid) is
  'Service-only allowlisted enqueue. Requires active device ownership, short expiry, idempotency key and strict per-command payload validation.';
comment on function public.ia_personal_claim_device_command(uuid) is
  'Service-only atomic claim using FOR UPDATE SKIP LOCKED. Every delivered command remains awaiting local confirmation.';
comment on function public.ia_personal_set_device_command_state(uuid, uuid, uuid, text, text, text) is
  'Service-only state machine requiring the active device and current unexpired lease token; enforces confirmation before execution.';
