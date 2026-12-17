alter table private.project_events
  add column if not exists client_request_id uuid;

create unique index if not exists project_events_owner_project_request_uidx
  on private.project_events(owner_id,project_id,client_request_id)
  where client_request_id is not null;

create or replace function public.ia_personal_update_project_plan(
  p_project_id uuid,
  p_current_state text,
  p_next_step text,
  p_request_id uuid
)
returns table(id uuid,current_state text,next_step text,updated_at timestamptz)
language plpgsql
set search_path to ''
as $function$
declare
  v_owner uuid := auth.uid();
  v_name text;
  v_id uuid;
  v_current text := coalesce(btrim(p_current_state),'');
  v_next text := coalesce(btrim(p_next_step),'');
  v_details text;
  v_existing_details text;
begin
  if v_owner is null then
    raise exception 'not_authenticated' using errcode='28000';
  end if;
  if p_request_id is null then
    raise exception 'request_id_required' using errcode='22023';
  end if;
  if length(v_current)>4000 or length(v_next)>2000 then
    raise exception 'project_plan_too_long' using errcode='22023';
  end if;

  select p.id,p.name into v_id,v_name
  from private.projects p
  where p.id=p_project_id and p.owner_id=v_owner
  for update;
  if v_id is null then
    raise exception 'project_not_found' using errcode='P0002';
  end if;

  v_details := 'Estado actual: '||coalesce(nullif(v_current,''),'Sin especificar')
    ||E'\nPróximo paso: '||coalesce(nullif(v_next,''),'Sin definir');

  select e.details into v_existing_details
  from private.project_events e
  where e.owner_id=v_owner and e.project_id=v_id
    and e.client_request_id=p_request_id
  for update;

  if found then
    if v_existing_details <> v_details then
      raise exception 'idempotency_key_payload_mismatch' using errcode='22023';
    end if;
    return query select p.id,p.current_state,p.next_step,p.updated_at
      from private.projects p where p.id=v_id and p.owner_id=v_owner;
    return;
  end if;

  update private.projects p
  set current_state=v_current,next_step=v_next,updated_at=now()
  where p.id=v_id and p.owner_id=v_owner;

  insert into private.project_events(
    owner_id,project_id,event_type,title,details,client_request_id
  )
  values(v_owner,v_id,'plan_updated','Plan actualizado: '||v_name,v_details,p_request_id);

  return query select p.id,p.current_state,p.next_step,p.updated_at
    from private.projects p where p.id=v_id and p.owner_id=v_owner;
end;
$function$;

revoke all on function public.ia_personal_update_project_plan(uuid,text,text,uuid) from public;
revoke all on function public.ia_personal_update_project_plan(uuid,text,text,uuid) from anon;
grant execute on function public.ia_personal_update_project_plan(uuid,text,text,uuid) to authenticated,service_role;
