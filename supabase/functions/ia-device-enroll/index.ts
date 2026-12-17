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
    "Access-Control-Allow-Headers": "content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
  if (origin && allowedOrigins.has(origin)) h["Access-Control-Allow-Origin"] = origin;
  return h;
}

function json(status: number, body: unknown, origin: string | null) {
  return new Response(JSON.stringify(body), { status, headers: headers(origin) });
}

function decodeBase64Url(value: string): Uint8Array | null {
  if (!/^[A-Za-z0-9_-]+$/.test(value)) return null;
  const normalized = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = normalized + "=".repeat((4 - normalized.length % 4) % 4);
  try {
    const binary = atob(padded);
    return Uint8Array.from(binary, c => c.charCodeAt(0));
  } catch {
    return null;
  }
}

function bytea(bytes: Uint8Array): string {
  return "\\x" + Array.from(bytes, b => b.toString(16).padStart(2, "0")).join("");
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
  if (req.method === "OPTIONS") {
    if (origin && !allowedOrigins.has(origin)) return json(403, { error: "origin_not_allowed" }, origin);
    return new Response("ok", { headers: headers(origin) });
  }
  if (origin && !allowedOrigins.has(origin)) return json(403, { error: "origin_not_allowed" }, origin);
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" }, origin);

  const declaredLength = Number(req.headers.get("content-length") ?? "0");
  if (declaredLength > 8192) return json(413, { error: "request_too_large" }, origin);

  // Supabase's hosted ingress supplies cf-connecting-ip. Do not fall back to
  // client-controlled X-Forwarded-For values for security decisions.
  const clientIp = req.headers.get("cf-connecting-ip")?.trim();
  if (!clientIp || clientIp.length > 64) {
    return json(503, { error: "client_ip_unavailable" }, origin);
  }

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) return json(503, { error: "server_configuration_missing" }, origin);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  // HMAC prevents a database-only reader from reversing low-entropy IP addresses.
  const rateKey = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(serviceKey),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sourceHash = new Uint8Array(await crypto.subtle.sign("HMAC", rateKey, new TextEncoder().encode(clientIp)));
  const { data: rateData, error: rateError } = await admin.rpc("ia_personal_check_device_enroll_rate_limit", {
    p_source_hash: bytea(sourceHash),
  });

  if (rateError || !Array.isArray(rateData) || typeof rateData[0]?.allowed !== "boolean") {
    return json(503, { error: "rate_limit_unavailable" }, origin);
  }
  if (!rateData[0].allowed) {
    const retryAfter = Math.max(1, Number(rateData[0].retry_after_seconds) || 60);
    return new Response(JSON.stringify({ error: "too_many_requests" }), {
      status: 429,
      headers: { ...headers(origin), "Retry-After": String(retryAfter) },
    });
  }

  const rawBody = await readBodyLimited(req, 8192);
  if (!rawBody) return json(413, { error: "request_too_large" }, origin);
  let body: Record<string, unknown>;
  try {
    body = JSON.parse(new TextDecoder().decode(rawBody));
  } catch {
    return json(400, { error: "invalid_request" }, origin);
  }

  if (typeof body.pairing_code !== "string" || body.pairing_code.length !== 43 ||
      typeof body.public_key_spki !== "string" || body.public_key_spki.length > 300) {
    return json(400, { error: "invalid_pairing_request" }, origin);
  }

  const codeBytes = decodeBase64Url(body.pairing_code);
  const publicKeyBytes = decodeBase64Url(body.public_key_spki);
  if (!codeBytes || codeBytes.length !== 32 || !publicKeyBytes ||
      publicKeyBytes.length < 80 || publicKeyBytes.length > 200) {
    return json(400, { error: "invalid_pairing_request" }, origin);
  }

  const deviceLabel = typeof body.device_label === "string"
    ? body.device_label.normalize("NFKC").replace(/[\p{C}]/gu, "").trim().slice(0, 80)
    : "Android";
  if (!deviceLabel) return json(400, { error: "invalid_pairing_request" }, origin);

  try {
    // Parse the DER SubjectPublicKeyInfo and enforce the expected P-256 curve.
    await crypto.subtle.importKey(
      "spki",
      publicKeyBytes,
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["verify"],
    );
  } catch {
    return json(400, { error: "invalid_public_key" }, origin);
  }

  const codeHash = new Uint8Array(await crypto.subtle.digest("SHA-256", codeBytes));
  const fingerprint = new Uint8Array(await crypto.subtle.digest("SHA-256", publicKeyBytes));

  const { data, error } = await admin.rpc("ia_personal_consume_device_pairing", {
    p_code_hash: bytea(codeHash),
    p_public_key_spki: bytea(publicKeyBytes),
    p_key_fingerprint: bytea(fingerprint),
    p_device_label: deviceLabel,
  });

  if (error || !Array.isArray(data) || !data[0]?.device_id) {
    const message = error?.message ?? "";
    if (message.includes("invalid_or_expired_pairing_code")) {
      return json(401, { error: "invalid_or_expired_pairing_code" }, origin);
    }
    if (message.includes("paired_devices_owner_fingerprint_key")) {
      return json(409, { error: "device_already_registered" }, origin);
    }
    return json(400, { error: "pairing_failed" }, origin);
  }

  // Do not disclose owner_id or the one-time code to the Android client.
  return json(201, { paired: true, device_id: data[0].device_id }, origin);
});
