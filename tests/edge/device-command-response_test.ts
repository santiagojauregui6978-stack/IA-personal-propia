import { assertEquals } from "jsr:@std/assert@1";
import { finalCommandHttpResult } from "../../supabase/functions/ia-device-auth/command-response.ts";

Deno.test("cancelled command maps to HTTP 409 and explicit denial", () => {
  const result = finalCommandHttpResult(
    "cancelled",
    "11111111-1111-4111-8111-111111111111",
  );

  assertEquals(result.httpStatus, 409);
  assertEquals(result.body, {
    error: "execution_consent_missing_or_revoked",
    status: "cancelled",
    command_id: "11111111-1111-4111-8111-111111111111",
  });
});

Deno.test("completed command retains HTTP 200 success contract", () => {
  const result = finalCommandHttpResult(
    "completed",
    "22222222-2222-4222-8222-222222222222",
  );

  assertEquals(result.httpStatus, 200);
  assertEquals(result.body, {
    updated: true,
    status: "completed",
    command_id: "22222222-2222-4222-8222-222222222222",
  });
});
