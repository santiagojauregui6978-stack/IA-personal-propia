import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const allowedOrigins = new Set([
  "https://santiagojauregui6978-stack.github.io",
  "https://nyoaaaapshdptqiwjtpv.supabase.co",
]);

function headers(origin: string | null): HeadersInit {
  const h: Record<string, string> = {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type",
    "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
    "Vary": "Origin",
  };
  if (origin && allowedOrigins.has(origin)) h["Access-Control-Allow-Origin"] = origin;
  return h;
}

function json(status: number, body: unknown, origin: string | null) {
  return new Response(JSON.stringify(body), { status, headers: headers(origin) });
}

function base64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function bytea(bytes: Uint8Array): string {
  return "\\x" + Array.from(bytes, b => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") {
    if (origin && !allowedOrigins.has(origin)) return json(403, { error: "origin_not_allowed" }, origin);
    return new Response("ok", { headers: headers(origin) });
  }
  if (origin && !allowedOrigins.has(origin)) return json(403, { error: "origin_not_allowed" }, origin);
  if (req.method !== "GET" && req.method !== "POST") return json(405, { error: "method_not_allowed" }, origin);

  const auth = req.headers.get("Authorization") ?? "";
  const token = auth.startsWith("Bearer ") ? auth.slice(7) : "";
  if (!token) return json(401, { error: "unauthorized" }, origin);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anonKey || !serviceKey) return json(503, { error: "server_configuration_missing" }, origin);

  const authClient = createClient(url, anonKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: userData, error: userError } = await authClient.auth.getUser(token);
  if (userError || !userData.user) return json(401, { error: "unauthorized" }, origin);

  const ownerId = userData.user.id;
  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

  let path = new URL(req.url).pathname;
  const marker = "/ia-device-pairing-admin";
  const markerAt = path.indexOf(marker);
  if (markerAt >= 0) path = path.slice(markerAt + marker.length);
  if (path.length > 1 && path.endsWith("/")) path = path.slice(0, -1);

  try {
    if (req.method === "POST" && path === "/pairing-sessions") {
      const raw = new Uint8Array(32);
      crypto.getRandomValues(raw);
      const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", raw));
      const expiresAt = new Date(Date.now() + 5 * 60 * 1000).toISOString();

      const { data: sessionRows, error: sessionError } = await admin.rpc(
        "ia_personal_create_device_pairing_session",
        { p_owner_id: ownerId, p_code_hash: bytea(digest), p_expires_at: expiresAt }
      );
      if (sessionError || !sessionRows?.[0]?.pairing_session_id) {
        return json(500, { error: "pairing_creation_failed" }, origin);
      }

      return json(201, {
        pairing_code: base64Url(raw),
        expires_at: expiresAt,
        expires_in_seconds: 300,
      }, origin);
    }

    if (req.method === "GET" && path === "/devices") {
      const { data, error } = await admin.rpc(
        "ia_personal_list_paired_devices",
        { p_owner_id: ownerId }
      );
      if (error) return json(500, { error: "device_list_failed" }, origin);
      return json(200, { devices: data ?? [] }, origin);
    }

    const revoke = path.match(/^\/devices\/([0-9a-f-]{36})\/revoke$/i);
    if (req.method === "POST" && revoke) {
      const { data, error } = await admin.rpc(
        "ia_personal_revoke_paired_device",
        { p_owner_id: ownerId, p_device_id: revoke[1] }
      );
      if (error) return json(500, { error: "device_revocation_failed" }, origin);
      const device = Array.isArray(data) ? data[0] : null;
      if (!device) return json(404, { error: "device_not_found_or_already_revoked" }, origin);
      return json(200, { device }, origin);
    }

    return json(404, { error: "not_found" }, origin);
  } catch {
    return json(400, { error: "invalid_request" }, origin);
  }
});
