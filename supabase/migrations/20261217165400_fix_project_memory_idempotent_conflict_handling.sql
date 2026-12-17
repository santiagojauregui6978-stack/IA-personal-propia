create or replace function public.ia_personal_add_project_memory(
 p_project_id uuid,p_memory_type text,p_title text,p_content text,p_evidence text default '',p_source text default 'conversation',
 p_confidence smallint default 5,p_verification_status text default 'unverified'
)
returns table(id uuid,project_id uuid,memory_type text,title text,content text,created_at timestamptz)
language plpgsql set search_path to '' as $function$
declare v_owner uuid:=auth.uid(); v_id uuid;
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if p_memory_type not in ('fact','decision','requirement','progress','blocker','next_step','correction','reference')
  or length(trim(coalesce(p_title,'')))=0 or length(p_title)>180 or length(trim(coalesce(p_content,'')))=0 or length(p_content)>8000
  or length(coalesce(p_evidence,''))>2000 or p_confidence not between 1 and 5
  or p_verification_status not in ('unverified','confirmed','externally_verified','superseded') then
  raise exception 'invalid_project_memory' using errcode='22023';
 end if;
 if not exists(select 1 from private.projects p where p.id=p_project_id and p.owner_id=v_owner) then raise exception 'project_not_found' using errcode='P0002'; end if;
 begin
  insert into private.project_memory_entries(owner_id,project_id,memory_type,title,content,evidence,source,confidence,verification_status)
  values(v_owner,p_project_id,p_memory_type,trim(p_title),trim(p_content),coalesce(p_evidence,''),coalesce(p_source,'conversation'),p_confidence,p_verification_status)
  returning project_memory_entries.id into v_id;
 exception when unique_violation then
  select m.id into v_id from private.project_memory_entries m
  where m.owner_id=v_owner and m.project_id=p_project_id and m.verification_status<>'superseded'
   and lower(m.title)=lower(trim(p_title)) and lower(m.content)=lower(trim(p_content)) limit 1;
 end;
 if v_id is null then raise exception 'project_memory_conflict' using errcode='40001'; end if;
 if not exists(select 1 from private.project_events e where e.project_id=p_project_id and e.related_memory_id=v_id and e.title='Memoria agregada: '||trim(p_title)) then
  insert into private.project_events(owner_id,project_id,event_type,title,details,related_memory_id)
  values(v_owner,p_project_id,'note','Memoria agregada: '||trim(p_title),left(trim(p_content),1200),v_id);
 end if;
 return query select m.id,m.project_id,m.memory_type,m.title,m.content,m.created_at from private.project_memory_entries m where m.id=v_id and m.owner_id=v_owner;
end;$function$;
