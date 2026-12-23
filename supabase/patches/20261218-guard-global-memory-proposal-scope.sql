-- PATCH DE REVISION; NO EJECUTAR DIRECTAMENTE EN PRODUCCION.
-- Antes de convertirlo en migracion:
-- 1) reconciliar el historial remoto/local;
-- 2) recuperar y comparar la definicion original y los grants;
-- 3) probar con sesiones authenticated en entorno aislado.
--
-- Defensa adicional: una propuesta de memoria personal general solo puede
-- originarse en una conversacion general (project_id IS NULL).
-- No cambia datos, tablas, permisos ni configuracion del proveedor.

create or replace function public.ia_personal_create_memory_proposals(
  p_conversation_id uuid,
  p_items jsonb
)
returns table(created_count integer)
language plpgsql
set search_path to ''
as $function$
declare
  v_owner uuid := auth.uid();
  v_project_id uuid;
  v_item jsonb;
  v_title text;
  v_content text;
  v_category text;
  v_evidence text;
  v_confidence smallint;
  v_tags text[];
  v_created integer := 0;
  v_rows integer;
begin
  if v_owner is null then
    raise exception 'not_authenticated' using errcode='28000';
  end if;

  select c.project_id
    into v_project_id
  from private.conversations c
  where c.id = p_conversation_id
    and c.owner_id = v_owner;

  if not found then
    raise exception 'conversation_not_found' using errcode='P0002';
  end if;

  if v_project_id is not null then
    raise exception 'conversation_scope_mismatch' using errcode='22023';
  end if;

  if jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) > 3 then
    raise exception 'invalid_proposal_items' using errcode='22023';
  end if;

  for v_item in
    select value from jsonb_array_elements(p_items)
  loop
    v_title := left(btrim(coalesce(v_item->>'title','')),120);
    v_content := btrim(coalesce(v_item->>'content',''));
    v_category := coalesce(v_item->>'category','dato');
    v_evidence := left(btrim(coalesce(v_item->>'evidence','')),1000);
    v_confidence := greatest(
      1,
      least(5,coalesce((v_item->>'confidence')::integer,3))
    )::smallint;

    if v_title = ''
       or char_length(v_content) < 12
       or char_length(v_content) > 4000
       or v_evidence = ''
       or v_category not in ('preferencia','decision','proyecto','dato','pendiente') then
      continue;
    end if;

    select coalesce(array_agg(tag),'{}'::text[])
      into v_tags
    from (
      select left(btrim(value),32) as tag
      from jsonb_array_elements_text(
        case
          when jsonb_typeof(v_item->'tags') = 'array' then v_item->'tags'
          else '[]'::jsonb
        end
      ) as t(value)
      where btrim(value) <> ''
      limit 8
    ) tags;

    if exists (
      select 1
      from private.memory_proposals mp
      where mp.owner_id = v_owner
        and mp.status = 'pending'
        and lower(mp.title) = lower(v_title)
        and lower(mp.content) = lower(v_content)
    )
    or exists (
      select 1
      from private.memories m
      where m.owner_id = v_owner
        and m.archived_at is null
        and lower(m.title) = lower(v_title)
        and lower(m.content) = lower(v_content)
    ) then
      continue;
    end if;

    insert into private.memory_proposals(
      owner_id,title,content,category,source,confidence,tags,
      knowledge_kind,verification_status,evidence,status
    )
    values(
      v_owner,v_title,v_content,v_category,
      'conversación:'||p_conversation_id::text,
      v_confidence,v_tags,'user_statement','confirmed',v_evidence,'pending'
    )
    on conflict(owner_id,(lower(title)),(lower(content)))
      where status='pending'
    do nothing;

    get diagnostics v_rows = row_count;
    v_created := v_created + v_rows;
  end loop;

  return query select v_created;
end;
$function$;

-- No se incluyen GRANT/REVOKE: deben preservarse y verificarse
-- comparando el estado remoto antes de cualquier migracion autorizada.
