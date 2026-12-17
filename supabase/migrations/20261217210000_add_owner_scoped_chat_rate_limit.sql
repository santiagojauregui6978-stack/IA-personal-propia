create table private.chat_rate_limits (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  window_started_at timestamptz not null,
  request_count integer not null check (request_count >= 1),
  updated_at timestamptz not null
);

alter table private.chat_rate_limits enable row level security;

revoke all on table private.chat_rate_limits from public, anon, authenticated;
grant select, insert, update, delete on table private.chat_rate_limits to service_role;

create or replace function public.ia_personal_check_chat_rate_limit(p_owner_id uuid)
returns table (
  allowed boolean,
  retry_after_seconds integer,
  request_count integer
)
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_now timestamptz := pg_catalog.clock_timestamp();
  v_window_started_at timestamptz;
  v_request_count integer;
begin
  if p_owner_id is null then
    raise exception 'owner_id_required';
  end if;

  insert into private.chat_rate_limits (
    owner_id, window_started_at, request_count, updated_at
  )
  values (p_owner_id, v_now, 1, v_now)
  on conflict (owner_id) do update
  set
    window_started_at = case
      when private.chat_rate_limits.window_started_at <= v_now - interval '1 minute'
      then v_now
      else private.chat_rate_limits.window_started_at
    end,
    request_count = case
      when private.chat_rate_limits.window_started_at <= v_now - interval '1 minute'
      then 1
      else private.chat_rate_limits.request_count + 1
    end,
    updated_at = v_now
  returning private.chat_rate_limits.window_started_at,
            private.chat_rate_limits.request_count
  into v_window_started_at, v_request_count;

  return query
  select
    v_request_count <= 20,
    case
      when v_request_count > 20 then greatest(
        1,
        ceil(extract(epoch from (v_window_started_at + interval '1 minute' - v_now)))::integer
      )
      else 0
    end,
    v_request_count;
end;
$$;

revoke all on function public.ia_personal_check_chat_rate_limit(uuid) from public, anon, authenticated;
grant execute on function public.ia_personal_check_chat_rate_limit(uuid) to service_role;
