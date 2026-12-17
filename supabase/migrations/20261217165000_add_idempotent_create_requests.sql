create table private.api_idempotency_requests (
  owner_id uuid not null references auth.users(id) on delete cascade,
  request_id uuid not null,
  operation text not null,
  request_payload jsonb not null,
  response jsonb,
  created_at timestamptz not null default now(),
  primary key(owner_id,request_id)
);
alter table private.api_idempotency_requests enable row level security;
revoke all on table private.api_idempotency_requests from public, anon, authenticated;

create or replace function public.ia_personal_create_task_idempotent(
  p_request_id uuid,p_title text,p_description text,p_priority smallint,p_due_at timestamptz
) returns jsonb language plpgsql security definer set search_path to '' as $function$
declare v_owner uuid:=auth.uid(); v_payload jsonb; v_operation text:='create_task'; v_response jsonb;
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if p_request_id is null then raise exception 'request_id_required' using errcode='22023'; end if;
 v_payload:=jsonb_build_object('title',p_title,'description',coalesce(p_description,''),'priority',coalesce(p_priority,3),'due_at',p_due_at);
 insert into private.api_idempotency_requests(owner_id,request_id,operation,request_payload)
 values(v_owner,p_request_id,v_operation,v_payload) on conflict(owner_id,request_id) do nothing;
 select r.operation,r.request_payload,r.response into v_operation,v_payload,v_response
 from private.api_idempotency_requests r where r.owner_id=v_owner and r.request_id=p_request_id for update;
 if v_operation<>'create_task' or v_payload is distinct from jsonb_build_object('title',p_title,'description',coalesce(p_description,''),'priority',coalesce(p_priority,3),'due_at',p_due_at) then
  raise exception 'idempotency_key_reused' using errcode='22023';
 end if;
 if v_response is not null then return v_response; end if;
 select to_jsonb(x) into v_response from public.ia_personal_create_task(p_title,p_description,p_priority,p_due_at) x;
 update private.api_idempotency_requests set response=v_response where owner_id=v_owner and request_id=p_request_id;
 return v_response;
end;$function$;
revoke all on function public.ia_personal_create_task_idempotent(uuid,text,text,smallint,timestamptz) from public,anon,authenticated;
grant execute on function public.ia_personal_create_task_idempotent(uuid,text,text,smallint,timestamptz) to authenticated,service_role;

create or replace function public.ia_personal_create_project_task_idempotent(
 p_request_id uuid,p_project_id uuid,p_title text,p_description text,p_priority smallint,p_due_at timestamptz
) returns jsonb language plpgsql security definer set search_path to '' as $function$
declare v_owner uuid:=auth.uid(); v_payload jsonb; v_operation text:='create_project_task'; v_response jsonb;
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if p_request_id is null then raise exception 'request_id_required' using errcode='22023'; end if;
 v_payload:=jsonb_build_object('project_id',p_project_id,'title',p_title,'description',coalesce(p_description,''),'priority',coalesce(p_priority,3),'due_at',p_due_at);
 insert into private.api_idempotency_requests(owner_id,request_id,operation,request_payload)
 values(v_owner,p_request_id,v_operation,v_payload) on conflict(owner_id,request_id) do nothing;
 select r.operation,r.request_payload,r.response into v_operation,v_payload,v_response
 from private.api_idempotency_requests r where r.owner_id=v_owner and r.request_id=p_request_id for update;
 if v_operation<>'create_project_task' or v_payload is distinct from jsonb_build_object('project_id',p_project_id,'title',p_title,'description',coalesce(p_description,''),'priority',coalesce(p_priority,3),'due_at',p_due_at) then
  raise exception 'idempotency_key_reused' using errcode='22023';
 end if;
 if v_response is not null then return v_response; end if;
 select to_jsonb(x) into v_response from public.ia_personal_create_project_task(p_project_id,p_title,p_description,p_priority,p_due_at) x;
 update private.api_idempotency_requests set response=v_response where owner_id=v_owner and request_id=p_request_id;
 return v_response;
end;$function$;
revoke all on function public.ia_personal_create_project_task_idempotent(uuid,uuid,text,text,smallint,timestamptz) from public,anon,authenticated;
grant execute on function public.ia_personal_create_project_task_idempotent(uuid,uuid,text,text,smallint,timestamptz) to authenticated,service_role;

create or replace function public.ia_personal_create_conversation_idempotent(
 p_request_id uuid,p_title text,p_project_id uuid
) returns jsonb language plpgsql security definer set search_path to '' as $function$
declare v_owner uuid:=auth.uid(); v_payload jsonb; v_operation text:='create_conversation'; v_response jsonb;
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if p_request_id is null then raise exception 'request_id_required' using errcode='22023'; end if;
 v_payload:=jsonb_build_object('title',coalesce(p_title,'Nueva conversación'),'project_id',p_project_id);
 insert into private.api_idempotency_requests(owner_id,request_id,operation,request_payload)
 values(v_owner,p_request_id,v_operation,v_payload) on conflict(owner_id,request_id) do nothing;
 select r.operation,r.request_payload,r.response into v_operation,v_payload,v_response
 from private.api_idempotency_requests r where r.owner_id=v_owner and r.request_id=p_request_id for update;
 if v_operation<>'create_conversation' or v_payload is distinct from jsonb_build_object('title',coalesce(p_title,'Nueva conversación'),'project_id',p_project_id) then
  raise exception 'idempotency_key_reused' using errcode='22023';
 end if;
 if v_response is not null then return v_response; end if;
 select to_jsonb(x) into v_response from public.ia_personal_create_conversation(p_title,p_project_id) x;
 update private.api_idempotency_requests set response=v_response where owner_id=v_owner and request_id=p_request_id;
 return v_response;
end;$function$;
revoke all on function public.ia_personal_create_conversation_idempotent(uuid,text,uuid) from public,anon,authenticated;
grant execute on function public.ia_personal_create_conversation_idempotent(uuid,text,uuid) to authenticated,service_role;

create or replace function public.ia_personal_create_project_idempotent(
 p_request_id uuid,p_slug text,p_name text,p_description text
) returns jsonb language plpgsql security definer set search_path to '' as $function$
declare v_owner uuid:=auth.uid(); v_payload jsonb; v_operation text:='create_project'; v_response jsonb;
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if p_request_id is null then raise exception 'request_id_required' using errcode='22023'; end if;
 v_payload:=jsonb_build_object('slug',p_slug,'name',p_name,'description',coalesce(p_description,''));
 insert into private.api_idempotency_requests(owner_id,request_id,operation,request_payload)
 values(v_owner,p_request_id,v_operation,v_payload) on conflict(owner_id,request_id) do nothing;
 select r.operation,r.request_payload,r.response into v_operation,v_payload,v_response
 from private.api_idempotency_requests r where r.owner_id=v_owner and r.request_id=p_request_id for update;
 if v_operation<>'create_project' or v_payload is distinct from jsonb_build_object('slug',p_slug,'name',p_name,'description',coalesce(p_description,'')) then
  raise exception 'idempotency_key_reused' using errcode='22023';
 end if;
 if v_response is not null then return v_response; end if;
 select to_jsonb(x) into v_response from public.ia_personal_create_project(p_slug,p_name,p_description) x;
 update private.api_idempotency_requests set response=v_response where owner_id=v_owner and request_id=p_request_id;
 return v_response;
end;$function$;
revoke all on function public.ia_personal_create_project_idempotent(uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.ia_personal_create_project_idempotent(uuid,text,text,text) to authenticated,service_role;
