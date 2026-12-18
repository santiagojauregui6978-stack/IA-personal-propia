-- PARCHE DE REVISION; NO EJECUTAR DIRECTAMENTE EN PRODUCCION.
-- Limita la RPC existente a conversaciones generales y agrega una RPC
-- de proyecto que exige coincidencia exacta del project_id esperado.
-- Antes de convertirlo en migracion: reconciliar historial, revisar ACL,
-- probar con dos proyectos y sesiones authenticated en entorno aislado.

create or replace function public.ia_personal_get_conversation_summary_input(p_conversation_id uuid)
returns jsonb
language plpgsql
stable
set search_path to ''
as $function$
declare
  v_owner uuid := auth.uid();
  v_project_id uuid;
  v_result jsonb;
begin
  if v_owner is null then
    raise exception 'not_authenticated' using errcode='28000';
  end if;
  select c.project_id into v_project_id
  from private.conversations c
  where c.id = p_conversation_id and c.owner_id = v_owner;
  if not found then
    raise exception 'conversation_not_found' using errcode='P0002';
  end if;
  if v_project_id is not null then
    raise exception 'project_scope_required' using errcode='22023';
  end if;
  select jsonb_build_object(
    'summary', c.summary,
    'summary_message_count', c.summary_message_count,
    'message_count', c.message_count,
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object('role',m.role,'content',left(m.content,2500)) order by m.created_at asc)
      from (select mm.role,mm.content,mm.created_at from private.conversation_messages mm
        where mm.conversation_id=c.id and mm.owner_id=v_owner order by mm.created_at desc limit 40) m
    ),'[]'::jsonb)
  ) into v_result
  from private.conversations c
  where c.id=p_conversation_id and c.owner_id=v_owner and c.project_id is null;
  return v_result;
end;
$function$;

create or replace function public.ia_personal_get_project_conversation_summary_input(
  p_conversation_id uuid,
  p_expected_project_id uuid
)
returns jsonb
language plpgsql
stable
set search_path to ''
as $function$
declare
  v_owner uuid := auth.uid();
  v_result jsonb;
begin
  if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
  if p_expected_project_id is null then raise exception 'project_scope_required' using errcode='22023'; end if;
  select jsonb_build_object(
    'summary', c.summary,
    'summary_message_count', c.summary_message_count,
    'message_count', c.message_count,
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object('role',m.role,'content',left(m.content,2500)) order by m.created_at asc)
      from (select mm.role,mm.content,mm.created_at from private.conversation_messages mm
        where mm.conversation_id=c.id and mm.owner_id=v_owner order by mm.created_at desc limit 40) m
    ),'[]'::jsonb)
  ) into v_result
  from private.conversations c
  where c.id=p_conversation_id and c.owner_id=v_owner and c.project_id=p_expected_project_id;
  if v_result is null then raise exception 'conversation_scope_mismatch' using errcode='P0002'; end if;
  return v_result;
end;
$function$;

revoke all on function public.ia_personal_get_project_conversation_summary_input(uuid,uuid) from public;
grant execute on function public.ia_personal_get_project_conversation_summary_input(uuid,uuid) to authenticated;
