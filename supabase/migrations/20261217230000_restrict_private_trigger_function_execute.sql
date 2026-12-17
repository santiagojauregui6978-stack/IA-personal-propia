-- Restrict the private timestamp trigger helper to trusted backend roles.
-- Trigger execution continues through the table's existing trigger definitions.
REVOKE EXECUTE ON FUNCTION private.set_updated_at() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION private.set_updated_at() FROM anon, authenticated;
GRANT EXECUTE ON FUNCTION private.set_updated_at() TO service_role;
