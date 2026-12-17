import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const allowedOrigins = new Set([
  "https://santiagojauregui6978-stack.github.io",
  "https://nyoaaaapshdptqiwjtpv.supabase.co",
]);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function response(status: number, body: unknown, origin: string | null): Response {
  const headers: Record<string, string> = {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "Access-Control-Allow-Headers": "authorization, apikey, x-client-info, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
  if (origin && allowedOrigins.has(origin)) headers["Access-Control-Allow-Origin"] = origin;
  return new Response(JSON.stringify(body), { status, headers });
}

async function readBodyLimited(req: Request, maxBytes: number): Promise<Uint8Array | null> {
  if (!req.body) return new Uint8Array();
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.length;
      if (total > maxBytes) {
        await reader.cancel();
        return null;
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const result = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    result.set(chunk, offset);
    offset += chunk.length;
  }
  return result;
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (origin && !allowedOrigins.has(origin)) return response(403, { error: "origin_not_allowed" }, null);
  if (req.method === "OPTIONS") {
    const preflight = response(200, { ok: true }, origin);
    return new Response(null, { status: 204, headers: preflight.headers });
  }
  if (req.method !== "POST" && req.method !== "GET") return response(405, { error: "method_not_allowed" }, origin);

  const url = new URL(req.url);
  const statusMatch = url.pathname.match(/\\/ia-device-command-admin\\/commands\\/([0-9a-f-]{36})$/i);
  const isCreate = req.method === "POST" && url.pathname.endsWith("/ia-device-command-admin/commands");
  const isStatus = req.method === "GET" && statusMatch && UUID.test(statusMatch[1]);
  if (url.search || (!isCreate && !isStatus)) return response(404, { error: "not_found" }, origin);

  const authHeader = req.headers.get("Authorization") ?? "";
  const token = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
  if (!token) return response(401, { error: "unauthorized" }, origin);

  const projectUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!projectUrl || !anonKey || !serviceKey) {
    return response(503, { error: "server_configuration_missing" }, origin);
  }

  const authClient = createClient(projectUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userError } = await authClient.auth.getUser(token);
  if (userError || !userData.user) return response(401, { error: "unauthorized" }, origin);

  if (isStatus) {
    const admin = createClient(projectUrl, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error } = await admin.rpc("ia_personal_get_device_command_status", {
      p_owner_id: userData.user.id,
      p_command_id: statusMatch![1],
    });
    if (error) return response(500, { error: "command_status_lookup_failed" }, origin);
    const row = Array.isArray(data) ? data[0] : null;
    if (!row) return response(404, { error: "command_not_found" }, origin);
    const terminalOrExpired = ["rejected", "completed", "failed", "cancelled"].includes(row.command_status);
    const effectiveStatus = !terminalOrExpired && new Date(row.expires_at).getTime() <= Date.now()
      ? "expired" : row.command_status;
    return response(200, {
      command_id: row.command_id,
      status: effectiveStatus,
      created_at: row.created_at,
      expires_at: row.expires_at,
      approved_at: row.approved_at,
      completed_at: row.completed_at,
      result_code: row.result_code,
      result_detail: row.result_detail,
      device_label: row.device_label,
    }, origin);
  }

  const declaredLength = Number(req.headers.get("content-length") ?? "0");
  if (Number.isFinite(declaredLength) && declaredLength > 2048) {
    return response(413, { error: "request_too_large" }, origin);
  }
  const raw = await readBodyLimited(req, 2048);
  if (!raw) return response(413, { error: "request_too_large" }, origin);

  let body: Record<string, unknown>;
  try {
    const parsed = JSON.parse(new TextDecoder().decode(raw));
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("invalid_body");
    body = parsed as Record<string, unknown>;
  } catch {
    return response(400, { error: "invalid_request_body" }, origin);
  }

  const allowedKeys = new Set(["device_id", "command_type", "payload", "idempotency_key"]);
  if (Object.keys(body).some(key => !allowedKeys.has(key)) ||
      typeof body.device_id !== "string" || !UUID.test(body.device_id) ||
      typeof body.idempotency_key !== "string" || !UUID.test(body.idempotency_key) ||
      typeof body.command_type !== "string" ||
      !["open_app", "open_camera", "open_settings", "open_alarms"].includes(body.command_type) ||
      !body.payload || typeof body.payload !== "object" || Array.isArray(body.payload)) {
    return response(400, { error: "invalid_command_request" }, origin);
  }

  const admin = createClient(projectUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const expiresAt = new Date(Date.now() + 120_000).toISOString();
  const { data, error } = await admin.rpc("ia_personal_enqueue_device_command", {
    p_owner_id: userData.user.id,
    p_device_id: body.device_id,
    p_command_type: body.command_type,
    p_payload: body.payload,
    p_expires_at: expiresAt,
    p_idempotency_key: body.idempotency_key,
  });

  if (error) {
    const inactive = error.message?.includes("device_not_active_or_not_owned");
    const invalidPayload = error.message?.includes("unsupported_") ||
      error.message?.includes("unexpected_command_payload");
    const conflict = error.message?.includes("idempotency_key_conflict");
    return response(
      inactive ? 404 : invalidPayload ? 400 : conflict ? 409 : 500,
      { error: inactive ? "device_not_found_or_inactive" :
        invalidPayload ? "unsupported_command_payload" :
        conflict ? "idempotency_key_conflict" : "command_enqueue_failed" },
      origin,
    );
  }

  const command = Array.isArray(data) ? data[0] : null;
  if (!command?.command_id) return response(500, { error: "command_enqueue_failed" }, origin);
  return response(201, {
    command_id: command.command_id,
    status: command.command_status,
    expires_at: command.command_expires_at,
    requires_confirmation: true,
  }, origin);
});
