-- Integration checks for enqueue, claim and final execution gates.
INSERT INTO auth.users(id) VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
INSERT INTO private.paired_devices(id, owner_id, status) VALUES
 ('11111111-1111-4111-8111-111111111111','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','active'),
 ('22222222-2222-4222-8222-222222222222','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb','active');
INSERT INTO private.conversations(id, owner_id, title) VALUES
 ('33333333-3333-4333-8333-333333333333','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','Consent integration test');

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',false);
SELECT public.grant_execution_consent(
 'device_remote_execution','11111111-1111-4111-8111-111111111111',
 ARRAY['open_camera'],now()+interval '1 day',
 'aaaaaaaa-0000-4000-8000-000000000101','device-grant-a'
) AS consent_a \gset

DO $$
BEGIN
  BEGIN
    PERFORM public.grant_execution_consent(
      'device_remote_execution','22222222-2222-4222-8222-222222222222',
      ARRAY['open_camera'],now()+interval '1 day',
      'aaaaaaaa-0000-4000-8000-000000000102','foreign-device-grant'
    );
    RAISE EXCEPTION 'foreign_device_grant_should_fail';
  EXCEPTION WHEN SQLSTATE '28000' THEN NULL;
  END;
END;
$$;

RESET ROLE;
SET ROLE service_role;

-- Enqueue with a live exact grant becomes automatic (requires_confirmation=false).
SELECT * FROM public.ia_personal_enqueue_device_command(
 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',
 'open_camera','{}'::jsonb,now()+interval '4 minutes',
 'aaaaaaaa-0000-4000-8000-000000000201'
);
DO $$
BEGIN
  IF (SELECT requires_confirmation FROM private.device_commands
      WHERE idempotency_key='aaaaaaaa-0000-4000-8000-000000000201') IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'active_consent_did_not_enable_automatic_delivery';
  END IF;
END;
$$;

-- Conversation-scoped enqueue must derive the same automatic flag from the exact grant.
SELECT * FROM public.ia_personal_enqueue_device_command_for_conversation(
 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
 '11111111-1111-4111-8111-111111111111',
 '33333333-3333-4333-8333-333333333333',
 'open_camera','{}'::jsonb,now()+interval '4 minutes',
 'aaaaaaaa-0000-4000-8000-000000000205'
);
DO $
BEGIN
  IF (SELECT requires_confirmation FROM private.device_commands
      WHERE idempotency_key='aaaaaaaa-0000-4000-8000-000000000205') IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'conversation_enqueue_did_not_apply_active_consent';
  END IF;
  IF (SELECT conversation_id FROM private.device_commands
      WHERE idempotency_key='aaaaaaaa-0000-4000-8000-000000000205')
      IS DISTINCT FROM '33333333-3333-4333-8333-333333333333'::uuid THEN
    RAISE EXCEPTION 'conversation_enqueue_lost_conversation_binding';
  END IF;
END;
$;

-- Revoking after enqueue but before claim makes claim cancel, not deliver, the order.
RESET ROLE;
SET ROLE authenticated;
SELECT public.revoke_execution_consent(
 :'consent_a'::uuid,'aaaaaaaa-0000-4000-8000-000000000103','device-revoke-a'
);
RESET ROLE;
SET ROLE service_role;
SELECT * FROM public.ia_personal_claim_device_command('11111111-1111-4111-8111-111111111111');
DO $$
BEGIN
  IF (SELECT status FROM private.device_commands
      WHERE idempotency_key='aaaaaaaa-0000-4000-8000-000000000201') <> 'cancelled' THEN
    RAISE EXCEPTION 'claim_did_not_cancel_revoked_automatic_command';
  END IF;
END;
$$;

-- A manual settings command remains confirmation-gated without remote consent.
SELECT * FROM public.ia_personal_enqueue_device_command(
 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',
 'open_settings','{"screen":"bluetooth"}'::jsonb,now()+interval '4 minutes',
 'aaaaaaaa-0000-4000-8000-000000000202'
);
DO $$
DECLARE
  v_id uuid;
  v_lease uuid;
  v_requires_confirmation boolean;
BEGIN
  -- Without a matching grant, the claimed response must retain manual confirmation.
  SELECT command_id, lease_token, requires_confirmation
    INTO v_id, v_lease, v_requires_confirmation
  FROM public.ia_personal_claim_device_command('11111111-1111-4111-8111-111111111111');

  IF v_id IS NULL OR v_requires_confirmation IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'unconsented_claim_did_not_return_manual_confirmation';
  END IF;

  SELECT id,lease_token INTO v_id,v_lease FROM private.device_commands
  WHERE idempotency_key='aaaaaaaa-0000-4000-8000-000000000202';
  IF (SELECT requires_confirmation FROM private.device_commands WHERE id=v_id) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'manual_command_was_marked_automatic';
  END IF;
  PERFORM public.ia_personal_set_device_command_state(
    '11111111-1111-4111-8111-111111111111',v_id,v_lease,'approved',NULL,NULL
  );
  PERFORM public.ia_personal_set_device_command_state(
    '11111111-1111-4111-8111-111111111111',v_id,v_lease,'executing',NULL,NULL
  );
  IF (SELECT status FROM private.device_commands WHERE id=v_id) <> 'executing' THEN
    RAISE EXCEPTION 'manual_confirmation_flow_failed';
  END IF;
END;
$$;

-- A fresh grant permits claim, but revocation after approval blocks the final executing gate.
RESET ROLE;
SET ROLE authenticated;
SELECT public.grant_execution_consent(
 'device_remote_execution','11111111-1111-4111-8111-111111111111',
 ARRAY['open_camera'],now()+interval '1 day',
 'aaaaaaaa-0000-4000-8000-000000000104','device-grant-b'
) AS consent_b \gset
RESET ROLE;
SET ROLE service_role;
SELECT * FROM public.ia_personal_enqueue_device_command(
 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',
 'open_camera','{}'::jsonb,now()+interval '4 minutes',
 'aaaaaaaa-0000-4000-8000-000000000203'
);
SELECT * FROM public.ia_personal_claim_device_command('11111111-1111-4111-8111-111111111111');
DO $$
DECLARE v_id uuid; v_lease uuid;
BEGIN
  SELECT id,lease_token INTO v_id,v_lease FROM private.device_commands
  WHERE idempotency_key='aaaaaaaa-0000-4000-8000-000000000203';
  PERFORM public.ia_personal_set_device_command_state(
    '11111111-1111-4111-8111-111111111111',v_id,v_lease,'approved',NULL,NULL
  );
END;
$$;
RESET ROLE;
SET ROLE authenticated;
SELECT public.revoke_execution_consent(
 :'consent_b'::uuid,'aaaaaaaa-0000-4000-8000-000000000105','device-revoke-b'
);
-- Repeating the same revoke request is idempotent.
SELECT public.revoke_execution_consent(
 :'consent_b'::uuid,'aaaaaaaa-0000-4000-8000-000000000105','device-revoke-b'
);
RESET ROLE;
SET ROLE service_role;
DO $$
DECLARE v_id uuid; v_lease uuid; v_status text;
BEGIN
  SELECT id,lease_token INTO v_id,v_lease FROM private.device_commands
  WHERE idempotency_key='aaaaaaaa-0000-4000-8000-000000000203';
  SELECT command_status INTO v_status FROM public.ia_personal_set_device_command_state(
    '11111111-1111-4111-8111-111111111111',v_id,v_lease,'executing',NULL,NULL
  );
  IF v_status <> 'cancelled' THEN
    RAISE EXCEPTION 'final_gate_did_not_cancel_revoked_command';
  END IF;
  IF (SELECT status FROM private.device_commands WHERE id=v_id) <> 'cancelled' THEN
    RAISE EXCEPTION 'final_gate_cancelled_state_not_persisted';
  END IF;
END;
$$;

-- With an active grant at both gates, the automatic transition is allowed.
RESET ROLE;
SET ROLE authenticated;
SELECT public.grant_execution_consent(
 'device_remote_execution','11111111-1111-4111-8111-111111111111',
 ARRAY['open_camera'],now()+interval '1 day',
 'aaaaaaaa-0000-4000-8000-000000000106','device-grant-c'
) AS consent_c \gset
RESET ROLE;
SET ROLE service_role;
SELECT * FROM public.ia_personal_enqueue_device_command(
 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','11111111-1111-4111-8111-111111111111',
 'open_camera','{}'::jsonb,now()+interval '4 minutes',
 'aaaaaaaa-0000-4000-8000-000000000204'
);
DO $$
DECLARE
  v_id uuid;
  v_lease uuid;
  v_status text;
  v_requires_confirmation boolean;
BEGIN
  -- The claimed response must preserve the server's explicit automatic flag.
  SELECT command_id, lease_token, requires_confirmation
    INTO v_id, v_lease, v_requires_confirmation
  FROM public.ia_personal_claim_device_command('11111111-1111-4111-8111-111111111111');

  IF v_id IS NULL OR v_requires_confirmation IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'active_consent_claim_did_not_return_automatic_flag';
  END IF;

  SELECT id, lease_token INTO v_id, v_lease
  FROM private.device_commands
  WHERE idempotency_key='aaaaaaaa-0000-4000-8000-000000000204';

  PERFORM public.ia_personal_set_device_command_state(
    '11111111-1111-4111-8111-111111111111',v_id,v_lease,'approved',NULL,NULL
  );
  SELECT command_status INTO v_status FROM public.ia_personal_set_device_command_state(
    '11111111-1111-4111-8111-111111111111',v_id,v_lease,'executing',NULL,NULL
  );
  IF v_status <> 'executing' THEN
    RAISE EXCEPTION 'active_consent_did_not_allow_final_execution_gate';
  END IF;
END;
$$;

\echo 'PASS: owner-bound grants, enqueue mode, claim gate, manual flow, and final execution gate'


-- Idempotent grant retries return the same consent; a changed fingerprint is rejected.
RESET ROLE;
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',false);
DO $$
DECLARE
  v_expiry timestamptz := now() + interval '1 day';
  v_first uuid;
  v_retry uuid;
BEGIN
  v_first := public.grant_execution_consent(
    'device_remote_execution','11111111-1111-4111-8111-111111111111',
    ARRAY['open_camera'],v_expiry,
    'aaaaaaaa-0000-4000-8000-000000000107','idempotent-grant'
  );
  v_retry := public.grant_execution_consent(
    'device_remote_execution','11111111-1111-4111-8111-111111111111',
    ARRAY['open_camera'],v_expiry,
    'aaaaaaaa-0000-4000-8000-000000000107','idempotent-grant'
  );
  IF v_first IS DISTINCT FROM v_retry THEN
    RAISE EXCEPTION 'idempotent_grant_retry_returned_different_consent';
  END IF;

  BEGIN
    PERFORM public.grant_execution_consent(
      'device_remote_execution','11111111-1111-4111-8111-111111111111',
      ARRAY['open_camera'],v_expiry,
      'aaaaaaaa-0000-4000-8000-000000000107','changed-fingerprint'
    );
    RAISE EXCEPTION 'idempotency_fingerprint_mismatch_was_accepted';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;
END;
$$;

-- Authenticated clients cannot read or write the private consent/audit tables directly.
DO $$
BEGIN
  BEGIN
    PERFORM 1 FROM private.execution_consents;
    RAISE EXCEPTION 'authenticated_direct_consent_read_was_allowed';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM 1 FROM private.security_audit_events;
    RAISE EXCEPTION 'authenticated_direct_audit_read_was_allowed';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    INSERT INTO private.execution_consents(
      owner_id, scope, resource_id, actions, valid_until, request_id, request_fingerprint
    ) VALUES (
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa','device_remote_execution',
      '11111111-1111-4111-8111-111111111111',ARRAY['open_camera'],
      now()+interval '1 day','aaaaaaaa-0000-4000-8000-000000000108','direct-write'
    );
    RAISE EXCEPTION 'authenticated_direct_consent_write_was_allowed';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$$;

\echo 'PASS: consent idempotency, fingerprint mismatch rejection, and private-table access denial'


RESET ROLE;

-- Revoking one grant does not revoke another independent active grant for the same device/action.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM private.execution_consents
    WHERE owner_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
      AND scope = 'device_remote_execution'
      AND resource_id = '11111111-1111-4111-8111-111111111111'
      AND 'open_camera' = ANY(actions)
      AND status = 'active'
      AND valid_until > clock_timestamp()
  ) THEN
    RAISE EXCEPTION 'revoking_one_grant_disabled_all_matching_grants';
  END IF;
END;
$$;

SELECT 'PASS: repeated revoke is idempotent and independent grants remain active';
