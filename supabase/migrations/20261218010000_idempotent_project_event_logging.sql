create or replace function public.ia_personal_log_project_event(
  p_project_id uuid, p_event_type text, p_title text, p_details text,
  p_related_memory_id uuid, p_source_ref text, p_request_id uuid
)
returns table(id uuid, created_at timestamptz)
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_owner uuid := (select auth.uid());
  v_id uuid;
  v_created_at timestamptz;
  v_existing record;
  v_title text := trim(coalesce(p_title, ''));
  v_details text := coalesce(p_details, '');
  v_source_ref text := coalesce(p_source_ref, '');
begin
  if v_owner is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if p_request_id is null then raise exception 'request_id_required' using errcode = '22023'; end if;
  if p_event_type not in ('created','decision','change','milestone','test','deployment','error','pause','resume','note')
     or length(v_title) = 0 or length(v_title) > 180
     or length(v_details) > 8000 or length(v_source_ref) > 1000 then
    raise exception 'invalid_project_event' using errcode = '22023';
  end if;
  if not exists (select 1 from private.projects p where p.id=p_project_id and p.owner_id=v_owner) then
    raise exception 'project_not_found' using errcode = 'P0002';
  end if;
  insert into private.project_events(owner_id,project_id,event_type,title,details,related_memory_id,source_ref,client_request_id)
  values (v_owner,p_project_id,p_event_type,v_title,v_details,p_related_memory_id,v_source_ref,p_request_id)
  on conflict (owner_id,project_id,client_request_id) where client_request_id is not null
  do nothing
  returning project_events.id,project_events.created_at into v_id,v_created_at;
  if v_id is not null then return query select v_id,v_created_at; return; end if;
  select e.id,e.created_at,e.event_type,e.title,e.details,e.related_memory_id,e.source_ref
  into v_existing from private.project_events e
  where e.owner_id=v_owner and e.project_id=p_project_id and e.client_request_id=p_request_id;
  if not found then raise exception 'idempotent_event_lookup_failed' using errcode='40001'; end if;
  if v_existing.event_type is distinct from p_event_type
     or v_existing.title is distinct from v_title
     or v_existing.details is distinct from v_details
     or v_existing.related_memory_id is distinct from p_related_memory_id
     or v_existing.source_ref is distinct from v_source_ref then
    raise exception 'idempotency_key_reused' using errcode='23505';
  end if;
  return query select v_existing.id,v_existing.created_at;
end;
$function$;
revoke execute on function public.ia_personal_log_project_event(uuid,text,text,text,uuid,text,uuid) from public, anon;
grant execute on function public.ia_personal_log_project_event(uuid,text,text,text,uuid,text,uuid) to authenticated, service_role;
