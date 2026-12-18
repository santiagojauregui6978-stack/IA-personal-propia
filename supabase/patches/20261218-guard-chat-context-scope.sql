-- PARCHE DE REVISION; NO EJECUTAR DIRECTAMENTE EN PRODUCCION.
-- Endurece ia_personal_get_chat_context para que la RPC respete el alcance
-- de la conversación incluso si se invoca directamente desde authenticated.
-- En chats generales solo devuelve otros chats/tareas generales.
-- En chats de proyecto no devuelve memoria, chats ni tareas globales;
-- el único contexto adicional es el proyecto exacto.
-- CREATE OR REPLACE conserva la ACL existente. No incluye GRANT/REVOKE.
-- Antes de convertirlo en migración: reconciliar historial, comparar ACL,
-- probar con dos proyectos y conversaciones generales en entorno aislado.

create or replace function public.ia_personal_get_chat_context(p_conversation_id uuid)
returns jsonb
language plpgsql
stable
set search_path to ''
as $function$
declare
  v_owner uuid := auth.uid();
  v_context jsonb;
  v_project_id uuid;
begin
  if v_owner is null then
    raise exception 'not_authenticated' using errcode='28000';
  end if;

  select c.project_id into v_project_id
  from private.conversations c
  where c.id=p_conversation_id and c.owner_id=v_owner;

  if not found then
    raise exception 'conversation_not_found' using errcode='P0002';
  end if;

  select jsonb_build_object(
    'current_conversation_summary',
      coalesce((select c.summary from private.conversations c
        where c.id=p_conversation_id and c.owner_id=v_owner), ''),
    'approved_memories',
      case when v_project_id is null then
        coalesce((
          select jsonb_agg(jsonb_build_object(
            'title',m.title,'content',m.content,'category',m.category,
            'importance',m.importance,'updated_at',m.updated_at
          ) order by m.importance desc,m.updated_at desc)
          from (
            select mm.title,mm.content,mm.category,mm.importance,mm.updated_at
            from private.memories mm
            where mm.owner_id=v_owner and mm.archived_at is null
            order by mm.importance desc,mm.updated_at desc limit 12
          ) m
        ), '[]'::jsonb)
      else '[]'::jsonb end,
    'recent_conversations',
      case when v_project_id is null then
        coalesce((
          select jsonb_agg(jsonb_build_object(
            'title',r.title,'summary',r.summary,'messages',r.messages
          ) order by r.updated_at desc)
          from (
            select c.title,c.summary,c.updated_at,
              (select coalesce(jsonb_agg(jsonb_build_object(
                'role',x.role,'content',x.content
              ) order by x.created_at asc), '[]'::jsonb)
               from (
                 select m.role,left(m.content,900) as content,m.created_at
                 from private.conversation_messages m
                 where m.conversation_id=c.id and m.owner_id=v_owner
                 order by m.created_at desc limit 2
               ) x) as messages
            from private.conversations c
            where c.owner_id=v_owner and c.id<>p_conversation_id
              and c.project_id is null
            order by c.updated_at desc limit 4
          ) r
        ), '[]'::jsonb)
      else '[]'::jsonb end,
    'active_tasks',
      case when v_project_id is null then
        coalesce((
          select jsonb_agg(jsonb_build_object(
            'title',t.title,'description',left(t.description,700),
            'status',t.status,
            'last_progress',left(coalesce(t.metadata->>'worker_last_note',''),700),
            'next_step',left(coalesce(t.metadata->>'worker_next_step',''),500)
          ) order by t.priority desc,t.updated_at desc)
          from (
            select tt.title,tt.description,tt.status,tt.metadata,
              tt.priority,tt.updated_at
            from private.tasks tt
            where tt.owner_id=v_owner
              and tt.project_id is null
              and tt.status in ('pending','in_progress','paused')
            order by tt.priority desc,tt.updated_at desc limit 8
          ) t
        ), '[]'::jsonb)
      else '[]'::jsonb end,
    'project_context',
      case when v_project_id is null then null
      else public.ia_personal_get_project_context(v_project_id) end
  ) into v_context;

  return v_context;
end;
$function$;
