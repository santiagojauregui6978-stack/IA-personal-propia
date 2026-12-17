create unique index memory_proposals_owner_title_content_pending_uidx
on private.memory_proposals(owner_id,lower(title),lower(content)) where status='pending';
create unique index memories_owner_title_content_active_uidx
on private.memories(owner_id,lower(title),lower(content)) where archived_at is null;
create unique index project_memory_owner_project_title_content_active_uidx
on private.project_memory_entries(owner_id,project_id,lower(title),lower(content))
where verification_status<>'superseded';

create or replace function public.ia_personal_create_memory_proposals(p_conversation_id uuid,p_items jsonb)
returns table(created_count integer)
language plpgsql set search_path to '' as $function$
declare
 v_owner uuid:=auth.uid(); v_item jsonb; v_title text; v_content text; v_category text;
 v_evidence text; v_confidence smallint; v_tags text[]; v_created integer:=0; v_rows integer;
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if not exists(select 1 from private.conversations c where c.id=p_conversation_id and c.owner_id=v_owner) then raise exception 'conversation_not_found' using errcode='P0002'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)>3 then raise exception 'invalid_proposal_items' using errcode='22023'; end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_title:=left(btrim(coalesce(v_item->>'title','')),120);
  v_content:=btrim(coalesce(v_item->>'content',''));
  v_category:=coalesce(v_item->>'category','dato');
  v_evidence:=left(btrim(coalesce(v_item->>'evidence','')),1000);
  v_confidence:=greatest(1,least(5,coalesce((v_item->>'confidence')::integer,3)))::smallint;
  if v_title='' or char_length(v_content)<12 or char_length(v_content)>4000 or v_evidence='' or v_category not in ('preferencia','decision','proyecto','dato','pendiente') then continue; end if;
  select coalesce(array_agg(tag),'{}'::text[]) into v_tags from (
   select left(btrim(value),32) as tag from jsonb_array_elements_text(case when jsonb_typeof(v_item->'tags')='array' then v_item->'tags' else '[]'::jsonb end) as t(value)
   where btrim(value)<>'' limit 8
  ) tags;
  if exists(select 1 from private.memory_proposals mp where mp.owner_id=v_owner and mp.status='pending' and lower(mp.title)=lower(v_title) and lower(mp.content)=lower(v_content))
   or exists(select 1 from private.memories m where m.owner_id=v_owner and m.archived_at is null and lower(m.title)=lower(v_title) and lower(m.content)=lower(v_content)) then continue; end if;
  insert into private.memory_proposals(owner_id,title,content,category,source,confidence,tags,knowledge_kind,verification_status,evidence,status)
  values(v_owner,v_title,v_content,v_category,'conversación:'||p_conversation_id::text,v_confidence,v_tags,'user_statement','confirmed',v_evidence,'pending')
  on conflict(owner_id,(lower(title)),(lower(content))) where status='pending' do nothing;
  get diagnostics v_rows=row_count;
  v_created:=v_created+v_rows;
 end loop;
 return query select v_created;
end;$function$;

create or replace function public.ia_personal_create_project_memory_proposals(p_conversation_id uuid,p_items jsonb)
returns table(created_count integer)
language plpgsql set search_path to '' as $function$
declare
 v_owner uuid:=auth.uid(); v_project_id uuid; v_item jsonb; v_type text; v_title text;
 v_content text; v_evidence text; v_confidence smallint; v_created integer:=0; v_memory_id uuid; v_rows integer;
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 select c.project_id into v_project_id from private.conversations c where c.id=p_conversation_id and c.owner_id=v_owner;
 if not found then raise exception 'conversation_not_found' using errcode='P0002'; end if;
 if v_project_id is null then return query select 0; return; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)>3 then raise exception 'invalid_proposal_items' using errcode='22023'; end if;
 for v_item in select value from jsonb_array_elements(p_items) loop
  v_type:=coalesce(v_item->>'memory_type',''); v_title:=left(btrim(coalesce(v_item->>'title','')),180);
  v_content:=btrim(coalesce(v_item->>'content','')); v_evidence:=left(btrim(coalesce(v_item->>'evidence','')),2000);
  v_confidence:=greatest(1,least(5,coalesce((v_item->>'confidence')::integer,3)))::smallint;
  if v_type not in ('fact','decision','requirement','progress','blocker','next_step','correction','reference') or v_title='' or char_length(v_content)<12 or char_length(v_content)>8000 or v_evidence='' then continue; end if;
  if exists(select 1 from private.project_memory_entries m where m.project_id=v_project_id and m.owner_id=v_owner and m.verification_status<>'superseded' and lower(m.title)=lower(v_title) and lower(m.content)=lower(v_content)) then continue; end if;
  v_memory_id:=null;
  insert into private.project_memory_entries(owner_id,project_id,memory_type,title,content,evidence,source,confidence,verification_status)
  values(v_owner,v_project_id,v_type,v_title,v_content,v_evidence,'chat:'||p_conversation_id::text,v_confidence,'unverified')
  on conflict(owner_id,project_id,(lower(title)),(lower(content))) where verification_status<>'superseded' do nothing
  returning id into v_memory_id;
  get diagnostics v_rows=row_count;
  if v_rows>0 then
   insert into private.project_events(owner_id,project_id,event_type,title,details,related_memory_id,source_ref)
   values(v_owner,v_project_id,'note','Propuesta de memoria: '||v_title,left(v_content,1200),v_memory_id,p_conversation_id::text);
   v_created:=v_created+1;
  end if;
 end loop;
 return query select v_created;
end;$function$;

create or replace function public.ia_personal_decide_memory_proposal(p_proposal_id uuid,p_decision text)
returns table(id uuid,status text,decided_at timestamptz)
language plpgsql set search_path to '' as $function$
declare v private.memory_proposals%rowtype; v_decided timestamptz;
begin
 if auth.uid() is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if p_decision not in ('approved','rejected') then raise exception 'invalid_decision' using errcode='22023'; end if;
 select mp.* into v from private.memory_proposals mp where mp.id=p_proposal_id and mp.owner_id=auth.uid() and mp.status='pending' for update;
 if not found then raise exception 'proposal_not_found' using errcode='P0002'; end if;
 if p_decision='approved' then
  insert into private.memories(owner_id,title,content,category,tags,source,importance)
  values(auth.uid(),v.title,v.content,case when v.category in ('preferencia','decision','proyecto','dato','pendiente') then v.category else 'general' end,v.tags,v.source,v.confidence)
  on conflict(owner_id,(lower(title)),(lower(content))) where archived_at is null do nothing;
 end if;
 update private.memory_proposals mp set status=p_decision,decided_at=now() where mp.id=p_proposal_id and mp.owner_id=auth.uid()
 returning mp.decided_at into v_decided;
 return query select p_proposal_id,p_decision,v_decided;
end;$function$;
