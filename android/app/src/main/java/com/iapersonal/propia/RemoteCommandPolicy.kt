package com.iapersonal.propia

import org.json.JSONObject

/**
 * Traduce únicamente órdenes conocidas a permisos locales preautorizables.
 * La lista es deliberadamente más estrecha que las acciones que pueden
 * solicitar confirmación manual.
 */
internal object RemoteCommandPolicy {
    fun actionForAutomaticExecution(type: String, payload: JSONObject): String? {
        val keys = payload.keys().asSequence().toSet()
        return when (type) {
            "open_app" -> {
                if (keys != setOf("package")) return null
                when (payload.optString("package")) {
                    "com.whatsapp" -> "open_whatsapp"
                    "com.android.chrome" -> "open_chrome"
                    else -> null
                }
            }
            "open_camera" -> if (keys.isEmpty()) "open_camera" else null
            "open_alarms" -> if (keys.isEmpty()) "show_alarms" else null
            // Los ajustes no forman parte de la lista preautorizable.
            else -> null
        }
    }

    /**
     * Automatic execution requires both server authorization (no per-command
     * confirmation requested) and the exact local Keystore policy.
     * Missing/unknown server state must be treated as confirmation required.
     */
    fun canExecuteAutomatically(
        requiresConfirmation: Boolean,
        action: String?,
        localPolicyAllows: Boolean
    ): Boolean {
        return !requiresConfirmation && action != null && localPolicyAllows
    }
}
