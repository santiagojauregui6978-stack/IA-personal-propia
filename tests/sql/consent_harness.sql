-- Isolated prototype test harness. Never run against the production Supabase project.
-- Run with a disposable PostgreSQL database as its owner (GitHub Actions service container).

\set ON_ERROR_STOP on

CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
CREATE SCHEMA auth;
CREATE SCHEMA private;

CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql
STABLE
AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

GRANT USAGE ON SCHEMA auth TO anon, authenticated;
GRANT EXECUTE ON FUNCTION auth.uid() TO anon, authenticated;
GRANT USAGE ON SCHEMA private TO authenticated, service_role;

CREATE TABLE private.execution_consents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL,
  scope text NOT NULL CHECK (scope IN ('task_autonomy', 'device_remote_execution')),
  resource_id uuid,
  actions text[] NOT NULL CHECK (cardinality(actions) BETWEEN 1 AND 12),
  status text NOT NULL CHECK (status IN ('active', 'revoked', 'expired')),
  valid_from timestamptz NOT NULL DEFAULT now(),
  valid_until timestamptz NOT NULL,
  revoked_at timestamptz,
  request_id uuid NOT NULL,
  request_fingerprint text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (owner_id, request_id),
  CHECK (valid_until > valid_from),
  CHECK ((status = 'revoked') = (revoked_at IS NOT NULL))
);

CREATE TABLE private.security_audit_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  owner_id uuid NOT NULL,
  actor_id uuid NOT NULL,
  event_type text NOT NULL CHECK (event_type IN ('consent_granted', 'consent_revoked')),
  consent_id uuid NOT NULL REFERENCES private.execution_consents(id),
  request_id uuid NOT NULL,
  request_fingerprint text NOT NULL,
  outcome text NOT NULL CHECK (outcome IN ('success')),
  occurred_at timestamptz NOT NULL DEFAULT now(),
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  UNIQUE (owner_id, request_id)
);

REVOKE ALL ON private.execution_consents, private.security_audit_events FROM PUBLIC, anon, authenticated;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA private FROM PUBLIC, anon, authenticated;

-- Failure-injection triggers prove each RPC is atomic across its two tables.
CREATE OR REPLACE FUNCTION private.test_reject_audit_insert()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF current_setting('test.fail_audit_insert', true) = 'on' THEN
    RAISE EXCEPTION 'injected_audit_insert_failure';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION private.test_reject_consent_revoke()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF NEW.status = 'revoked'
     AND current_setting('test.fail_consent_update', true) = 'on' THEN
    RAISE EXCEPTION 'injected_consent_update_failure';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER test_reject_audit_insert
BEFORE INSERT ON private.security_audit_events
FOR EACH ROW EXECUTE FUNCTION private.test_reject_audit_insert();

CREATE TRIGGER test_reject_consent_revoke
BEFORE UPDATE ON private.execution_consents
FOR EACH ROW EXECUTE FUNCTION private.test_reject_consent_revoke();

CREATE OR REPLACE FUNCTION public.grant_execution_consent(
  p_scope text,
  p_resource_id uuid,
  p_actions text[],
  p_valid_until timestamptz,
  p_request_id uuid,
  p_request_fingerprint text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_owner uuid := auth.uid();
  v_id uuid;
  v_existing private.execution_consents%ROWTYPE;
  v_existing_audit private.security_audit_events%ROWTYPE;
  v_allowed text[];
BEGIN
  IF v_owner IS NULL THEN
    RAISE EXCEPTION 'not_authenticated' USING ERRCODE = '28000';
  END IF;
  IF p_scope IS NULL OR p_scope NOT IN ('task_autonomy', 'device_remote_execution') THEN
    RAISE EXCEPTION 'invalid_consent_scope' USING ERRCODE = '22023';
  END IF;
  IF p_request_id IS NULL OR coalesce(length(p_request_fingerprint), 0) NOT BETWEEN 1 AND 128 THEN
    RAISE EXCEPTION 'invalid_idempotency' USING ERRCODE = '22023';
  END IF;
  IF p_valid_until IS NULL OR p_valid_until <= now() OR p_valid_until > now() + interval '90 days' THEN
    RAISE EXCEPTION 'invalid_consent_expiry' USING ERRCODE = '22023';
  END IF;
  v_allowed := CASE p_scope
    WHEN 'task_autonomy' THEN ARRAY['plan_task', 'update_task_status']
    ELSE ARRAY['open_whatsapp', 'open_chrome', 'open_camera', 'show_alarms']
  END;
  IF p_actions IS NULL OR cardinality(p_actions) < 1 OR cardinality(p_actions) > 12
     OR EXISTS (SELECT 1 FROM unnest(p_actions) a WHERE a IS NULL OR NOT (a = ANY(v_allowed)))
     OR cardinality(ARRAY(SELECT DISTINCT unnest(p_actions))) <> cardinality(p_actions) THEN
    RAISE EXCEPTION 'invalid_consent_actions' USING ERRCODE = '22023';
  END IF;
  IF p_resource_id IS NULL THEN
    RAISE EXCEPTION 'consent_scope_requires_resource' USING ERRCODE = '22023';
  END IF;
  INSERT INTO private.execution_consents(
    owner_id, scope, resource_id, actions, status, valid_until, request_id, request_fingerprint
  ) VALUES (
    v_owner, p_scope, p_resource_id, p_actions, 'active', p_valid_until, p_request_id, p_request_fingerprint
  ) ON CONFLICT (owner_id, request_id) DO NOTHING
  RETURNING id INTO v_id;

  IF v_id IS NULL THEN
    SELECT * INTO v_existing
    FROM private.execution_consents
    WHERE owner_id = v_owner AND request_id = p_request_id
    FOR UPDATE;
    IF NOT FOUND OR v_existing.request_fingerprint <> p_request_fingerprint
       OR v_existing.scope <> p_scope
       OR v_existing.resource_id IS DISTINCT FROM p_resource_id
       OR v_existing.actions <> p_actions
       OR v_existing.valid_until <> p_valid_until THEN
      RAISE EXCEPTION 'idempotency_payload_conflict' USING ERRCODE = '23505';
    END IF;
    SELECT * INTO v_existing_audit
    FROM private.security_audit_events
    WHERE owner_id = v_owner AND request_id = p_request_id;
    IF NOT FOUND OR v_existing_audit.event_type <> 'consent_granted'
       OR v_existing_audit.consent_id <> v_existing.id
       OR v_existing_audit.request_fingerprint <> p_request_fingerprint
       OR v_existing_audit.actor_id <> v_owner
       OR v_existing_audit.outcome <> 'success' THEN
      RAISE EXCEPTION 'consent_grant_audit_invariant_broken' USING ERRCODE = '23514';
    END IF;
    RETURN v_existing.id;
  END IF;

  INSERT INTO private.security_audit_events(
    owner_id, actor_id, event_type, consent_id, request_id, request_fingerprint, outcome, details
  ) VALUES (
    v_owner, v_owner, 'consent_granted', v_id, p_request_id, p_request_fingerprint, 'success',
    jsonb_build_object('scope', p_scope, 'resource_id', p_resource_id, 'actions', p_actions)
  );
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.revoke_execution_consent(
  p_consent_id uuid,
  p_request_id uuid,
  p_request_fingerprint text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_owner uuid := auth.uid();
  v_consent private.execution_consents%ROWTYPE;
  v_existing_audit private.security_audit_events%ROWTYPE;
  v_audit_id bigint;
BEGIN
  IF v_owner IS NULL THEN
    RAISE EXCEPTION 'not_authenticated' USING ERRCODE = '28000';
  END IF;
  IF p_request_id IS NULL OR coalesce(length(p_request_fingerprint), 0) NOT BETWEEN 1 AND 128 THEN
    RAISE EXCEPTION 'invalid_idempotency' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_existing_audit
  FROM private.security_audit_events
  WHERE owner_id = v_owner AND request_id = p_request_id;
  IF FOUND THEN
    IF v_existing_audit.event_type <> 'consent_revoked'
       OR v_existing_audit.consent_id <> p_consent_id
       OR v_existing_audit.request_fingerprint <> p_request_fingerprint
       OR v_existing_audit.actor_id <> v_owner
       OR v_existing_audit.outcome <> 'success' THEN
      RAISE EXCEPTION 'idempotency_payload_conflict' USING ERRCODE = '23505';
    END IF;
    SELECT * INTO v_consent
    FROM private.execution_consents
    WHERE id = p_consent_id AND owner_id = v_owner
    FOR UPDATE;
    IF NOT FOUND OR v_consent.status <> 'revoked' OR v_consent.revoked_at IS NULL THEN
      RAISE EXCEPTION 'consent_revocation_audit_invariant_broken' USING ERRCODE = '23514';
    END IF;
    RETURN true;
  END IF;

  SELECT * INTO v_consent
  FROM private.execution_consents
  WHERE id = p_consent_id AND owner_id = v_owner
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'consent_not_found' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO private.security_audit_events(
    owner_id, actor_id, event_type, consent_id, request_id, request_fingerprint, outcome, details
  ) VALUES (
    v_owner, v_owner, 'consent_revoked', p_consent_id, p_request_id, p_request_fingerprint, 'success', '{}'::jsonb
  ) ON CONFLICT (owner_id, request_id) DO NOTHING
  RETURNING id INTO v_audit_id;

  IF v_audit_id IS NULL THEN
    SELECT * INTO v_existing_audit
    FROM private.security_audit_events
    WHERE owner_id = v_owner AND request_id = p_request_id;
    IF v_existing_audit.event_type <> 'consent_revoked'
       OR v_existing_audit.consent_id <> p_consent_id
       OR v_existing_audit.request_fingerprint <> p_request_fingerprint
       OR v_existing_audit.actor_id <> v_owner
       OR v_existing_audit.outcome <> 'success' THEN
      RAISE EXCEPTION 'idempotency_payload_conflict' USING ERRCODE = '23505';
    END IF;
    -- The consent row is already locked above. Recheck the post-wait tuple:
    -- a concurrent identical revoke must have committed the revoked state.
    SELECT * INTO v_consent
    FROM private.execution_consents
    WHERE id = p_consent_id AND owner_id = v_owner
    FOR UPDATE;
    IF NOT FOUND OR v_consent.status <> 'revoked' OR v_consent.revoked_at IS NULL THEN
      RAISE EXCEPTION 'consent_revocation_audit_invariant_broken' USING ERRCODE = '23514';
    END IF;
    RETURN true;
  END IF;

  IF v_consent.status <> 'revoked' THEN
    UPDATE private.execution_consents
    SET status = 'revoked', revoked_at = now()
    WHERE id = p_consent_id AND owner_id = v_owner;
  END IF;
  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.has_active_execution_consent(
  p_scope text,
  p_resource_id uuid,
  p_action text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM private.execution_consents c
    WHERE c.owner_id = auth.uid()
      AND c.scope = p_scope
      AND c.resource_id IS NOT DISTINCT FROM p_resource_id
      AND p_action = ANY(c.actions)
      AND c.status = 'active'
      AND c.valid_from <= now()
      AND c.valid_until > now()
  )
$$;

REVOKE ALL ON FUNCTION public.grant_execution_consent(text, uuid, text[], timestamptz, uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.revoke_execution_consent(uuid, uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.has_active_execution_consent(text, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.grant_execution_consent(text, uuid, text[], timestamptz, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.revoke_execution_consent(uuid, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_active_execution_consent(text, uuid, text) TO authenticated;

-- Closed mapping from the existing Android command protocol to consent actions.
-- The payload equality checks reject extra or missing JSON keys.
CREATE OR REPLACE FUNCTION private.device_command_consent_action(
  p_command_type text,
  p_payload jsonb
)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT CASE
    WHEN p_command_type = 'open_app' AND p_payload = '{"package":"com.whatsapp"}'::jsonb
      THEN 'open_whatsapp'
    WHEN p_command_type = 'open_app' AND p_payload = '{"package":"com.android.chrome"}'::jsonb
      THEN 'open_chrome'
    WHEN p_command_type = 'open_camera' AND p_payload = '{}'::jsonb
      THEN 'open_camera'
    WHEN p_command_type = 'open_alarms' AND p_payload = '{}'::jsonb
      THEN 'show_alarms'
    ELSE NULL
  END
$$;

-- This helper is intended for privileged server-side gates, never direct app access.
-- FOR SHARE serializes this authorization read against revoke_execution_consent's
-- FOR UPDATE lock for the matching consent row.
CREATE OR REPLACE FUNCTION private.lock_active_device_command_consent(
  p_owner_id uuid,
  p_device_id uuid,
  p_command_type text,
  p_payload jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_action text := private.device_command_consent_action(p_command_type, p_payload);
  v_consent_id uuid;
BEGIN
  IF p_owner_id IS NULL OR p_device_id IS NULL OR v_action IS NULL THEN
    RETURN NULL;
  END IF;
  SELECT c.id INTO v_consent_id
  FROM private.execution_consents c
  WHERE c.owner_id = p_owner_id
    AND c.scope = 'device_remote_execution'
    AND c.resource_id = p_device_id
    AND v_action = ANY(c.actions)
    AND c.status = 'active'
    AND c.valid_from <= clock_timestamp()
    AND c.valid_until > clock_timestamp()
  ORDER BY c.created_at DESC, c.id
  LIMIT 1
  FOR SHARE;
  RETURN v_consent_id;
END;
$$;

REVOKE ALL ON FUNCTION private.device_command_consent_action(text, jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.lock_active_device_command_consent(uuid, uuid, text, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION private.device_command_consent_action(text, jsonb) TO service_role;
GRANT EXECUTE ON FUNCTION private.lock_active_device_command_consent(uuid, uuid, text, jsonb) TO service_role;

-- Owner A grants one task-specific permission.
SELECT now() + interval '1 day' AS grant_expiry \gset
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', false);

-- If audit insertion fails, the consent row must roll back as well.
SELECT set_config('test.fail_audit_insert', 'on', false);
DO $$
BEGIN
  BEGIN
    PERFORM public.grant_execution_consent(
      'task_autonomy', '44444444-4444-4444-8444-444444444444', ARRAY['plan_task'],
      now() + interval '1 day', 'aaaaaaaa-0000-4000-8000-000000000031', 'atomic-grant-failure'
    );
    RAISE EXCEPTION 'grant_should_have_failed';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    IF SQLERRM <> 'injected_audit_insert_failure' THEN RAISE; END IF;
  END;
END;
$$;
SELECT set_config('test.fail_audit_insert', 'off', false);
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM private.execution_consents WHERE request_id = 'aaaaaaaa-0000-4000-8000-000000000031')
     OR EXISTS (SELECT 1 FROM private.security_audit_events WHERE request_id = 'aaaaaaaa-0000-4000-8000-000000000031') THEN
    RAISE EXCEPTION 'grant_failure_left_partial_rows';
  END IF;
END;
$$;
\echo 'PASS: failed grant leaves neither consent nor audit row'
DO $$
BEGIN
  BEGIN
    PERFORM public.grant_execution_consent(
      NULL::text, '11111111-1111-4111-8111-111111111111', ARRAY['plan_task'],
      now() + interval '1 day', 'aaaaaaaa-0000-4000-8000-000000000011', 'null-scope'
    );
    RAISE EXCEPTION 'null_scope_was_allowed';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;
  BEGIN
    PERFORM public.grant_execution_consent(
      'task_autonomy', '11111111-1111-4111-8111-111111111111', ARRAY[NULL::text],
      now() + interval '1 day', 'aaaaaaaa-0000-4000-8000-000000000012', 'null-action'
    );
    RAISE EXCEPTION 'null_action_was_allowed';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;
  BEGIN
    PERFORM public.grant_execution_consent(
      'device_remote_execution', NULL::uuid, ARRAY['open_camera'],
      now() + interval '1 day', 'aaaaaaaa-0000-4000-8000-000000000013', 'missing-device'
    );
    RAISE EXCEPTION 'unscoped_device_consent_was_allowed';
  EXCEPTION WHEN SQLSTATE '22023' THEN NULL;
  END;
END;
$$;
SELECT public.grant_execution_consent(
  'task_autonomy',
  '11111111-1111-4111-8111-111111111111',
  ARRAY['plan_task'],
  :'grant_expiry'::timestamptz,
  'aaaaaaaa-0000-4000-8000-000000000001',
  'owner-a-grant-v1'
) AS consent_a \gset

-- Idempotent retry returns the same consent and does not duplicate audit.
SELECT public.grant_execution_consent(
  'task_autonomy',
  '11111111-1111-4111-8111-111111111111',
  ARRAY['plan_task'],
  :'grant_expiry'::timestamptz,
  'aaaaaaaa-0000-4000-8000-000000000001',
  'owner-a-grant-v1'
) = :'consent_a'::uuid AS retry_same \gset
SELECT set_config('test.consent_a', :'consent_a', false);
SELECT set_config('test.grant_expiry', :'grant_expiry', false);
DO $$
BEGIN
  BEGIN
    PERFORM public.grant_execution_consent(
      'task_autonomy', '11111111-1111-4111-8111-111111111111', ARRAY['plan_task'],
      current_setting('test.grant_expiry')::timestamptz, 'aaaaaaaa-0000-4000-8000-000000000001', 'different-payload'
    );
    RAISE EXCEPTION 'grant_idempotency_conflict_was_allowed';
  EXCEPTION WHEN SQLSTATE '23505' THEN
    NULL;
  END;
END;
$$;
\if :retry_same
\echo 'PASS: idempotent retry returns original consent'
\else
\echo 'FAIL: idempotent retry changed consent'
\quit 1
\endif

SELECT public.has_active_execution_consent(
  'task_autonomy', '11111111-1111-4111-8111-111111111111', 'plan_task'
) AS owner_a_allowed \gset
\if :owner_a_allowed
\echo 'PASS: owner A sees own active consent'
\else
\echo 'FAIL: owner A cannot use own active consent'
\quit 1
\endif

-- A task consent must never authorize a device, and a device consent must
-- never authorize a task. Device permissions are bound to one exact device.
SELECT public.has_active_execution_consent(
  'device_remote_execution', '11111111-1111-4111-8111-111111111111', 'open_camera'
) AS task_cannot_authorize_device \gset
\if :task_cannot_authorize_device
\echo 'FAIL: task consent authorized a device action'
\quit 1
\else
\echo 'PASS: task consent cannot authorize device action'
\endif

SELECT public.grant_execution_consent(
  'device_remote_execution',
  '22222222-2222-4222-8222-222222222222',
  ARRAY['open_camera'],
  :'grant_expiry'::timestamptz,
  'aaaaaaaa-0000-4000-8000-000000000021',
  'owner-a-device-grant-v1'
) AS device_consent_a \gset

RESET ROLE;
SET ROLE service_role;
-- The command-to-consent mapping must be exact and closed.
DO $$
BEGIN
  IF private.device_command_consent_action('open_app', '{"package":"com.whatsapp"}'::jsonb) <> 'open_whatsapp'
     OR private.device_command_consent_action('open_app', '{"package":"com.android.chrome"}'::jsonb) <> 'open_chrome'
     OR private.device_command_consent_action('open_camera', '{}'::jsonb) <> 'open_camera'
     OR private.device_command_consent_action('open_alarms', '{}'::jsonb) <> 'show_alarms' THEN
    RAISE EXCEPTION 'valid_device_command_mapping_failed';
  END IF;
  IF private.device_command_consent_action('open_settings', '{"screen":"general"}'::jsonb) IS NOT NULL
     OR private.device_command_consent_action('open_app', '{"package":"com.whatsapp","extra":true}'::jsonb) IS NOT NULL
     OR private.device_command_consent_action('open_camera', '{"unexpected":true}'::jsonb) IS NOT NULL THEN
    RAISE EXCEPTION 'unsupported_or_non_exact_device_command_was_mapped';
  END IF;
END;
$$;
\echo 'PASS: device command mapping is closed and payload-exact'

SELECT private.lock_active_device_command_consent(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '22222222-2222-4222-8222-222222222222',
  'open_camera',
  '{}'::jsonb
) IS NOT NULL AS locked_camera_consent \gset
\if :locked_camera_consent
\echo 'PASS: exact active device consent can be locked for the server gate'
\else
\echo 'FAIL: active device consent could not be locked'
\quit 1
\endif
SELECT private.lock_active_device_command_consent(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '22222222-2222-4222-8222-222222222222',
  'open_app',
  '{"package":"com.whatsapp"}'::jsonb
) IS NULL AS unconsented_whatsapp_denied \gset
\if :unconsented_whatsapp_denied
\echo 'PASS: ungranted action is denied by device consent gate'
\else
\echo 'FAIL: ungranted action passed device consent gate'
\quit 1
\endif

RESET ROLE;
SET ROLE authenticated;

-- If the consent update fails after audit insertion, both changes must roll back.
SELECT set_config('test.device_consent_a', :'device_consent_a', false);
SELECT set_config('test.fail_consent_update', 'on', false);
DO $$
BEGIN
  BEGIN
    PERFORM public.revoke_execution_consent(
      current_setting('test.device_consent_a')::uuid,
      'aaaaaaaa-0000-4000-8000-000000000022',
      'atomic-revoke-failure'
    );
    RAISE EXCEPTION 'revoke_should_have_failed';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    IF SQLERRM <> 'injected_consent_update_failure' THEN RAISE; END IF;
  END;
END;
$$;
SELECT set_config('test.fail_consent_update', 'off', false);
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM private.execution_consents
    WHERE id = current_setting('test.device_consent_a')::uuid AND status = 'active' AND revoked_at IS NULL
  ) OR EXISTS (
    SELECT 1 FROM private.security_audit_events
    WHERE request_id = 'aaaaaaaa-0000-4000-8000-000000000022'
  ) THEN
    RAISE EXCEPTION 'revoke_failure_left_partial_rows';
  END IF;
END;
$$;
\echo 'PASS: failed revoke leaves consent active and no audit row'

SELECT public.has_active_execution_consent(
  'device_remote_execution', '22222222-2222-4222-8222-222222222222', 'open_camera'
) AS exact_device_allowed \gset
\if :exact_device_allowed
\echo 'PASS: device consent permits its exact device and action'
\else
\echo 'FAIL: exact device consent was not recognized'
\quit 1
\endif

SELECT public.has_active_execution_consent(
  'device_remote_execution', '33333333-3333-4333-8333-333333333333', 'open_camera'
) AS other_device_denied \gset
\if :other_device_denied
\echo 'FAIL: device consent leaked to another device'
\quit 1
\else
\echo 'PASS: device consent is bound to one device'
\endif

SELECT public.has_active_execution_consent(
  'device_remote_execution', '22222222-2222-4222-8222-222222222222', 'open_whatsapp'
) AS other_action_denied \gset
\if :other_action_denied
\echo 'FAIL: device consent authorized an unlisted action'
\quit 1
\else
\echo 'PASS: device consent rejects unlisted actions'
\endif

SELECT public.has_active_execution_consent(
  'task_autonomy', '22222222-2222-4222-8222-222222222222', 'plan_task'
) AS device_cannot_authorize_task \gset
\if :device_cannot_authorize_task
\echo 'FAIL: device consent authorized a task'
\quit 1
\else
\echo 'PASS: device consent cannot authorize task autonomy'
\endif

-- Once the exact device consent is revoked, the server-side gate must fail closed.
SELECT public.revoke_execution_consent(
  :'device_consent_a'::uuid,
  'aaaaaaaa-0000-4000-8000-000000000023',
  'owner-a-device-revoke-v1'
);
RESET ROLE;
SET ROLE service_role;
SELECT private.lock_active_device_command_consent(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  '22222222-2222-4222-8222-222222222222',
  'open_camera',
  '{}'::jsonb
) IS NULL AS revoked_device_denied \\gset
\\if :revoked_device_denied
\\echo 'PASS: revoked device consent blocks the server-side gate'
\\else
\\echo 'FAIL: revoked device consent still passes the server-side gate'
\\quit 1
\\endif
RESET ROLE;
SET ROLE authenticated;

-- Direct table reads/writes must be denied to the application role.
DO $$
BEGIN
  BEGIN
    PERFORM 1 FROM private.execution_consents;
    RAISE EXCEPTION 'direct_consent_read_was_allowed';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  BEGIN
    INSERT INTO private.security_audit_events(owner_id, actor_id, event_type, consent_id, request_id, outcome)
    VALUES (auth.uid(), auth.uid(), 'consent_granted', current_setting('test.consent_a')::uuid, gen_random_uuid(), 'success');
    RAISE EXCEPTION 'direct_audit_insert_was_allowed';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$$;
RESET ROLE;

-- Idempotent grant retry must not create a duplicate security audit event.
DO $$
DECLARE
  v_task_events integer;
  v_device_events integer;
BEGIN
  SELECT count(*) INTO v_task_events
  FROM private.security_audit_events
  WHERE owner_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    AND request_id = 'aaaaaaaa-0000-4000-8000-000000000001'
    AND event_type = 'consent_granted';
  SELECT count(*) INTO v_device_events
  FROM private.security_audit_events
  WHERE owner_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    AND request_id = 'aaaaaaaa-0000-4000-8000-000000000021'
    AND event_type = 'consent_granted';
  IF v_task_events <> 1 OR v_device_events <> 1 THEN
    RAISE EXCEPTION 'grant_audit_event_count_invalid: task %, device %', v_task_events, v_device_events;
  END IF;
END;
$$;
\echo 'PASS: each grant has exactly one audit event'

-- Owner B cannot see or revoke A's consent.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', false);
SELECT public.has_active_execution_consent(
  'task_autonomy', '11111111-1111-4111-8111-111111111111', 'plan_task'
) AS owner_b_denied \gset
\if :owner_b_denied
\echo 'FAIL: owner B inherited owner A consent'
\quit 1
\else
\echo 'PASS: owner B cannot use owner A consent'
\endif

DO $$
BEGIN
  BEGIN
    PERFORM public.revoke_execution_consent(
      current_setting('test.consent_a')::uuid,
      'bbbbbbbb-0000-4000-8000-000000000001',
      'owner-b-revoke'
    );
    RAISE EXCEPTION 'cross_owner_revoke_was_allowed';
  EXCEPTION WHEN SQLSTATE 'P0002' THEN
    NULL;
  END;
END;
$$;
RESET ROLE;

-- Owner A revokes; the permission must become unusable immediately.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', false);
SELECT public.revoke_execution_consent(
  :'consent_a'::uuid,
  'aaaaaaaa-0000-4000-8000-000000000002',
  'owner-a-revoke-v1'
);
-- Exact retry is accepted; reusing the key with a different payload is rejected.
SELECT public.revoke_execution_consent(
  :'consent_a'::uuid,
  'aaaaaaaa-0000-4000-8000-000000000002',
  'owner-a-revoke-v1'
);
DO $$
BEGIN
  BEGIN
    PERFORM public.revoke_execution_consent(
      current_setting('test.consent_a')::uuid,
      'aaaaaaaa-0000-4000-8000-000000000002',
      'different-revoke-payload'
    );
    RAISE EXCEPTION 'revoke_idempotency_conflict_was_allowed';
  EXCEPTION WHEN SQLSTATE '23505' THEN
    NULL;
  END;
END;
$$;
SELECT public.has_active_execution_consent(
  'task_autonomy', '11111111-1111-4111-8111-111111111111', 'plan_task'
) AS revoked_denied \gset
\if :revoked_denied
\echo 'FAIL: revoked consent remains active'
\quit 1
\else
\echo 'PASS: revocation disables permission'
\endif
RESET ROLE;

-- Anonymous users cannot execute consent RPCs; app roles cannot write audit rows.
DO $$
BEGIN
  IF has_function_privilege('anon', 'public.grant_execution_consent(text,uuid,text[],timestamp with time zone,uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon_can_grant_consent';
  END IF;
  IF has_table_privilege('authenticated', 'private.security_audit_events', 'INSERT') THEN
    RAISE EXCEPTION 'authenticated_can_write_audit';
  END IF;
  IF has_table_privilege('authenticated', 'private.execution_consents', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated_can_read_consent_table_directly';
  END IF;
END;
$$;

SELECT 'PASS: consent harness completed' AS result;
