package com.iapersonal.propia

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyPairGenerator
import java.security.spec.ECGenParameterSpec
import org.json.JSONObject

@RunWith(AndroidJUnit4::class)
class DeviceExecutionPolicyStoreTest {
    private val context
        get() = InstrumentationRegistry.getInstrumentation().targetContext

    private lateinit var store: DeviceExecutionPolicyStore

    @Before
    fun resetPolicy() {
        store = DeviceExecutionPolicyStore(context)
        store.revoke()
    }

    @Test
    fun newInstallStartsDisabled() {
        val policy = store.read()
        assertFalse(policy.enabled)
        assertTrue(policy.allowedActions.isEmpty())
    }

    @Test
    fun selectedActionsPersistEncryptedAndRemainDisabled() {
        val selected = setOf("open_whatsapp", "open_camera")
        store.save(DeviceExecutionPolicyStore.Policy(enabled = false, allowedActions = selected))

        val restored = store.read()
        assertFalse(restored.enabled)
        assertEquals(selected, restored.allowedActions)

        val storedValue = context.getSharedPreferences(
            "ia_personal_execution_policy",
            android.content.Context.MODE_PRIVATE
        ).getString("encrypted_policy_v1", "") ?: ""
        assertFalse("Plain action names must not appear in preferences", storedValue.contains("open_whatsapp"))
    }

    @Test
    fun enabledPolicyAllowsOnlySelectedActions() {
        store.save(
            DeviceExecutionPolicyStore.Policy(
                enabled = true,
                allowedActions = setOf("open_whatsapp")
            )
        )

        assertTrue(store.allows("open_whatsapp"))
        assertFalse(store.allows("open_chrome"))
        assertFalse(store.allows("send_messages"))
    }

    @Test
    fun automaticCommandMappingIsClosedAndExact() {
        assertEquals(
            "open_whatsapp",
            RemoteCommandPolicy.actionForAutomaticExecution(
                "open_app",
                JSONObject().put("package", "com.whatsapp")
            )
        )
        assertEquals(
            "open_camera",
            RemoteCommandPolicy.actionForAutomaticExecution("open_camera", JSONObject())
        )
        assertEquals(
            "show_alarms",
            RemoteCommandPolicy.actionForAutomaticExecution("open_alarms", JSONObject())
        )
        assertEquals(
            null,
            RemoteCommandPolicy.actionForAutomaticExecution(
                "open_app",
                JSONObject().put("package", "com.whatsapp").put("extra", true)
            )
        )
        assertEquals(
            null,
            RemoteCommandPolicy.actionForAutomaticExecution(
                "open_settings",
                JSONObject().put("screen", "general")
            )
        )
    }

    @Test
    fun pausePreservesSelectionButDisablesPolicy() {
        val selected = setOf("open_chrome")
        store.save(DeviceExecutionPolicyStore.Policy(enabled = true, allowedActions = selected))

        store.pause()

        val paused = store.read()
        assertFalse(paused.enabled)
        assertEquals(selected, paused.allowedActions)
        assertFalse(store.allows("open_chrome"))
    }

    @Test
    fun revokeDeletesPolicyAndLeavesSigningKeyAlone() {
        val signingAlias = "ia_personal_device_signing_v1"
        val keyStore = java.security.KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (keyStore.containsAlias(signingAlias)) {
            keyStore.deleteEntry(signingAlias)
        }

        val generator = KeyPairGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_EC,
            "AndroidKeyStore"
        )
        val spec = KeyGenParameterSpec.Builder(
            signingAlias,
            KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY
        )
            .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
            .setDigests(KeyProperties.DIGEST_SHA256)
            .setUserAuthenticationRequired(false)
            .build()
        generator.initialize(spec)
        val generatedKey = generator.generateKeyPair()
        assertEquals("EC", generatedKey.public.algorithm)

        val before = java.security.KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        assertTrue("The ECDSA pairing key must exist before policy revocation", before.containsAlias(signingAlias))

        store.save(DeviceExecutionPolicyStore.Policy(enabled = false, allowedActions = setOf("open_whatsapp")))
        store.revoke()

        assertFalse(store.read().enabled)
        assertTrue(store.read().allowedActions.isEmpty())
        val after = java.security.KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        assertTrue("Policy revocation must preserve the ECDSA pairing key", after.containsAlias(signingAlias))
        assertEquals("EC", (after.getCertificate(signingAlias).publicKey).algorithm)
    }

    @Test
    fun automaticExecutionRequiresServerAndLocalAuthorization() {
        assertTrue(
            RemoteCommandPolicy.canExecuteAutomatically(
                requiresConfirmation = false,
                action = "open_whatsapp",
                localPolicyAllows = true
            )
        )
        assertFalse(
            RemoteCommandPolicy.canExecuteAutomatically(
                requiresConfirmation = true,
                action = "open_whatsapp",
                localPolicyAllows = true
            )
        )
        assertFalse(
            RemoteCommandPolicy.canExecuteAutomatically(
                requiresConfirmation = false,
                action = "open_whatsapp",
                localPolicyAllows = false
            )
        )
        assertFalse(
            RemoteCommandPolicy.canExecuteAutomatically(
                requiresConfirmation = false,
                action = null,
                localPolicyAllows = true
            )
        )
    }

    @Test
    fun missingServerConfirmationFlagDefaultsToManual() {
        val command = JSONObject()
        val requiresConfirmation = command.optBoolean("requires_confirmation", true)

        assertTrue(requiresConfirmation)
        assertFalse(
            RemoteCommandPolicy.canExecuteAutomatically(
                requiresConfirmation,
                "open_whatsapp",
                localPolicyAllows = true
            )
        )
    }

    @Test
    fun corruptedCiphertextFailsClosed() {
        context.getSharedPreferences("ia_personal_execution_policy", android.content.Context.MODE_PRIVATE)
            .edit()
            .putString("encrypted_policy_v1", "not-valid-ciphertext")
            .commit()

        val policy = store.read()
        assertFalse(policy.enabled)
        assertTrue(policy.allowedActions.isEmpty())
    }

    @Test
    fun unsupportedActionsAreRejected() {
        assertThrows(IllegalArgumentException::class.java) {
            store.save(DeviceExecutionPolicyStore.Policy(enabled = true, allowedActions = setOf("send_messages")))
        }
    }
}
