-- Add child-side indexes for private foreign keys whose leading columns
-- were not covered by an existing index. These support parent deletes/updates
-- and owner-scoped joins without changing row data or access policies.

create index if not exists conversation_messages_conversation_owner_fk_idx
  on private.conversation_messages (conversation_id, owner_id);

create index if not exists conversations_project_owner_fk_idx
  on private.conversations (project_id, owner_id);

create index if not exists device_commands_conversation_fk_idx
  on private.device_commands (conversation_id)
  where conversation_id is not null;

create index if not exists project_events_project_owner_fk_idx
  on private.project_events (project_id, owner_id);

create index if not exists project_events_related_memory_fk_idx
  on private.project_events (related_memory_id)
  where related_memory_id is not null;

create index if not exists project_memory_entries_project_owner_fk_idx
  on private.project_memory_entries (project_id, owner_id);

create index if not exists project_memory_entries_supersedes_fk_idx
  on private.project_memory_entries (supersedes_id)
  where supersedes_id is not null;

create index if not exists tasks_project_owner_fk_idx
  on private.tasks (project_id, owner_id);
