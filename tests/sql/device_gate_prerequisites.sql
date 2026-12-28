-- Disposable Supabase-like prerequisites for the server consent migration tests.
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
CREATE SCHEMA auth;
CREATE SCHEMA private;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid LANGUAGE sql STABLE
AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
GRANT USAGE ON SCHEMA auth TO authenticated;
GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;
GRANT USAGE ON SCHEMA private TO service_role;
GRANT USAGE ON SCHEMA public TO authenticated, service_role;

CREATE TABLE private.conversations (
  id uuid PRIMARY KEY,
  owner_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title text NOT NULL DEFAULT ''
);

GRANT SELECT ON private.conversations TO service_role;

CREATE TABLE private.paired_devices (
  id uuid PRIMARY KEY,
  owner_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  status text NOT NULL,
  UNIQUE (id, owner_id)
);
ALTER TABLE private.paired_devices ENABLE ROW LEVEL SECURITY;

CREATE TABLE private.device_commands (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  device_id uuid NOT NULL,
  conversation_id uuid REFERENCES private.conversations(id) ON DELETE SET NULL,
  command_type text NOT NULL,
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  status text NOT NULL DEFAULT 'queued',
  requires_confirmation boolean NOT NULL DEFAULT true,
  idempotency_key uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  expires_at timestamptz NOT NULL,
  delivered_at timestamptz,
  lease_token uuid,
  lease_expires_at timestamptz,
  approved_at timestamptz,
  completed_at timestamptz,
  result_code text,
  result_detail text,
  UNIQUE (owner_id, idempotency_key),
  FOREIGN KEY (device_id, owner_id) REFERENCES private.paired_devices(id, owner_id)
);
ALTER TABLE private.device_commands ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE ON private.paired_devices, private.device_commands TO service_role;
