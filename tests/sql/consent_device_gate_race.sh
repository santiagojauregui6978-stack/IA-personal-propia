#!/usr/bin/env bash
set -euo pipefail

: "${PGHOST:=127.0.0.1}"
: "${PGPORT:=5432}"
: "${PGUSER:=postgres}"
: "${PGDATABASE:=consent_harness}"
: "${PGPASSWORD:=postgres}"
export PGHOST PGPORT PGUSER PGDATABASE PGPASSWORD

OWNER='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
DEVICE='66666666-6666-4666-8666-666666666666'
GRANT_REQUEST='aaaaaaaa-0000-4000-8000-000000000051'
REVOKE_REQUEST='aaaaaaaa-0000-4000-8000-000000000052'

CONSENT_ID="$(psql -X -v ON_ERROR_STOP=1 -Atqc "
  SET ROLE authenticated;
  SELECT set_config('request.jwt.claim.sub', '$OWNER', false);
  SELECT public.grant_execution_consent(
    'device_remote_execution', '$DEVICE', ARRAY['open_camera'],
    now() + interval '1 day', '$GRANT_REQUEST', 'final-gate-grant-v1'
  );
" | tail -n 1)"

if [[ ! "$CONSENT_ID" =~ ^[0-9a-fA-F-]{36}$ ]]; then
  echo "FAIL: could not create final-gate fixture"
  exit 1
fi

final_gate_sql() {
  psql -X -v ON_ERROR_STOP=1 -Atqc "
    BEGIN;
    SET ROLE service_role;
    SELECT private.lock_active_device_command_consent(
      '$OWNER', '$DEVICE', 'open_camera', '{}'::jsonb
    );
    SELECT pg_sleep(2);
    COMMIT;
  "
}

final_gate_sql > /tmp/final-gate.out &
GATE_PID=$!
sleep 0.25

START_NS="$(date +%s%N)"
psql -X -v ON_ERROR_STOP=1 -Atqc "
  SET ROLE authenticated;
  SELECT set_config('request.jwt.claim.sub', '$OWNER', false);
  SELECT public.revoke_execution_consent(
    '$CONSENT_ID', '$REVOKE_REQUEST', 'final-gate-revoke-v1'
  );
" > /tmp/final-revoke.out
END_NS="$(date +%s%N)"
ELAPSED_MS=$(( (END_NS - START_NS) / 1000000 ))

wait "$GATE_PID"

if [[ "$ELAPSED_MS" -lt 1200 ]]; then
  echo "FAIL: revocation did not wait for the final authorization row lock (${ELAPSED_MS}ms)"
  exit 1
fi

STATUS="$(psql -X -v ON_ERROR_STOP=1 -Atqc "
SELECT status FROM private.execution_consents WHERE id = '$CONSENT_ID';
")"
if [[ "$STATUS" != "revoked" ]]; then
  echo "FAIL: consent was not revoked after the gate transaction"
  exit 1
fi

echo "PASS: revocation waits for an in-flight final authorization transaction (${ELAPSED_MS}ms)"
echo "LIMIT: this serializes the database check only; it cannot make a remote Android side effect atomic with revocation."
