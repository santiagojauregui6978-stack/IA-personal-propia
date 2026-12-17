create table private.device_pairing_sessions (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  code_hash bytea not null unique,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  consumed_at timestamptz,
  constraint device_pairing_code_hash_length check (octet_length(code_hash) = 32),
  constraint device_pairing_expiry_check check (expires_at > created_at),
  constraint device_pairing_consumed_check check (consumed_at is null or consumed_at >= created_at)
);
create index device_pairing_sessions_owner_expiry_idx on private.device_pairing_sessions (owner_id, expires_at desc);

create table private.paired_devices (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  public_key bytea not null,
  key_fingerprint bytea not null,
  key_algorithm text not null default 'ECDSA_P256',
  device_label text not null default 'Android',
  platform text not null default 'android',
  status text not null default 'active',
  created_at timestamptz not null default now(),
  last_seen_at timestamptz,
  revoked_at timestamptz,
  constraint paired_devices_id_owner_key unique (id, owner_id),
  constraint paired_devices_public_key_length check (octet_length(public_key) = 65),
  constraint paired_devices_fingerprint_length check (octet_length(key_fingerprint) = 32),
  constraint paired_devices_key_algorithm_check check (key_algorithm = 'ECDSA_P256'),
  constraint paired_devices_label_check check (char_length(device_label) between 1 and 80),
  constraint paired_devices_platform_check check (platform in ('android')),
  constraint paired_devices_status_check check (status in ('active', 'revoked')),
  constraint paired_devices_revoked_check check ((status = 'active' and revoked_at is null) or (status = 'revoked' and revoked_at is not null)),
  constraint paired_devices_owner_fingerprint_key unique (owner_id, key_fingerprint)
);
create index paired_devices_owner_status_idx on private.paired_devices (owner_id, status, created_at desc);

create table private.device_request_nonces (
  id uuid primary key default gen_random_uuid(),
  device_id uuid not null,
  owner_id uuid not null,
  nonce_hash bytea not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  constraint device_request_nonces_device_owner_fkey foreign key (device_id, owner_id) references private.paired_devices(id, owner_id) on delete cascade,
  constraint device_request_nonce_hash_length check (octet_length(nonce_hash) = 32),
  constraint device_request_nonce_expiry_check check (expires_at > created_at),
  constraint device_request_nonces_unique_nonce unique (device_id, nonce_hash)
);
create index device_request_nonces_expiry_idx on private.device_request_nonces (expires_at);

alter table private.device_pairing_sessions enable row level security;
alter table private.paired_devices enable row level security;
alter table private.device_request_nonces enable row level security;

revoke all on table private.device_pairing_sessions from public, anon, authenticated;
revoke all on table private.paired_devices from public, anon, authenticated;
revoke all on table private.device_request_nonces from public, anon, authenticated;
grant all on table private.device_pairing_sessions to service_role;
grant all on table private.paired_devices to service_role;
grant all on table private.device_request_nonces to service_role;

comment on table private.device_pairing_sessions is 'Short-lived, single-use pairing challenges. Only a SHA-256 hash is stored; raw codes must never be persisted.';
comment on table private.paired_devices is 'Public device keys and revocation metadata. Private keys remain in Android Keystore and are never stored here.';
comment on table private.device_request_nonces is 'Hashed one-time request nonces used to reject replayed signed device requests.';
