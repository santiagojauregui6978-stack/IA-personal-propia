package com.iapersonal.propia

import org.json.JSONObject

/**
 * Parses a signed device response and fails closed for every non-2xx status.
 */
internal fun parseSignedHttpResponse(responseCode: Int, responseText: String): JSONObject {
    val response = JSONObject(responseText.ifBlank { "{}" })
    if (responseCode !in 200..299) {
        throw IllegalStateException(response.optString("error", "request_failed"))
    }
    return response
}

/**
 * Runs the local effect only after both server-side state transitions succeed.
 */
internal fun executeAfterServerTransitions(
    approve: () -> Unit,
    markExecuting: () -> Unit,
    execute: () -> Unit
) {
    approve()
    markExecuting()
    execute()
}
