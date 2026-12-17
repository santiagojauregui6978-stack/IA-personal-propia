-- Make assistant replies idempotent per originating user message.
create or replace function public.ia_personal_add_assistant_message(
  p_conversation_id uuid,
  p_content text,
  p_request_id uuid
)
returns table(id uuid, content text, created_at timestamptz)
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_owner uuid := auth.uid();
  v_id uuid;
  v_content text;
  v_created_at timestamptz;
  v_inserted boolean := false;
begin
  if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
  if p_request_id is null then raise exception 'request_id_required' using errcode='22023'; end if;
  if p_content is null or length(trim(p_content))=0 or length(p_content)>24000 then
    raise exception 'invalid_message' using errcode='22023';
  end if;
  if not exists (select 1 from private.conversations c where c.id=p_conversation_id and c.owner_id=v_owner) then
    raise exception 'conversation_not_found' using errcode='P0002';
  end if;
  insert into private.conversation_messages(conversation_id,owner_id,role,content,client_request_id)
  values(p_conversation_id,v_owner,'assistant',trim(p_content),p_request_id)
  on conflict (owner_id,conversation_id,client_request_id)
    where client_request_id is not null do nothing
  returning private.conversation_messages.id,private.conversation_messages.content,private.conversation_messages.created_at
  into v_id,v_content,v_created_at;
  v_inserted := found;
  if not v_inserted then
    select m.id,m.content,m.created_at into v_id,v_content,v_created_at
    from private.conversation_messages m
    where m.owner_id=v_owner and m.conversation_id=p_conversation_id
      and m.client_request_id=p_request_id and m.role='assistant';
    if not found then raise exception 'idempotency_key_reused' using errcode='22023'; end if;
  else
    update private.conversations c set message_count=least(c.message_count+1,300),updated_at=now()
    where c.id=p_conversation_id and c.owner_id=v_owner;
  end if;
  return query select v_id,v_content,v_created_at;
end;
$function$;

create or replace function public.ia_personal_get_assistant_message_for_request(
  p_conversation_id uuid,
  p_request_id uuid
)
returns table(id uuid, content text, created_at timestamptz)
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode='28000'; end if;
  return query select m.id,m.content,m.created_at
    from private.conversation_messages m
    where m.conversation_id=p_conversation_id and m.owner_id=auth.uid()
      and m.client_request_id=p_request_id and m.role='assistant'
    limit 1;
end;
$function$;

revoke all on function public.ia_personal_add_assistant_message(uuid,text,uuid) from public, anon;
revoke all on function public.ia_personal_get_assistant_message_for_request(uuid,uuid) from public, anon;
grant execute on function public.ia_personal_add_assistant_message(uuid,text,uuid) to authenticated, service_role;
grant execute on function public.ia_personal_get_assistant_message_for_request(uuid,uuid) to authenticated, service_role;
