create index if not exists device_commands_device_owner_fk_idx
  on private.device_commands (device_id, owner_id);

create index if not exists device_request_nonces_device_owner_fk_idx
  on private.device_request_nonces (device_id, owner_id);
