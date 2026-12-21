import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const allowedOrigins = new Set([
  "https://santiagojauregui6978-stack.github.io",
  "https://nyoaaaapshdptqiwjtpv.supabase.co",
]);
const PREFIX = "/functions/v1/ia-device-auth";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function response(status: number, body: unknown, origin: string | null): Response {
  const h: Record<string, string> = {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "Vary": "Origin",
    "Access-Control-Allow-Headers": "content-type, apikey, x-ia-device-id, x-ia-timestamp, x-ia-nonce, x-ia-signature",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  };
  if (origin && allowedOrigins.has(origin)) h["Access-Control-Allow-Origin"] = origin;
  return new Response(JSON.stringify(body), { status, headers: h });
}

function decodeBase64Url(value: string): Uint8Array | null {
  if (!/^[A-Za-z0-9_-]+$/.test(value)) return null;
  try {
    const normalized = value.replace(/-/g, "+").replace(/_/g, "/");
    const padded = normalized + "=".repeat((4 - normalized.length % 4) % 4);
    return Uint8Array.from(atob(padded), c => c.charCodeAt(0));
  } catch {
    return null;
  }
}

function base64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function bytea(bytes: Uint8Array): string {
  return "\\x" + Array.from(bytes, b => b.toString(16).padStart(2, "0")).join("");
}

function fromPostgresBytea(value: unknown): Uint8Array | null {
  if (typeof value !== "string") return null;
  const hex = value.startsWith("\\x") ? value.slice(2) : value;
  if (!/^(?:[0-9a-fA-F]{2})+$/.test(hex)) return null;
  const result = new Uint8Array(hex.length / 2);
  for (let i = 0; i < result.length; i++) result[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  return result;
}

function hexLower(bytes: Uint8Array): string {
  return Array.from(bytes, b => b.toString(16).padStart(2, "0")).join("");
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
  if (req.method !== "POST") {
    return response(405, { error: "method_not_allowed" }, origin);
  }
  if (req.method !== "POST") return response(405, { error: "method_not_allowed" }, origin);

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) return response(503, { error: "server_configuration_missing" }, origin);

  const parsedUrl = new URL(req.url);
  const pathname = parsedUrl.pathname;
  if (parsedUrl.search) return response(404, { error: "not_found" }, origin);

  // Supabase ingress/runtime may expose the function path either with the
  // gateway prefix or with the function name already stripped. Normalize
  // only the exact supported route shapes; never accept arbitrary suffixes.
  const routeCandidates = [
    pathname.startsWith(PREFIX) ? pathname.slice(PREFIX.length) || "/" : null,
    pathname.startsWith("/ia-device-auth/") ? pathname.slice("/ia-device-auth".length) : null,
    pathname,
  ].filter((value): value is string => value !== null);
  const requestPath = routeCandidates.find((value) =>
    value === "/verify" ||
    value === "/commands/next" ||
    /^\/commands\/[0-9a-f-]{36}\/state$/i.test(value)
  );
  if (!requestPath) return response(404, { error: "not_found" }, origin);

  const isVerify = requestPath === "/verify";
  const isNext = requestPath === "/commands/next";
  const stateMatch = requestPath.match(/^\/commands\/([0-9a-f-]{36})\/state$/i);
  if (!isVerify && !isNext && !stateMatch) return response(404, { error: "not_found" }, origin);
  if (stateMatch && !UUID.test(stateMatch[1])) return response(404, { error: "not_found" }, origin);

  const deviceId = req.headers.get("x-ia-device-id") ?? "";
  const timestamp = req.headers.get("x-ia-timestamp") ?? "";
  const nonceText = req.headers.get("x-ia-nonce") ?? "";
  const signatureText = req.headers.get("x-ia-signature") ?? "";
  if (!UUID.test(deviceId) ||
      !/^[1-9][0-9]{9,11}$/.test(timestamp) ||
      !/^[A-Za-z0-9_-]{43}$/.test(nonceText) ||
      !/^[A-Za-z0-9_-]{86}$/.test(signatureText)) {
    console.warn("device_auth_reject:header_format");
    return response(401, { error: "invalid_device_authentication" }, origin);
  }

  const timestampSeconds = Number(timestamp);
  const nowSeconds = Math.floor(Date.now() / 1000);
  if (!Number.isSafeInteger(timestampSeconds) || Math.abs(nowSeconds - timestampSeconds) > 60) {
    console.warn("device_auth_reject:timestamp_window");
    return response(401, { error: "request_expired" }, origin);
  }

  const declaredLength = Number(req.headers.get("content-length") ?? "0");
  if (Number.isFinite(declaredLength) && declaredLength > 8192) {
    return response(413, { error: "request_too_large" }, origin);
  }
  const body = await readBodyLimited(req, 8192);
  if (!body) return response(413, { error: "request_too_large" }, origin);
  if ((isVerify || isNext) && body.length !== 0) {
    return response(400, { error: "body_not_allowed" }, origin);
  }

  let stateBody: Record<string, unknown> | null = null;
  if (stateMatch) {
    if (!req.headers.get("content-type")?.toLowerCase().startsWith("application/json")) {
      return response(415, { error: "json_required" }, origin);
    }
    try {
      const decoded = JSON.parse(new TextDecoder().decode(body));
      if (!decoded || typeof decoded !== "object" || Array.isArray(decoded)) throw new Error("invalid_body");
      stateBody = decoded as Record<string, unknown>;
    } catch {
      return response(400, { error: "invalid_request_body" }, origin);
    }
    const allowed = new Set(["lease_token", "status", "result_code", "result_detail"]);
    if (Object.keys(stateBody).some(key => !allowed.has(key)) ||
        typeof stateBody.lease_token !== "string" || !UUID.test(stateBody.lease_token) ||
        typeof stateBody.status !== "string" ||
        !["approved", "rejected", "executing", "completed", "failed"].includes(stateBody.status) ||
        (stateBody.result_code !== undefined && (typeof stateBody.result_code !== "string" || stateBody.result_code.length > 80)) ||
        (stateBody.result_detail !== undefined && (typeof stateBody.result_detail !== "string" || stateBody.result_detail.length > 500))) {
      return response(400, { error: "invalid_command_state" }, origin);
    }
  }

  const nonceBytes = decodeBase64Url(nonceText);
  const signatureBytes = decodeBase64Url(signatureText);
  if (!nonceBytes || nonceBytes.length !== 32 || base64Url(nonceBytes) !== nonceText ||
      !signatureBytes || signatureBytes.length !== 64 || base64Url(signatureBytes) !== signatureText) {
    console.warn("device_auth_reject:base64_or_signature_length");
    return response(401, { error: "invalid_device_authentication" }, origin);
  }

  const bodyHash = new Uint8Array(await crypto.subtle.digest("SHA-256", body));
  const canonical = [
    "IA-DEVICE-V1",
    "POST",
    requestPath,
    timestamp,
    nonceText,
    hexLower(bodyHash),
  ].join("\n");

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: keyRows, error: keyError } = await admin.rpc(
    "ia_personal_get_device_verification_key",
    { p_device_id: deviceId },
  );
  const keyRow = Array.isArray(keyRows) ? keyRows[0] : null;
  const publicKeyBytes = fromPostgresBytea(keyRow?.public_key);
  if (keyError || !keyRow || keyRow.status !== "active" || !publicKeyBytes) {
    console.warn("device_auth_reject:key_lookup", JSON.stringify({
      rpc_error: Boolean(keyError), row_found: Boolean(keyRow),
      active: keyRow?.status === "active", public_key_present: Boolean(publicKeyBytes),
    }));
    return response(401, { error: "device_not_active" }, origin);
  }

  try {
    const publicKey = await crypto.subtle.importKey(
      "spki",
      publicKeyBytes,
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["verify"],
    );
    const valid = await crypto.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      publicKey,
      signatureBytes,
      new TextEncoder().encode(canonical),
    );
    if (!valid) {
      console.warn("device_auth_reject:signature_mismatch");
      return response(401, { error: "invalid_device_signature" }, origin);
    }
  } catch (error) {
    console.warn("device_auth_reject:signature_exception", String(error).slice(0, 180));
    return response(401, { error: "invalid_device_signature" }, origin);
  }

  const nonceHash = new Uint8Array(await crypto.subtle.digest("SHA-256", nonceBytes));
  const expiresAt = new Date(Date.now() + 90_000).toISOString();
  const { error: nonceError } = await admin.rpc("ia_personal_register_device_nonce", {
    p_device_id: deviceId,
    p_nonce_hash: bytea(nonceHash),
    p_expires_at: expiresAt,
  });
  if (nonceError) {
    console.warn("device_auth_reject:nonce_registration", JSON.stringify({
      replay: nonceError.message?.includes("device_nonce_replayed"),
      inactive: nonceError.message?.includes("device_not_active"),
      code: nonceError.code ?? null,
    }));
    const replay = nonceError.message?.includes("device_nonce_replayed");
    const inactive = nonceError.message?.includes("device_not_active");
    return response(401, {
      error: replay ? "request_replayed" : inactive ? "device_not_active" : "device_authentication_failed",
    }, origin);
  }

  if (isVerify) {
    return response(200, {
      authenticated: true,
      device_id: deviceId,
      server_time: new Date().toISOString(),
      capabilities: ["manual_command_polling", "local_confirmation"],
      message: "Dispositivo autenticado. Podés consultar órdenes manualmente; cada acción requiere confirmación en el teléfono.",
    }, origin);
  }

  if (isNext) {
    const { data, error } = await admin.rpc(
      "ia_personal_claim_device_command",
      { p_device_id: deviceId },
    );
    if (error) return response(500, { error: "device_command_poll_failed" }, origin);
    const command = Array.isArray(data) ? data[0] : null;
    return response(200, {
      authenticated: true,
      command: command ? {
        command_id: command.command_id,
        command_type: command.command_type,
        payload: command.payload,
        lease_token: command.lease_token,
        expires_at: command.command_expires_at,
        requires_confirmation: command.requires_confirmation,
      } : null,
    }, origin);
  }

  const { data, error } = await admin.rpc("ia_personal_set_device_command_state", {
    p_device_id: deviceId,
    p_command_id: stateMatch![1],
    p_lease_token: stateBody!.lease_token,
    p_new_status: stateBody!.status,
    p_result_code: stateBody!.result_code ?? null,
    p_result_detail: stateBody!.result_detail ?? null,
  });
  if (error) {
    const invalidLease = error.message?.includes("device_command_lease_invalid");
    const invalidTransition = error.message?.includes("device_command_transition_not_allowed");
    return response(409, {
      error: invalidLease ? "command_lease_expired_or_invalid" :
        invalidTransition ? "command_transition_not_allowed" : "command_update_failed",
    }, origin);
  }
  return response(200, {
    updated: true,
    status: Array.isArray(data) ? data[0]?.command_status : stateBody!.status,
    command_id: stateMatch![1],
  }, origin);
});
