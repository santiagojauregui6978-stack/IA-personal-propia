drop function if exists public.ia_personal_set_task_status(uuid,text,text);
create function public.ia_personal_set_task_status(
  p_task_id uuid,
  p_status text,
  p_note text,
  p_expected_status text
)
returns table(id uuid, status text, updated_at timestamptz, completed_at timestamptz)
language plpgsql
set search_path to ''
as $function$
declare
  v_id uuid;
  v_status text;
  v_updated timestamptz;
  v_completed timestamptz;
  v_project_id uuid;
  v_title text;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode='28000';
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

  if not found then raise exception 'task_not_found' using errcode='P0002'; end if;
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

  insert into private.task_events(task_id,owner_id,event_type,note)
  values(v_id,auth.uid(),'status_changed',left(coalesce(p_note,''),1000));

  if v_project_id is not null then
    insert into private.project_events(owner_id,project_id,event_type,title,details,source_ref)
    values(auth.uid(),v_project_id,'task_status_changed','Tarea: '||v_title,
      'Nuevo estado: '||v_status||case when coalesce(p_note,'')<>'' then E'\n'||left(p_note,800) else '' end,v_id::text);
  end if;

  return query select v_id,v_status,v_updated,v_completed;
end;
$function$;
revoke all on function public.ia_personal_set_task_status(uuid,text,text,text) from public, anon, authenticated;
grant execute on function public.ia_personal_set_task_status(uuid,text,text,text) to authenticated, service_role;
