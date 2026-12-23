import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { selectRecentProjectConversationCandidates } from "../supabase/functions/ia-personal-api/project-scope.mjs";

test("A no recibe conversaciones del proyecto B ni conversaciones generales", () => {
  const conversations = [
    { id: "a-current", project_id: "A" },
    { id: "a-old-1", project_id: "A" },
    { id: "b-old-1", project_id: "B" },
    { id: "general-1", project_id: null },
  ];
  assert.deepEqual(selectRecentProjectConversationCandidates(conversations, "A", "a-current").map(x => x.id), ["a-old-1"]);
});

test("B no recibe conversaciones del proyecto A ni conversaciones generales", () => {
  const conversations = [
    { id: "a-old-1", project_id: "A" },
    { id: "b-current", project_id: "B" },
    { id: "b-old-1", project_id: "B" },
    { id: "general-1", project_id: null },
  ];
  assert.deepEqual(selectRecentProjectConversationCandidates(conversations, "B", "b-current").map(x => x.id), ["b-old-1"]);
});

test("excluye la conversación actual y limita a tres resúmenes", () => {
  const conversations = Array.from({ length: 6 }, (_, i) => ({ id: "a-" + i, project_id: "A" }));
  const selected = selectRecentProjectConversationCandidates(conversations, "A", "a-0");
  assert.deepEqual(selected.map(x => x.id), ["a-1", "a-2", "a-3"]);
  assert.equal(selected.length, 3);
});

test("sin proyecto válido no devuelve conversaciones", () => {
  assert.deepEqual(selectRecentProjectConversationCandidates([{ id: "a", project_id: "A" }], null, "x"), []);
  assert.deepEqual(selectRecentProjectConversationCandidates(null, "A", "x"), []);
  assert.deepEqual(selectRecentProjectConversationCandidates([{ id: "a", project_id: "A" }], "", "x"), []);
});

test("la RPC de contexto vacía las tres colecciones globales en chats de proyecto", async () => {
  const sql = await readFile(new URL("../supabase/patches/20261218-guard-chat-context-scope.sql", import.meta.url), "utf8");
  assert.match(sql, /'approved_memories',\s*case when v_project_id is null then[\s\S]*?else '\[\]'::jsonb end/);
  assert.match(sql, /'recent_conversations',\s*case when v_project_id is null then[\s\S]*?else '\[\]'::jsonb end/);
  assert.match(sql, /'active_tasks',\s*case when v_project_id is null then[\s\S]*?else '\[\]'::jsonb end/);
  assert.match(sql, /'project_context',\s*case when v_project_id is null then null\s*else public\.ia_personal_get_project_context\(v_project_id\) end/);
});

test("la RPC de contexto limita chats generales a conversaciones y tareas sin proyecto", async () => {
  const sql = await readFile(new URL("../supabase/patches/20261218-guard-chat-context-scope.sql", import.meta.url), "utf8");
  assert.match(sql, /where c\.owner_id=v_owner and c\.id<>p_conversation_id\s+and c\.project_id is null/);
  assert.match(sql, /where tt\.owner_id=v_owner\s+and tt\.project_id is null/);
  assert.match(sql, /where mm\.owner_id=v_owner and mm\.archived_at is null/);
  assert.match(sql, /where c\.id=p_conversation_id and c\.owner_id=v_owner/);
  assert.doesNotMatch(sql, /^\s*(?:grant|revoke)\b/im);
  assert.match(sql, /NO EJECUTAR DIRECTAMENTE EN PRODUCCION/);
});

test("la RPC de resumen general rechaza conversaciones de proyecto", async () => {
  const sql = await readFile(new URL("../supabase/patches/20261218-guard-project-summary-scope.sql", import.meta.url), "utf8");
  assert.match(sql, /if v_project_id is not null then\s+raise exception 'project_scope_required'/);
  assert.match(sql, /c\.id=p_conversation_id and c\.owner_id=v_owner and c\.project_id is null/);
});

test("la RPC de resumen de proyecto valida propietario y project_id esperado", async () => {
  const sql = await readFile(new URL("../supabase/patches/20261218-guard-project-summary-scope.sql", import.meta.url), "utf8");
  assert.match(sql, /p_expected_project_id uuid/);
  assert.match(sql, /c\.id=p_conversation_id and c\.owner_id=v_owner and c\.project_id=p_expected_project_id/);
  assert.match(sql, /conversation_scope_mismatch/);
  assert.match(sql, /revoke all on function public\.ia_personal_get_project_conversation_summary_input\(uuid,uuid\) from public/);
  assert.match(sql, /grant execute on function public\.ia_personal_get_project_conversation_summary_input\(uuid,uuid\) to authenticated/);
});

test("la RPC de propuestas generales rechaza conversaciones asociadas a proyectos", async () => {
  const sql = await readFile(new URL("../supabase/patches/20261218-guard-global-memory-proposal-scope.sql", import.meta.url), "utf8");
  assert.match(sql, /where c\.id = p_conversation_id\s+and c\.owner_id = v_owner/);
  assert.match(sql, /if v_project_id is not null then\s+raise exception 'conversation_scope_mismatch'/);
  assert.match(sql, /jsonb_array_length\(p_items\) > 3/);
  assert.doesNotMatch(sql, /^\s*(?:grant|revoke)\b/im);
  assert.match(sql, /NO EJECUTAR DIRECTAMENTE EN PRODUCCION/);
});
