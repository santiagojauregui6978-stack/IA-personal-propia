alter table private.project_events drop constraint project_events_event_type_check;
alter table private.project_events add constraint project_events_event_type_check
check (event_type = any (array[
 'created','decision','change','milestone','test','deployment','error','pause','resume','note',
 'task_created','task_status_changed','plan_updated'
]::text[]));
