package com.iapersonal.propia

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Almacén local de la política de ejecución.
 *
 * La política queda cifrada con AES-GCM y una clave no exportable de Android Keystore.
 * Un error de lectura, una clave perdida o un formato desconocido siempre devuelve
 * una política desactivada. Este almacén no activa servicios ni concede permisos Android.
 */
internal class DeviceExecutionPolicyStore(context: Context) {
    data class Policy(
        val enabled: Boolean = false,
        val allowedActions: Set<String> = emptySet(),
        val version: Int = CURRENT_VERSION
    )

    companion object {
        private const val PREFS_NAME = "ia_personal_execution_policy"
        private const val CIPHERTEXT_KEY = "encrypted_policy_v1"
        private const val KEY_ALIAS = "ia_personal_execution_policy_aes_v1"
        private const val CURRENT_VERSION = 1
        private const val GCM_TAG_BITS = 128
        private const val IV_LENGTH_BYTES = 12

        // Lista cerrada inicial. No incluye envío de mensajes, llamadas, pagos,
        // lectura de contenido, permisos, ajustes de seguridad ni borrado.
        val ALLOWED_ACTIONS = setOf(
            "open_whatsapp",
            "open_chrome",
            "open_camera",
            "show_alarms"
        )
    }

    private val preferences = context.applicationContext
        .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    @Synchronized
    fun read(): Policy {
        val encoded = preferences.getString(CIPHERTEXT_KEY, null) ?: return Policy()
        return try {
            val packed = Base64.decode(encoded, Base64.NO_WRAP)
            require(packed.size > IV_LENGTH_BYTES)
            val iv = packed.copyOfRange(0, IV_LENGTH_BYTES)
            val ciphertext = packed.copyOfRange(IV_LENGTH_BYTES, packed.size)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateKey(), GCMParameterSpec(GCM_TAG_BITS, iv))
            val json = JSONObject(String(cipher.doFinal(ciphertext), Charsets.UTF_8))
            val version = json.optInt("version", -1)
            if (version != CURRENT_VERSION) return Policy()
            val actionsJson = json.optJSONArray("allowed_actions") ?: JSONArray()
            val actions = buildSet {
                for (index in 0 until actionsJson.length()) {
                    val action = actionsJson.optString(index)
                    if (action in ALLOWED_ACTIONS) add(action)
                }
            }
            val enabled = json.optBoolean("enabled", false)
            Policy(enabled = enabled && actions.isNotEmpty(), allowedActions = actions, version = version)
        } catch (_: Exception) {
            // Fail closed: no se interpreta corrupción como autorización.
            Policy()
        }
    }

    @Synchronized
    fun save(policy: Policy) {
        require(policy.version == CURRENT_VERSION) { "unsupported_policy_version" }
        require(policy.allowedActions.all { it in ALLOWED_ACTIONS }) { "unsupported_policy_action" }
        val safePolicy = if (policy.enabled && policy.allowedActions.isNotEmpty()) {
            policy
        } else {
            Policy(enabled = false, allowedActions = policy.allowedActions)
        }
        val actions = JSONArray()
        safePolicy.allowedActions.sorted().forEach { actions.put(it) }
        val plaintext = JSONObject()
            .put("version", CURRENT_VERSION)
            .put("enabled", safePolicy.enabled)
            .put("allowed_actions", actions)
            .toString()
            .toByteArray(Charsets.UTF_8)

        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateKey())
        val iv = cipher.iv
        check(iv.size == IV_LENGTH_BYTES) { "unexpected_gcm_iv_length" }
        val ciphertext = cipher.doFinal(plaintext)
        val packed = iv + ciphertext
        val encoded = Base64.encodeToString(packed, Base64.NO_WRAP)
        check(preferences.edit().putString(CIPHERTEXT_KEY, encoded).commit()) {
            "policy_persistence_failed"
        }
    }

    @Synchronized
    fun pause() {
        val current = read()
        save(current.copy(enabled = false))
    }

    @Synchronized
    fun revoke() {
        // Solo elimina la política AES. No toca la clave ECDSA del emparejamiento.
        check(preferences.edit().remove(CIPHERTEXT_KEY).commit()) {
            "policy_revocation_persistence_failed"
        }
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (keyStore.containsAlias(KEY_ALIAS)) keyStore.deleteEntry(KEY_ALIAS)
    }

    fun allows(action: String): Boolean {
        if (action !in ALLOWED_ACTIONS) return false
        val policy = read()
        return policy.enabled && action in policy.allowedActions
    }

    private fun getOrCreateKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = keyStore.getKey(KEY_ALIAS, null) as? SecretKey
        if (existing != null) return existing

        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore"
        )
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build()
        )
        return generator.generateKey()
    }
}
