alter table private.conversation_messages
  add column if not exists client_request_id uuid;

create unique index if not exists conversation_messages_owner_conversation_request_uidx
  on private.conversation_messages(owner_id, conversation_id, client_request_id)
  where client_request_id is not null;

create or replace function public.ia_personal_add_user_message(
  p_conversation_id uuid,
  p_content text,
  p_request_id uuid
)
returns table(id uuid, created_at timestamptz)
language plpgsql
set search_path to ''
as $function$
declare
  v_id uuid;
  v_created_at timestamptz;
  v_existing_content text;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode='28000';
  end if;
  if p_request_id is null then
    raise exception 'request_id_required' using errcode='22023';
  end if;
  if p_content is null or length(trim(p_content))=0 or length(p_content)>12000 then
    raise exception 'invalid_message' using errcode='22023';
  end if;
  if not exists (
    select 1 from private.conversations c
    where c.id=p_conversation_id and c.owner_id=auth.uid()
  ) then
    raise exception 'conversation_not_found' using errcode='P0002';
  end if;

  select m.id,m.created_at,m.content
    into v_id,v_created_at,v_existing_content
  from private.conversation_messages m
  where m.owner_id=auth.uid()
    and m.conversation_id=p_conversation_id
    and m.client_request_id=p_request_id;

  if found then
    if v_existing_content <> trim(p_content) then
      raise exception 'idempotency_key_payload_mismatch' using errcode='22023';
    end if;
    return query select v_id,v_created_at;
    return;
  end if;

  begin
    insert into private.conversation_messages(
      conversation_id,owner_id,role,content,client_request_id
    )
    values(p_conversation_id,auth.uid(),'user',trim(p_content),p_request_id)
    returning private.conversation_messages.id,private.conversation_messages.created_at
      into v_id,v_created_at;
  exception when unique_violation then
    select m.id,m.created_at,m.content
      into v_id,v_created_at,v_existing_content
    from private.conversation_messages m
    where m.owner_id=auth.uid()
      and m.conversation_id=p_conversation_id
      and m.client_request_id=p_request_id;
    if not found then
      raise;
    end if;
    if v_existing_content <> trim(p_content) then
      raise exception 'idempotency_key_payload_mismatch' using errcode='22023';
    end if;
    return query select v_id,v_created_at;
    return;
  end;

  update private.conversations c
    set message_count=least(c.message_count+1,300),updated_at=now()
  where c.id=p_conversation_id and c.owner_id=auth.uid();

  return query select v_id,v_created_at;
end;
$function$;

revoke all on function public.ia_personal_add_user_message(uuid,text,uuid) from public;
revoke all on function public.ia_personal_add_user_message(uuid,text,uuid) from anon;
grant execute on function public.ia_personal_add_user_message(uuid,text,uuid) to authenticated,service_role;
