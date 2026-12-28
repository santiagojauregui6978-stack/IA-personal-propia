export type FinalCommandHttpResult = {
  httpStatus: 200 | 409;
  body: Record<string, string | boolean>;
};

/**
 * Maps the authoritative database command status to the HTTP contract consumed
 * by Android. A cancelled command must never look successful to the client.
 */
export function finalCommandHttpResult(
  finalStatus: string,
  commandId: string,
): FinalCommandHttpResult {
  if (finalStatus === "cancelled") {
    return {
      httpStatus: 409,
      body: {
        error: "execution_consent_missing_or_revoked",
        status: "cancelled",
        command_id: commandId,
      },
    };
  }

  return {
    httpStatus: 200,
    body: {
      updated: true,
      status: finalStatus,
      command_id: commandId,
    },
  };
}
