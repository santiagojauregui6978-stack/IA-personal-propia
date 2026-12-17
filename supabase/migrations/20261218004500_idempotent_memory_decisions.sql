-- Make memory proposal decisions and archive retries return their existing state.
create or replace function public.ia_personal_decide_memory_proposal(
  p_proposal_id uuid,
  p_decision text
)
returns table(id uuid,status text,decided_at timestamptz)
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v private.memory_proposals%rowtype;
  v_decided timestamptz;
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode='28000'; end if;
  if p_decision not in ('approved','rejected') then
    raise exception 'invalid_decision' using errcode='22023';
  end if;
  select mp.* into v
  from private.memory_proposals mp
  where mp.id=p_proposal_id and mp.owner_id=auth.uid()
  for update;
  if not found then raise exception 'proposal_not_found' using errcode='P0002'; end if;

  if v.status <> 'pending' then
    if v.status = p_decision then
      return query select v.id,v.status,v.decided_at;
      return;
    end if;
    raise exception 'proposal_already_decided' using errcode='22023';
  end if;

  if p_decision='approved' then
    insert into private.memories(owner_id,title,content,category,tags,source,importance)
    values(auth.uid(),v.title,v.content,
      case when v.category in ('preferencia','decision','proyecto','dato','pendiente') then v.category else 'general' end,
      v.tags,v.source,v.confidence)
    on conflict(owner_id,(lower(title)),(lower(content))) where archived_at is null do nothing;
  end if;

  update private.memory_proposals mp
  set status=p_decision,decided_at=now()
  where mp.id=p_proposal_id and mp.owner_id=auth.uid()
  returning mp.decided_at into v_decided;
  return query select p_proposal_id,p_decision,v_decided;
end;
$function$;

create or replace function public.ia_personal_archive_memory(p_memory_id uuid)
returns table(id uuid,archived_at timestamptz)
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v private.memories%rowtype;
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode='28000'; end if;
  select m.* into v
  from private.memories m
  where m.id=p_memory_id and m.owner_id=auth.uid()
  for update;
  if not found then raise exception 'memory_not_found' using errcode='P0002'; end if;

  if v.archived_at is not null then
    return query select v.id,v.archived_at;
    return;
  end if;

  update private.memories m
  set archived_at=now(),updated_at=now()
  where m.id=p_memory_id and m.owner_id=auth.uid()
  returning m.id,m.archived_at into v.id,v.archived_at;
  return query select v.id,v.archived_at;
end;
$function$;

revoke all on function public.ia_personal_decide_memory_proposal(uuid,text) from public,anon;
revoke all on function public.ia_personal_archive_memory(uuid) from public,anon;
grant execute on function public.ia_personal_decide_memory_proposal(uuid,text) to authenticated,service_role;
grant execute on function public.ia_personal_archive_memory(uuid) to authenticated,service_role;
