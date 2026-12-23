#!/usr/bin/env bash
set -euo pipefail

: "${PGHOST:=127.0.0.1}"
: "${PGPORT:=5432}"
: "${PGUSER:=postgres}"
: "${PGDATABASE:=consent_harness}"
: "${PGPASSWORD:=postgres}"
export PGHOST PGPORT PGUSER PGDATABASE PGPASSWORD

OWNER='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
DEVICE='55555555-5555-4555-8555-555555555555'
GRANT_REQUEST='aaaaaaaa-0000-4000-8000-000000000041'
REVOKE_REQUEST='aaaaaaaa-0000-4000-8000-000000000042'
FINGERPRINT='concurrent-revoke-v1'

CONSENT_ID="$(psql -X -v ON_ERROR_STOP=1 -Atqc "
  SET ROLE authenticated;
  SELECT set_config('request.jwt.claim.sub', '$OWNER', false);
  SELECT public.grant_execution_consent(
    'device_remote_execution', '$DEVICE', ARRAY['open_camera'],
    now() + interval '1 day', '$GRANT_REQUEST', 'concurrent-grant-v1'
  );
" | tail -n 1)"

if [[ ! "$CONSENT_ID" =~ ^[0-9a-fA-F-]{36}$ ]]; then
  echo "FAIL: could not create concurrency fixture"
  exit 1
fi

psql -X -v ON_ERROR_STOP=1 -c "
CREATE OR REPLACE FUNCTION private.test_delay_concurrent_revoke()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS \$\$
BEGIN
  IF NEW.status = 'revoked' AND OLD.status <> 'revoked' THEN
    PERFORM pg_sleep(2);
  END IF;
  RETURN NEW;
END;
\$\$;
CREATE TRIGGER test_delay_concurrent_revoke
BEFORE UPDATE ON private.execution_consents
FOR EACH ROW EXECUTE FUNCTION private.test_delay_concurrent_revoke();
" >/dev/null

revoke_sql() {
  psql -X -v ON_ERROR_STOP=1 -Atqc "
    BEGIN;
    SET ROLE authenticated;
    SELECT set_config('request.jwt.claim.sub', '$OWNER', false);
    SELECT public.revoke_execution_consent('$CONSENT_ID', '$REVOKE_REQUEST', '$FINGERPRINT');
    COMMIT;
  "
}

revoke_sql > /tmp/revoke-a.out &
PID_A=$!
sleep 0.25
revoke_sql > /tmp/revoke-b.out &
PID_B=$!

wait "$PID_A"
wait "$PID_B"

if ! grep -qx 't' /tmp/revoke-a.out || ! grep -qx 't' /tmp/revoke-b.out; then
  echo "FAIL: concurrent revoke calls did not both return true"
  cat /tmp/revoke-a.out /tmp/revoke-b.out
  exit 1
fi

RESULT="$(psql -X -v ON_ERROR_STOP=1 -Atqc "
SELECT c.status || ':' || count(a.id)::text
FROM private.execution_consents c
LEFT JOIN private.security_audit_events a
  ON a.consent_id = c.id AND a.request_id = '$REVOKE_REQUEST'
WHERE c.id = '$CONSENT_ID'
GROUP BY c.status;
")"

if [[ "$RESULT" != "revoked:1" ]]; then
  echo "FAIL: expected revoked consent with exactly one matching audit row; got $RESULT"
  exit 1
fi

echo "PASS: concurrent identical revocations serialize, both return success, and produce one audit event"
