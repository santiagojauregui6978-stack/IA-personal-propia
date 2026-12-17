-- Cover the remaining owner foreign key and avoid per-row auth.uid() evaluation.
create index if not exists project_events_owner_fk_idx
  on private.project_events (owner_id);

alter policy memory_proposals_owner_insert
  on private.memory_proposals
  with check ((select auth.uid()) = owner_id);

alter policy memory_proposals_owner_select
  on private.memory_proposals
  using ((select auth.uid()) = owner_id);

alter policy memory_proposals_owner_update
  on private.memory_proposals
  using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);
