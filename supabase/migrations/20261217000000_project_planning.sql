-- Planificación por proyecto. Esta migración documenta el SQL aplicado al proyecto Supabase.
-- Todas las operaciones de proyecto validan auth.uid(); no se concede ejecución a anon.

alter table private.tasks add column if not exists project_id uuid;

do $$
begin
 if not exists (
  select 1 from pg_constraint
  where conname='tasks_project_owner_fkey'
    and conrelid='private.tasks'::regclass
 ) then
  alter table private.tasks add constraint tasks_project_owner_fkey
   foreign key(project_id,owner_id)
   references private.projects(id,owner_id)
   on delete cascade;
 end if;
end $$;

create index if not exists tasks_owner_project_status_idx
 on private.tasks(owner_id,project_id,status,priority desc,created_at desc);

create or replace function public.ia_personal_create_project_task(
 p_project_id uuid,p_title text,p_description text default '',
 p_priority smallint default 3,p_due_at timestamptz default null
)
returns table(id uuid,title text,description text,status text,priority smallint,due_at timestamptz,created_at timestamptz)
language plpgsql
set search_path=''
as $$
declare v_owner uuid := (select auth.uid()); v_id uuid;
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if p_title is null or length(btrim(p_title))<1 or length(p_title)>160 then raise exception 'invalid_title' using errcode='22023'; end if;
 if coalesce(length(p_description),0)>4000 then raise exception 'description_too_long' using errcode='22023'; end if;
 if coalesce(p_priority,3) not between 1 and 5 then raise exception 'invalid_priority' using errcode='22023'; end if;
 if not exists(select 1 from private.projects p where p.id=p_project_id and p.owner_id=v_owner and p.status='active') then
  raise exception 'project_not_found_or_inactive' using errcode='P0002';
 end if;
 insert into private.tasks(owner_id,project_id,title,description,priority,due_at)
 values(v_owner,p_project_id,btrim(p_title),coalesce(p_description,''),coalesce(p_priority,3),p_due_at)
 returning private.tasks.id into v_id;
 insert into private.task_events(task_id,owner_id,event_type,note)
 values(v_id,v_owner,'created','Tarea creada dentro del proyecto.');
 insert into private.project_events(owner_id,project_id,event_type,title,details,source_ref)
 values(v_owner,p_project_id,'task_created','Nueva tarea: '||btrim(p_title),coalesce(p_description,''),v_id::text);
 return query select t.id,t.title,t.description,t.status,t.priority,t.due_at,t.created_at
 from private.tasks t where t.id=v_id and t.owner_id=v_owner;
end;
$$;
revoke all on function public.ia_personal_create_project_task(uuid,text,text,smallint,timestamptz) from public,anon;
grant execute on function public.ia_personal_create_project_task(uuid,text,text,smallint,timestamptz) to authenticated;

create or replace function public.ia_personal_list_project_tasks(p_project_id uuid)
returns table(id uuid,title text,description text,status text,priority smallint,due_at timestamptz,created_at timestamptz,updated_at timestamptz,completed_at timestamptz)
language plpgsql
stable
set search_path=''
as $$
declare v_owner uuid := (select auth.uid());
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if not exists(select 1 from private.projects p where p.id=p_project_id and p.owner_id=v_owner) then
  raise exception 'project_not_found' using errcode='P0002';
 end if;
 return query select t.id,t.title,t.description,t.status,t.priority,t.due_at,t.created_at,t.updated_at,t.completed_at
 from private.tasks t where t.owner_id=v_owner and t.project_id=p_project_id
 order by case t.status when 'in_progress' then 0 when 'pending' then 1 when 'paused' then 2 else 3 end,
 t.priority desc,t.created_at desc limit 200;
end;
$$;
revoke all on function public.ia_personal_list_project_tasks(uuid) from public,anon;
grant execute on function public.ia_personal_list_project_tasks(uuid) to authenticated;

create or replace function public.ia_personal_update_project_plan(p_project_id uuid,p_current_state text,p_next_step text)
returns table(id uuid,current_state text,next_step text,updated_at timestamptz)
language plpgsql
set search_path=''
as $$
declare v_owner uuid := (select auth.uid()); v_name text; v_id uuid;
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if length(coalesce(p_current_state,''))>4000 or length(coalesce(p_next_step,''))>2000 then
  raise exception 'project_plan_too_long' using errcode='22023';
 end if;
 update private.projects p
 set current_state=coalesce(btrim(p_current_state),''),next_step=coalesce(btrim(p_next_step),''),updated_at=now()
 where p.id=p_project_id and p.owner_id=v_owner
 returning p.id,p.name into v_id,v_name;
 if v_id is null then raise exception 'project_not_found' using errcode='P0002'; end if;
 insert into private.project_events(owner_id,project_id,event_type,title,details)
 values(v_owner,v_id,'plan_updated','Plan actualizado: '||v_name,
 'Estado actual: '||coalesce(nullif(btrim(p_current_state),''),'Sin especificar')||E'\\nPróximo paso: '||coalesce(nullif(btrim(p_next_step),''),'Sin definir'));
 return query select p.id,p.current_state,p.next_step,p.updated_at from private.projects p where p.id=v_id and p.owner_id=v_owner;
end;
$$;
revoke all on function public.ia_personal_update_project_plan(uuid,text,text) from public,anon;
grant execute on function public.ia_personal_update_project_plan(uuid,text,text) to authenticated;

create or replace function public.ia_personal_get_project_context(p_project_id uuid)
returns jsonb
language plpgsql
stable
set search_path=''
as $$
declare v_owner uuid := (select auth.uid()); v_result jsonb;
begin
 if v_owner is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 select jsonb_build_object(
  'project',jsonb_build_object('id',p.id,'slug',p.slug,'name',p.name,'description',p.description,'status',p.status,'current_state',p.current_state,'next_step',p.next_step,'updated_at',p.updated_at),
  'memory',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'type',m.memory_type,'title',m.title,'content',m.content,'evidence',m.evidence,'source',m.source,'confidence',m.confidence,'verification_status',m.verification_status,'occurred_at',m.occurred_at) order by m.occurred_at desc) from (select * from private.project_memory_entries where project_id=p.id and owner_id=v_owner and verification_status<>'superseded' order by occurred_at desc limit 60) m),'[]'::jsonb),
  'tasks',coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'title',t.title,'description',left(t.description,1200),'status',t.status,'priority',t.priority,'due_at',t.due_at,'updated_at',t.updated_at,'completed_at',t.completed_at) order by case t.status when 'in_progress' then 0 when 'pending' then 1 when 'paused' then 2 else 3 end,t.priority desc,t.created_at desc) from (select * from private.tasks where project_id=p.id and owner_id=v_owner order by created_at desc limit 100) t),'[]'::jsonb),
  'recent_events',coalesce((select jsonb_agg(jsonb_build_object('type',e.event_type,'title',e.title,'details',e.details,'created_at',e.created_at) order by e.created_at desc) from (select * from private.project_events where project_id=p.id and owner_id=v_owner order by created_at desc limit 30) e),'[]'::jsonb)
 ) into v_result from private.projects p where p.id=p_project_id and p.owner_id=v_owner;
 if v_result is null then raise exception 'project_not_found' using errcode='P0002'; end if;
 return v_result;
end;
$$;

create or replace function public.ia_personal_set_task_status(p_task_id uuid,p_status text,p_note text default '')
returns table(id uuid,status text,updated_at timestamptz,completed_at timestamptz)
language plpgsql
set search_path=''
as $$
declare v_id uuid; v_status text; v_updated timestamptz; v_completed timestamptz; v_project_id uuid; v_title text;
begin
 if auth.uid() is null then raise exception 'not_authenticated' using errcode='28000'; end if;
 if p_status not in ('pending','in_progress','paused','completed','cancelled') then raise exception 'invalid_status' using errcode='22023'; end if;
 update private.tasks t
 set status=p_status,
     started_at=case when p_status='in_progress' and t.started_at is null then now() else t.started_at end,
     completed_at=case when p_status='completed' then now() when p_status in ('pending','in_progress','paused') then null else t.completed_at end,
     next_run_at=case when p_status in ('pending','in_progress') then now() else null end,
     worker_lock_token=null,worker_lock_until=null,updated_at=now()
 where t.id=p_task_id and t.owner_id=auth.uid()
 returning t.id,t.status,t.updated_at,t.completed_at,t.project_id,t.title
 into v_id,v_status,v_updated,v_completed,v_project_id,v_title;
 if v_id is null then raise exception 'task_not_found' using errcode='P0002'; end if;
 insert into private.task_events(task_id,owner_id,event_type,note)
 values(v_id,auth.uid(),'status_changed',left(coalesce(p_note,''),1000));
 if v_project_id is not null then
  insert into private.project_events(owner_id,project_id,event_type,title,details,source_ref)
  values(auth.uid(),v_project_id,'task_status_changed','Tarea: '||v_title,
   'Nuevo estado: '||v_status||case when coalesce(p_note,'')<>'' then E'\\n'||left(p_note,800) else '' end,v_id::text);
 end if;
 return query select v_id,v_status,v_updated,v_completed;
end;
$$;
