create or replace function public.ia_personal_set_project_memory_verification(
  p_memory_id uuid,
  p_verification_status text,
  p_request_id uuid
)
returns table(id uuid, verification_status text, updated_at timestamptz)
language plpgsql
set search_path = ''
as $function$
declare
  v_owner uuid := auth.uid();
  v_project uuid;
  v_title text;
  v_event record;
  v_event_title text;
  v_event_details text;
begin
  if v_owner is null then
    raise exception 'not_authenticated' using errcode='28000';
  end if;
  if p_request_id is null then
    raise exception 'request_id_required' using errcode='22023';
  end if;
  if p_verification_status not in ('confirmed','externally_verified','superseded') then
    raise exception 'invalid_verification_status' using errcode='22023';
  end if;

  select m.project_id,m.title
    into v_project,v_title
  from private.project_memory_entries m
  where m.id=p_memory_id and m.owner_id=v_owner
  for update;
  if v_project is null then
    raise exception 'project_memory_not_found' using errcode='P0002';
  end if;

  v_event_title := case when p_verification_status='confirmed'
    then 'Memoria confirmada: '||v_title
    else 'Estado de memoria actualizado: '||v_title end;
  v_event_details := 'Nuevo estado: '||p_verification_status;

  select e.event_type,e.title,e.details,e.related_memory_id
    into v_event
  from private.project_events e
  where e.owner_id=v_owner and e.project_id=v_project
    and e.client_request_id=p_request_id
  for update;

  if found then
    if v_event.event_type is distinct from 'decision'
       or v_event.title is distinct from v_event_title
       or v_event.details is distinct from v_event_details
       or v_event.related_memory_id is distinct from p_memory_id then
      raise exception 'idempotency_key_payload_mismatch' using errcode='22023';
    end if;
    return query select m.id,m.verification_status,m.updated_at
      from private.project_memory_entries m
      where m.id=p_memory_id and m.owner_id=v_owner;
    return;
  end if;

  update private.project_memory_entries m
    set verification_status=p_verification_status,updated_at=now()
  where m.id=p_memory_id and m.owner_id=v_owner;

  insert into private.project_events(
    owner_id,project_id,event_type,title,details,related_memory_id,client_request_id
  )
  values(v_owner,v_project,'decision',v_event_title,v_event_details,p_memory_id,p_request_id);

  return query select m.id,m.verification_status,m.updated_at
    from private.project_memory_entries m
    where m.id=p_memory_id and m.owner_id=v_owner;
end;
$function$;

revoke all on function public.ia_personal_set_project_memory_verification(uuid,text,uuid) from public, anon;
grant execute on function public.ia_personal_set_project_memory_verification(uuid,text,uuid) to authenticated, service_role;
