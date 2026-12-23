// Pure scope filter shared by the Edge Function and Node tests.
export function selectRecentProjectConversationCandidates(conversations, projectId, currentConversationId) {
  if (!Array.isArray(conversations) || typeof projectId !== "string" || !projectId) return [];
  return conversations
    .filter((conversation) =>
      conversation?.project_id === projectId && conversation?.id !== currentConversationId
    )
    .slice(0, 3);
}
