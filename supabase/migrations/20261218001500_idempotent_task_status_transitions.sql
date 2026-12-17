-- Idempotent task status transitions for chat retries.
alter table private.task_events
  add column if not exists client_request_id uuid;

create unique index if not exists task_events_owner_task_request_id_uidx
  on private.task_events(owner_id, task_id, client_request_id)
  where client_request_id is not null;

create or replace function public.ia_personal_set_task_status(
  p_task_id uuid,
  p_status text,
  p_note text,
  p_expected_status text,
  p_request_id uuid
)
returns table(id uuid, status text, updated_at timestamptz, completed_at timestamptz)
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_id uuid;
  v_status text;
  v_updated timestamptz;
  v_completed timestamptz;
  v_project_id uuid;
  v_title text;
  v_existing_note text;
  v_existing_metadata jsonb;
  v_note text := left(coalesce(p_note,''),1000);
  v_metadata jsonb := jsonb_build_object(
    'requested_status',p_status,
    'expected_status',p_expected_status,
    'note',left(coalesce(p_note,''),1000)
  );
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode='28000';
  end if;
  if p_request_id is null then
    raise exception 'request_id_required' using errcode='22023';
  end if;
  if p_status not in ('pending','in_progress','paused','completed','cancelled')
     or p_expected_status not in ('pending','in_progress','paused','completed','cancelled') then
    raise exception 'invalid_status' using errcode='22023';
  end if;

  select t.id,t.status,t.updated_at,t.completed_at,t.project_id,t.title
    into v_id,v_status,v_updated,v_completed,v_project_id,v_title
  from private.tasks t
  where t.id=p_task_id and t.owner_id=auth.uid()
  for update;

  if not found then
    raise exception 'task_not_found' using errcode='P0002';
  end if;

  select e.note,e.metadata
    into v_existing_note,v_existing_metadata
  from private.task_events e
  where e.owner_id=auth.uid()
    and e.task_id=v_id
    and e.client_request_id=p_request_id
  for update;

  if found then
    if v_existing_note is distinct from v_note
       or v_existing_metadata is distinct from v_metadata then
      raise exception 'idempotency_key_payload_mismatch' using errcode='22023';
    end if;
    return query select v_id,v_status,v_updated,v_completed;
    return;
  end if;

  if v_status <> p_expected_status then
    raise exception 'task_status_conflict' using errcode='40001';
  end if;

  if v_status = p_status then
    return query select v_id,v_status,v_updated,v_completed;
    return;
  end if;

  update private.tasks t
  set status=p_status,
      started_at=case when p_status='in_progress' and t.started_at is null then now() else t.started_at end,
      completed_at=case when p_status='completed' then now() when p_status in ('pending','in_progress','paused') then null else t.completed_at end,
      next_run_at=case when p_status in ('pending','in_progress') then now() else t.next_run_at end,
      worker_lock_token=null,
      worker_lock_until=null,
      updated_at=now()
  where t.id=v_id and t.owner_id=auth.uid()
  returning t.status,t.updated_at,t.completed_at
  into v_status,v_updated,v_completed;

  insert into private.task_events(task_id,owner_id,event_type,note,metadata,client_request_id)
  values(v_id,auth.uid(),'status_changed',v_note,v_metadata,p_request_id);

  if v_project_id is not null then
    insert into private.project_events(owner_id,project_id,event_type,title,details,source_ref,client_request_id)
    values(auth.uid(),v_project_id,'task_status_changed','Tarea: '||v_title,
      'Nuevo estado: '||v_status||case when coalesce(p_note,'')<>'' then E'\n'||left(p_note,800) else '' end,
      v_id::text,p_request_id);
  end if;

  return query select v_id,v_status,v_updated,v_completed;
end;
$function$;

revoke all on function public.ia_personal_set_task_status(uuid,text,text,text,uuid) from public, anon;
grant execute on function public.ia_personal_set_task_status(uuid,text,text,text,uuid) to authenticated, service_role;
