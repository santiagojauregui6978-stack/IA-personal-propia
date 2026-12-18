import test from "node:test";
import assert from "node:assert/strict";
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
});


import { readFile } from "node:fs/promises";

test("la RPC de contexto no mezcla ámbitos cuando se invoca directamente", async () => {
  const sql = await readFile(new URL("../supabase/patches/20261218-guard-chat-context-scope.sql", import.meta.url), "utf8");
  assert.match(sql, /NO EJECUTAR DIRECTAMENTE EN PRODUCCION/);
  assert.match(sql, /and c\.project_id is null/);
  assert.match(sql, /and tt\.project_id is null/);
  assert.match(sql, /else public\.ia_personal_get_project_context\(v_project_id\) end/);
  assert.doesNotMatch(sql, /^\s*(?:grant|revoke)\b/im);
});
