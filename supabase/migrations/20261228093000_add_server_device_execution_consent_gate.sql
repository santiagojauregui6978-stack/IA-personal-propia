-- Consent foundation and server-side gate for remote Android execution.
-- Candidate only: do not apply to production until isolated PostgreSQL tests pass.

CREATE TABLE private.execution_consents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  scope text NOT NULL CHECK (scope IN ('task_autonomy', 'device_remote_execution')),
  resource_id uuid NOT NULL,
  actions text[] NOT NULL CHECK (cardinality(actions) BETWEEN 1 AND 12),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'revoked', 'expired')),
  valid_from timestamptz NOT NULL DEFAULT clock_timestamp(),
  valid_until timestamptz NOT NULL,
  revoked_at timestamptz,
  request_id uuid NOT NULL,
  request_fingerprint text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT execution_consents_owner_request_unique UNIQUE (owner_id, request_id),
  CONSTRAINT execution_consents_validity_check CHECK (valid_until > valid_from),
  CONSTRAINT execution_consents_revoked_check CHECK ((status = 'revoked') = (revoked_at IS NOT NULL))
);

CREATE INDEX execution_consents_active_lookup_idx
  ON private.execution_consents (owner_id, scope, resource_id, valid_until DESC)
  WHERE status = 'active';

CREATE TABLE private.security_audit_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  owner_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  actor_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  event_type text NOT NULL CHECK (event_type IN ('consent_granted', 'consent_revoked')),
  consent_id uuid NOT NULL REFERENCES private.execution_consents(id) ON DELETE RESTRICT,
  request_id uuid NOT NULL,
  request_fingerprint text NOT NULL,
  outcome text NOT NULL CHECK (outcome = 'success'),
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  CONSTRAINT security_audit_events_owner_request_unique UNIQUE (owner_id, request_id)
);

ALTER TABLE private.execution_consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.security_audit_events ENABLE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA private TO service_role;
REVOKE ALL ON private.execution_consents, private.security_audit_events FROM PUBLIC, anon, authenticated, service_role;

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

  -- A new device grant must name an active device owned by the caller.
  -- Idempotent retries of an already-created grant remain stable if the
  -- device is later deactivated.
  IF v_id IS NOT NULL
     AND p_scope = 'device_remote_execution'
     AND NOT EXISTS (
       SELECT 1 FROM private.paired_devices d
       WHERE d.id = p_resource_id AND d.owner_id = v_owner AND d.status = 'active'
     ) THEN
    RAISE EXCEPTION 'consent_resource_not_owned_or_inactive' USING ERRCODE = '28000';
  END IF;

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


CREATE OR REPLACE FUNCTION public.ia_personal_enqueue_device_command(
  p_owner_id uuid,
  p_device_id uuid,
  p_command_type text,
  p_payload jsonb,
  p_expires_at timestamptz,
  p_idempotency_key uuid
)
RETURNS TABLE(command_id uuid, command_status text, command_expires_at timestamptz)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $
DECLARE
  v_command private.device_commands%ROWTYPE;
  v_consent_id uuid;
  v_requires_confirmation boolean;
BEGIN
  IF p_owner_id IS NULL OR p_device_id IS NULL OR p_idempotency_key IS NULL
     OR p_payload IS NULL OR jsonb_typeof(p_payload) <> 'object'
     OR p_expires_at IS NULL
     OR p_expires_at <= clock_timestamp()
     OR p_expires_at > clock_timestamp() + interval '5 minutes' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid_device_command';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM private.paired_devices d
    WHERE d.id = p_device_id AND d.owner_id = p_owner_id AND d.status = 'active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'device_not_active_or_not_owned';
  END IF;

  IF p_command_type = 'open_app' THEN
    IF (SELECT count(*) FROM jsonb_object_keys(p_payload)) <> 1
       OR coalesce(p_payload->>'package', '') NOT IN ('com.whatsapp', 'com.android.chrome') THEN
      RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'unsupported_app_command';
    END IF;
  ELSIF p_command_type = 'open_settings' THEN
    IF (SELECT count(*) FROM jsonb_object_keys(p_payload)) <> 1
       OR coalesce(p_payload->>'screen', '') NOT IN ('general', 'bluetooth') THEN
      RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'unsupported_settings_command';
    END IF;
  ELSIF p_command_type IN ('open_camera', 'open_alarms') THEN
    IF p_payload <> '{}'::jsonb THEN
      RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'unexpected_command_payload';
    END IF;
  ELSE
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'unsupported_device_command';
  END IF;

  -- The server, not the caller or Android client, derives the action and
  -- chooses automatic vs. manual delivery from the exact active grant.
  v_consent_id := private.lock_active_device_command_consent(
    p_owner_id, p_device_id, p_command_type, p_payload
  );
  v_requires_confirmation := v_consent_id IS NULL;

  INSERT INTO private.device_commands(
    owner_id, device_id, command_type, payload, requires_confirmation,
    idempotency_key, expires_at
  )
  VALUES (
    p_owner_id, p_device_id, p_command_type, p_payload, v_requires_confirmation,
    p_idempotency_key, p_expires_at
  )
  ON CONFLICT (owner_id, idempotency_key) DO NOTHING;

  SELECT c.* INTO v_command
  FROM private.device_commands c
  WHERE c.owner_id = p_owner_id AND c.idempotency_key = p_idempotency_key;

  IF v_command.device_id <> p_device_id
     OR v_command.command_type <> p_command_type
     OR v_command.payload <> p_payload THEN
    RAISE EXCEPTION USING ERRCODE = '23505', MESSAGE = 'idempotency_key_conflict';
  END IF;

  RETURN QUERY SELECT v_command.id, v_command.status, v_command.expires_at;
END;
$;

REVOKE ALL ON FUNCTION public.ia_personal_enqueue_device_command(uuid, uuid, text, jsonb, timestamptz, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ia_personal_enqueue_device_command(uuid, uuid, text, jsonb, timestamptz, uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.ia_personal_claim_device_command(p_device_id uuid)
RETURNS TABLE(
  command_id uuid,
  command_type text,
  payload jsonb,
  lease_token uuid,
  command_expires_at timestamptz,
  requires_confirmation boolean
)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_candidate record;
  v_command private.device_commands%ROWTYPE;
  v_consent_id uuid;
BEGIN
  IF p_device_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid_device_id';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM private.paired_devices d
    WHERE d.id = p_device_id AND d.status = 'active'
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'device_not_active';
  END IF;

  -- Candidate discovery is deliberately unlocked. For automatic commands the
  -- consent row is locked first; only then is the command row locked.
  FOR v_candidate IN
    SELECT c.id, c.owner_id, c.device_id, c.command_type, c.payload, c.requires_confirmation
    FROM private.device_commands c
    JOIN private.paired_devices d
      ON d.id = c.device_id AND d.owner_id = c.owner_id
    WHERE c.device_id = p_device_id
      AND d.status = 'active'
      AND c.expires_at > clock_timestamp()
      AND (
        c.status = 'queued'
        OR (c.status IN ('awaiting_confirmation', 'approved')
            AND c.lease_expires_at <= clock_timestamp())
      )
    ORDER BY c.created_at, c.id
  LOOP
    v_consent_id := NULL;
    IF NOT v_candidate.requires_confirmation THEN
      v_consent_id := private.lock_active_device_command_consent(
        v_candidate.owner_id, v_candidate.device_id,
        v_candidate.command_type, v_candidate.payload
      );
    END IF;

    SELECT c.* INTO v_command
    FROM private.device_commands c
    JOIN private.paired_devices d
      ON d.id = c.device_id AND d.owner_id = c.owner_id
    WHERE c.id = v_candidate.id
      AND c.device_id = p_device_id
      AND d.status = 'active'
      AND c.expires_at > clock_timestamp()
      AND (
        c.status = 'queued'
        OR (c.status IN ('awaiting_confirmation', 'approved')
            AND c.lease_expires_at <= clock_timestamp())
      )
    FOR UPDATE OF c SKIP LOCKED;

    IF NOT FOUND THEN
      CONTINUE;
    END IF;

    -- A server-designated automatic command without an exact live grant is
    -- cancelled before delivery. Manual commands retain individual approval.
    IF NOT v_command.requires_confirmation AND v_consent_id IS NULL THEN
      UPDATE private.device_commands
      SET status = 'cancelled',
          completed_at = clock_timestamp(),
          result_code = 'execution_consent_missing',
          result_detail = 'Automatic execution permission is missing, expired, or revoked.',
          lease_token = NULL,
          lease_expires_at = NULL
      WHERE id = v_command.id;
      CONTINUE;
    END IF;

    RETURN QUERY
    UPDATE private.device_commands c
       SET status = 'awaiting_confirmation',
           delivered_at = coalesce(c.delivered_at, clock_timestamp()),
           approved_at = NULL,
           lease_token = gen_random_uuid(),
           lease_expires_at = clock_timestamp() + interval '2 minutes'
     WHERE c.id = v_command.id
     RETURNING c.id, c.command_type, c.payload, c.lease_token, c.expires_at, c.requires_confirmation;
    RETURN;
  END LOOP;
  RETURN;
END;
$$;

REVOKE ALL ON FUNCTION public.ia_personal_claim_device_command(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ia_personal_claim_device_command(uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.ia_personal_set_device_command_state(
  p_device_id uuid,
  p_command_id uuid,
  p_lease_token uuid,
  p_new_status text,
  p_result_code text DEFAULT NULL,
  p_result_detail text DEFAULT NULL
)
RETURNS TABLE(command_status text)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_current private.device_commands%ROWTYPE;
  v_pre_owner_id uuid;
  v_pre_requires_confirmation boolean;
  v_pre_command_type text;
  v_pre_payload jsonb;
  v_consent_id uuid;
BEGIN
  IF p_device_id IS NULL OR p_command_id IS NULL OR p_lease_token IS NULL
     OR p_new_status NOT IN ('approved', 'rejected', 'executing', 'completed', 'failed')
     OR (p_result_code IS NOT NULL AND char_length(p_result_code) > 80)
     OR (p_result_detail IS NOT NULL AND char_length(p_result_detail) > 500) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'invalid_device_command_transition';
  END IF;

  -- Read without a command lock, then lock consent before locking the command.
  IF p_new_status = 'executing' THEN
    SELECT c.owner_id, c.requires_confirmation, c.command_type, c.payload
      INTO v_pre_owner_id, v_pre_requires_confirmation, v_pre_command_type, v_pre_payload
    FROM private.device_commands c
    JOIN private.paired_devices d
      ON d.id = c.device_id AND d.owner_id = c.owner_id
    WHERE c.id = p_command_id
      AND c.device_id = p_device_id
      AND d.status = 'active'
      AND c.lease_token = p_lease_token
      AND c.lease_expires_at > clock_timestamp()
      AND c.expires_at > clock_timestamp();

    IF FOUND AND NOT v_pre_requires_confirmation THEN
      v_consent_id := private.lock_active_device_command_consent(
        v_pre_owner_id, p_device_id, v_pre_command_type, v_pre_payload
      );
    END IF;
  END IF;

  SELECT c.* INTO v_current
  FROM private.device_commands c
  JOIN private.paired_devices d
    ON d.id = c.device_id AND d.owner_id = c.owner_id
  WHERE c.id = p_command_id
    AND c.device_id = p_device_id
    AND d.status = 'active'
    AND c.lease_token = p_lease_token
    AND c.lease_expires_at > clock_timestamp()
    AND c.expires_at > clock_timestamp()
  FOR UPDATE OF c;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'device_command_lease_invalid';
  END IF;

  IF NOT (
    (v_current.status = 'awaiting_confirmation' AND p_new_status IN ('approved', 'rejected'))
    OR (v_current.status = 'approved' AND p_new_status = 'executing')
    OR (v_current.status = 'executing' AND p_new_status IN ('completed', 'failed'))
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'device_command_transition_not_allowed';
  END IF;

  IF p_new_status = 'executing' AND NOT v_current.requires_confirmation
     AND (
       v_consent_id IS NULL
       OR v_current.command_type IS DISTINCT FROM v_pre_command_type
       OR v_current.payload IS DISTINCT FROM v_pre_payload
     ) THEN
    UPDATE private.device_commands
       SET status = 'cancelled',
           completed_at = clock_timestamp(),
           result_code = 'execution_consent_missing',
           result_detail = 'Automatic execution permission is missing, expired, or revoked.',
           lease_token = NULL,
           lease_expires_at = NULL
     WHERE id = v_current.id;
    RETURN QUERY SELECT 'cancelled'::text;
    RETURN;
  END IF;

  UPDATE private.device_commands c
     SET status = p_new_status,
         approved_at = CASE WHEN p_new_status = 'approved' THEN clock_timestamp() ELSE c.approved_at END,
         completed_at = CASE WHEN p_new_status IN ('rejected', 'completed', 'failed') THEN clock_timestamp() ELSE c.completed_at END,
         result_code = coalesce(p_result_code, c.result_code),
         result_detail = coalesce(p_result_detail, c.result_detail),
         lease_token = CASE WHEN p_new_status IN ('rejected', 'completed', 'failed') THEN NULL ELSE c.lease_token END,
         lease_expires_at = CASE WHEN p_new_status IN ('rejected', 'completed', 'failed') THEN NULL ELSE c.lease_expires_at END
   WHERE c.id = p_command_id;

  RETURN QUERY SELECT p_new_status;
END;
$$;

REVOKE ALL ON FUNCTION public.ia_personal_set_device_command_state(uuid, uuid, uuid, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ia_personal_set_device_command_state(uuid, uuid, uuid, text, text, text) TO service_role;

COMMENT ON FUNCTION public.ia_personal_claim_device_command(uuid) IS
  'Claims device commands atomically. Automatic commands require an exact active server consent and lock it before locking the command; manual commands retain local confirmation.';
COMMENT ON FUNCTION public.ia_personal_set_device_command_state(uuid, uuid, uuid, text, text, text) IS
  'Validates leases and transitions. The approved-to-executing transition rechecks exact server consent for automatic commands before allowing Android to start the effect.';
