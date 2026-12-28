package com.iapersonal.propia

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Build
import android.provider.AlarmClock
import android.provider.MediaStore
import android.provider.Settings
import android.util.Base64
import android.view.Gravity
import android.widget.Button
import android.widget.CheckBox
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.spec.ECGenParameterSpec

/**
 * Puente Android de IA Personal Propia.
 *
 * Las acciones locales usan destinos enumerados. El emparejamiento registra
 * únicamente la clave pública; la clave privada se genera y permanece en Android Keystore.
 * Las órdenes remotas se consultan automáticamente mientras la actividad está visible.
 * La ejecución mantiene la confirmación local salvo autorización doble explícita.
 */
class MainActivity : Activity() {
    private lateinit var status: TextView
    private lateinit var pairingCode: EditText
    private lateinit var pairButton: Button
    private lateinit var verifyButton: Button
    private lateinit var commandButton: Button
    private val commandPollHandler = Handler(Looper.getMainLooper())
    private var activityResumed = false
    private var commandPollInProgress = false
    private var commandDialogShowing = false

    private val commandPollRunnable = object : Runnable {
        override fun run() {
            if (!activityResumed) return
            if (!commandDialogShowing) pollForCommand(silent = true)
            commandPollHandler.postDelayed(this, COMMAND_POLL_INTERVAL_MS)
        }
    }

    companion object {
        private const val COMMAND_POLL_INTERVAL_MS = 30_000L
        private const val KEY_ALIAS = "ia_personal_device_signing_v1"
        private const val ENROLL_URL =
            "https://nyoaaaapshdptqiwjtpv.supabase.co/functions/v1/ia-device-enroll"
        private const val DEVICE_AUTH_BASE_URL =
            "https://nyoaaaapshdptqiwjtpv.supabase.co/functions/v1/ia-device-auth"
        // Clave publicable del proyecto. No es una clave secreta ni permite saltar RLS.
        private const val SUPABASE_PUBLISHABLE_KEY =
            "sb_publishable_ZjXRaBQQ-jRr8rZwYF-R1A_4e0-KsXL"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        render()
    }

    override fun onResume() {
        super.onResume()
        activityResumed = true
        commandPollHandler.removeCallbacks(commandPollRunnable)
        commandPollHandler.postDelayed(commandPollRunnable, 2_000L)
    }

    override fun onPause() {
        activityResumed = false
        commandPollHandler.removeCallbacks(commandPollRunnable)
        super.onPause()
    }

    private fun render() {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(28, 36, 28, 28)
            setBackgroundColor(android.graphics.Color.rgb(12, 20, 32))
        }
        val title = TextView(this).apply {
            text = "IA Personal"
            textSize = 27f
            setTextColor(android.graphics.Color.WHITE)
            gravity = Gravity.CENTER
        }
        val subtitle = TextView(this).apply {
            text = "Puente seguro con tu teléfono"
            textSize = 15f
            setTextColor(android.graphics.Color.LTGRAY)
            gravity = Gravity.CENTER
            setPadding(0, 8, 0, 18)
        }
        status = TextView(this).apply {
            val savedId = getSharedPreferences("ia_personal", MODE_PRIVATE)
                .getString("paired_device_id", null)
            text = if (savedId.isNullOrBlank()) {
                "Listo. El teléfono todavía no está vinculado."
            } else {
                "Este teléfono está vinculado. IA Personal buscará órdenes automáticamente mientras esta app permanezca abierta."
            }
            textSize = 14f
            setTextColor(android.graphics.Color.rgb(190, 220, 210))
            gravity = Gravity.CENTER
            setPadding(0, 8, 0, 18)
        }
        root.addView(title)
        root.addView(subtitle)
        root.addView(status)

        val pairingTitle = TextView(this).apply {
            text = "Vincular este teléfono"
            textSize = 18f
            setTextColor(android.graphics.Color.WHITE)
            setPadding(0, 16, 0, 4)
        }
        val pairingNote = TextView(this).apply {
            text = "Generá el código desde IA Personal Propia en la web y pegalo aquí. Dura 5 minutos y se usa una sola vez."
            textSize = 13f
            setTextColor(android.graphics.Color.LTGRAY)
            setPadding(0, 0, 0, 10)
        }
        pairingCode = EditText(this).apply {
            hint = "Código de vínculo"
            isSingleLine = true
            inputType = android.text.InputType.TYPE_CLASS_TEXT or
                android.text.InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
            setTextColor(android.graphics.Color.WHITE)
            setHintTextColor(android.graphics.Color.GRAY)
            setPadding(14, 12, 14, 12)
        }
        pairButton = Button(this).apply {
            text = "Vincular de forma segura"
            isAllCaps = false
            setOnClickListener { pairDevice() }
        }
        root.addView(pairingTitle)
        root.addView(pairingNote)
        root.addView(pairingCode, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ))
        root.addView(pairButton, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { bottomMargin = 8 })
        verifyButton = Button(this).apply {
            text = "Verificar identidad del teléfono"
            isAllCaps = false
            setOnClickListener { verifyDeviceIdentity() }
        }
        root.addView(verifyButton, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { bottomMargin = 8 })
        commandButton = Button(this).apply {
            text = "Buscar órdenes ahora"
            isAllCaps = false
            setOnClickListener { pollForCommand() }
        }
        root.addView(commandButton, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { bottomMargin = 18 })

        // La política se puede preparar localmente, pero no se activa todavía:
        // el servicio de recepción/ejecución en segundo plano aún no existe.
        val policyStore = DeviceExecutionPolicyStore(this)
        val savedPolicy = policyStore.read()
        val policyTitle = TextView(this).apply {
            text = "Control remoto y permisos"
            textSize = 18f
            setTextColor(android.graphics.Color.WHITE)
            setPadding(0, 8, 0, 4)
        }
        val policyNote = TextView(this).apply {
            text = "Estado: DESACTIVADO. Podés preparar la lista de acciones que aceptarías. Guardarla no habilita órdenes automáticas; cada orden sigue requiriendo confirmación y el servicio remoto todavía no está activo."
            textSize = 13f
            setTextColor(android.graphics.Color.LTGRAY)
            setPadding(0, 0, 0, 10)
        }
        root.addView(policyTitle)
        root.addView(policyNote)

        val actionChecks = linkedMapOf<String, CheckBox>()
        val policyOptions = listOf(
            "open_whatsapp" to "Permitir abrir WhatsApp",
            "open_chrome" to "Permitir abrir Chrome",
            "open_camera" to "Permitir abrir la cámara",
            "show_alarms" to "Permitir mostrar alarmas"
        )
        policyOptions.forEach { (action, label) ->
            val checkBox = CheckBox(this).apply {
                text = label
                isChecked = action in savedPolicy.allowedActions
                setTextColor(android.graphics.Color.WHITE)
                buttonTintList = android.content.res.ColorStateList.valueOf(
                    android.graphics.Color.rgb(190, 220, 210)
                )
            }
            actionChecks[action] = checkBox
            root.addView(checkBox)
        }

        val savePolicyButton = Button(this).apply {
            text = "Guardar selección (sin activar)"
            isAllCaps = false
            setOnClickListener {
                try {
                    val selected = actionChecks.filterValues { it.isChecked }.keys.toSet()
                    policyStore.save(
                        DeviceExecutionPolicyStore.Policy(
                            enabled = false,
                            allowedActions = selected
                        )
                    )
                    status.text = "Selección guardada cifrada en este teléfono. El control remoto continúa DESACTIVADO."
                } catch (_: Exception) {
                    status.text = "No se pudo guardar la selección. No se activó ninguna autorización."
                }
            }
        }
        root.addView(savePolicyButton, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { bottomMargin = 6 })

        val pausePolicyButton = Button(this).apply {
            text = "Pausar / dejar desactivado"
            isAllCaps = false
            setOnClickListener {
                try {
                    policyStore.pause()
                    status.text = "Control remoto desactivado. La selección guardada se conserva."
                } catch (_: Exception) {
                    status.text = "No se pudo confirmar la pausa. No se habilitó la ejecución automática."
                }
            }
        }
        root.addView(pausePolicyButton, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { bottomMargin = 6 })

        val revokePolicyButton = Button(this).apply {
            text = "Revocar y borrar selección local"
            isAllCaps = false
            setOnClickListener {
                AlertDialog.Builder(this@MainActivity)
                    .setTitle("Revocar permisos preparados")
                    .setMessage("Se borrará la selección local y su clave de cifrado. El vínculo seguro del teléfono y su clave ECDSA no se modificarán. ¿Continuar?")
                    .setNegativeButton("Cancelar", null)
                    .setPositiveButton("Revocar") { _, _ ->
                        try {
                            policyStore.revoke()
                            actionChecks.values.forEach { it.isChecked = false }
                            status.text = "Selección local revocada. El emparejamiento del teléfono permanece intacto."
                        } catch (_: Exception) {
                            status.text = "No se pudo completar la revocación local."
                        }
                    }
                    .show()
            }
        }
        root.addView(revokePolicyButton, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { bottomMargin = 18 })

        addAction(root, "Abrir WhatsApp") { openPackage("com.whatsapp", "WhatsApp") }
        addAction(root, "Abrir Chrome") { openPackage("com.android.chrome", "Chrome") }
        addAction(root, "Abrir cámara") { launchIntent(Intent(MediaStore.ACTION_IMAGE_CAPTURE), "Cámara") }
        addAction(root, "Abrir Bluetooth") { launchIntent(Intent(Settings.ACTION_BLUETOOTH_SETTINGS), "Ajustes de Bluetooth") }
        addAction(root, "Abrir ajustes") { launchIntent(Intent(Settings.ACTION_SETTINGS), "Ajustes") }
        addAction(root, "Mostrar alarmas") { launchIntent(Intent(AlarmClock.ACTION_SHOW_ALARMS), "Alarmas") }

        val foot = TextView(this).apply {
            text = "La clave privada queda dentro de Android Keystore. Cada orden remota requiere tu confirmación en esta pantalla. No se solicitan huella, rostro, PIN ni contraseña."
            textSize = 12f
            setTextColor(android.graphics.Color.LTGRAY)
            gravity = Gravity.CENTER
            setPadding(0, 24, 0, 0)
        }
        root.addView(foot)
        val scroll = ScrollView(this).apply { addView(root) }
        setContentView(scroll)
    }

    private fun pairDevice() {
        val code = pairingCode.text.toString().trim()
        if (!code.matches(Regex("^[A-Za-z0-9_-]{43}$"))) {
            status.text = "El código debe tener 43 caracteres. Generá uno nuevo desde la web si venció."
            return
        }
        pairButton.isEnabled = false
        status.text = "Preparando la clave segura y verificando el código…"

        Thread {
            var message = "No se pudo completar el vínculo."
            var success = false
            try {
                val keyPair = getOrCreateSigningKey()
                val publicKey = Base64.encodeToString(
                    keyPair.public.encoded,
                    Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING
                )
                val deviceLabel = "${Build.MANUFACTURER} ${Build.MODEL}"
                    .replace(Regex("[\\p{C}]"), "")
                    .take(80)
                    .ifBlank { "Android" }
                val body = JSONObject()
                    .put("pairing_code", code)
                    .put("public_key_spki", publicKey)
                    .put("device_label", deviceLabel)

                val connection = (URL(ENROLL_URL).openConnection() as HttpURLConnection).apply {
                    requestMethod = "POST"
                    connectTimeout = 15000
                    readTimeout = 15000
                    doOutput = true
                    setRequestProperty("apikey", SUPABASE_PUBLISHABLE_KEY)
                    setRequestProperty("Content-Type", "application/json; charset=utf-8")
                    setRequestProperty("Accept", "application/json")
                }
                try {
                    connection.outputStream.use {
                        it.write(body.toString().toByteArray(Charsets.UTF_8))
                    }
                    val responseCode = connection.responseCode
                    val stream = if (responseCode in 200..299) {
                        connection.inputStream
                    } else {
                        connection.errorStream
                    }
                    val responseText = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: "{}"
                    val response = JSONObject(responseText)
                    if (responseCode == 201 && response.optBoolean("paired")) {
                        val deviceId = response.optString("device_id")
                        getSharedPreferences("ia_personal", MODE_PRIVATE).edit()
                            .putString("paired_device_id", deviceId)
                            .apply()
                        success = true
                        message = "Teléfono vinculado correctamente. Ya podés verificarlo y consultar órdenes pendientes."
                    } else {
                        message = when (response.optString("error")) {
                            "invalid_or_expired_pairing_code" ->
                                "El código venció o no es válido. Generá uno nuevo desde la web."
                            "device_already_registered" ->
                                "Esta clave ya está vinculada. Revisá los dispositivos desde la web."
                            "invalid_public_key" ->
                                "No se pudo validar la clave segura del teléfono."
                            else -> "No se pudo vincular. Revisá el código y la conexión e intentá nuevamente."
                        }
                    }
                } finally {
                    connection.disconnect()
                }
            } catch (_: Exception) {
                message = "No se pudo conectar o preparar la clave. Revisá Internet e intentá nuevamente."
            }
            runOnUiThread {
                status.text = message
                pairButton.isEnabled = true
                if (success) pairingCode.setText("")
            }
        }.start()
    }

    private fun verifyDeviceIdentity() {
        val deviceId = pairedDeviceId()
        if (deviceId == null) {
            status.text = "Primero vinculá este teléfono desde la sección Teléfono de la web."
            return
        }
        verifyButton.isEnabled = false
        status.text = "Verificando la identidad criptográfica del teléfono…"
        Thread {
            val message = try {
                val result = signedPost(deviceId, "/verify", ByteArray(0))
                if (result.optBoolean("authenticated")) {
                    "Identidad verificada por el servidor. No hay órdenes ejecutadas."
                } else {
                    "El servidor no pudo verificar la identidad."
                }
            } catch (e: Exception) {
                friendlyNetworkError(e)
            }
            runOnUiThread {
                status.text = message
                verifyButton.isEnabled = true
            }
        }.start()
    }

    private fun pairedDeviceId(): String? =
        getSharedPreferences("ia_personal", MODE_PRIVATE).getString("paired_device_id", null)

    private fun signedPost(deviceId: String, path: String, body: ByteArray): JSONObject {
        val signed = DeviceRequestSigner.sign(
            deviceId = deviceId,
            method = "POST",
            pathAndQuery = path,
            timestampSeconds = System.currentTimeMillis() / 1000L,
            body = body
        )
        val connection = (URL(DEVICE_AUTH_BASE_URL + path).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = 15000
            readTimeout = 15000
            doOutput = true
            setFixedLengthStreamingMode(body.size)
            setRequestProperty("apikey", SUPABASE_PUBLISHABLE_KEY)
            setRequestProperty("X-IA-Device-Id", signed.deviceId)
            setRequestProperty("X-IA-Timestamp", signed.timestamp)
            setRequestProperty("X-IA-Nonce", signed.nonce)
            setRequestProperty("X-IA-Signature", signed.signature)
            setRequestProperty("Accept", "application/json")
            if (body.isNotEmpty()) setRequestProperty("Content-Type", "application/json; charset=utf-8")
        }
        try {
            connection.outputStream.use { it.write(body) }
            val responseCode = connection.responseCode
            val stream = if (responseCode in 200..299) connection.inputStream else connection.errorStream
            val responseText = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: "{}"
            val response = JSONObject(responseText)
            if (responseCode !in 200..299) {
                throw IllegalStateException(response.optString("error", "request_failed"))
            }
            return response
        } finally {
            connection.disconnect()
        }
    }

    private fun pollForCommand(silent: Boolean = false) {
        if (commandPollInProgress || commandDialogShowing) return
        val deviceId = pairedDeviceId()
        if (deviceId == null) {
            if (!silent) status.text = "Primero vinculá este teléfono desde la sección Teléfono de la web."
            return
        }
        commandPollInProgress = true
        if (!silent) {
            commandButton.isEnabled = false
            status.text = "Consultando órdenes seguras…"
        }
        Thread {
            var pending: JSONObject? = null
            val message = try {
                val response = signedPost(deviceId, "/commands/next", ByteArray(0))
                pending = response.optJSONObject("command")
                if (pending == null) "No hay órdenes pendientes para este teléfono."
                else "Hay una orden pendiente. Revisá la confirmación."
            } catch (e: Exception) {
                friendlyNetworkError(e)
            }
            runOnUiThread {
                commandPollInProgress = false
                commandButton.isEnabled = true
                if (!activityResumed) return@runOnUiThread
                if (!silent || pending != null) status.text = message
                pending?.let { showCommandConfirmation(deviceId, it) }
            }
        }.start()
    }

    private fun showCommandConfirmation(deviceId: String, command: JSONObject) {
        val commandId = command.optString("command_id")
        val leaseToken = command.optString("lease_token")
        val type = command.optString("command_type")
        val payload = command.optJSONObject("payload") ?: JSONObject()
        if (!commandId.matches(Regex("^[0-9a-fA-F-]{36}$")) ||
            !leaseToken.matches(Regex("^[0-9a-fA-F-]{36}$"))) {
            status.text = "El servidor devolvió una orden con identificadores inválidos. No se ejecutó."
            return
        }
        if (!isAllowedCommand(type, payload)) {
            status.text = "El servidor devolvió una orden no permitida. No se ejecutó; se notificará el rechazo."
            updateCommandState(
                deviceId, commandId, leaseToken, "rejected",
                "client_rejected_unsupported_command",
                "La app Android bloqueó una orden fuera de la lista permitida."
            )
            return
        }

        // El servidor debe indicar explícitamente que esta orden no requiere
        // confirmación individual; si el campo falta, se conserva el flujo manual.
        // La política local Keystore sigue siendo una segunda condición obligatoria.
        val policyAction = RemoteCommandPolicy.actionForAutomaticExecution(type, payload)
        val requiresServerConfirmation = command.optBoolean("requires_confirmation", true)
        val localPolicyAllows = policyAction != null &&
            DeviceExecutionPolicyStore(this).allows(policyAction)
        if (RemoteCommandPolicy.canExecuteAutomatically(
                requiresServerConfirmation,
                policyAction,
                localPolicyAllows
            )) {
            status.text = "Orden autorizada por servidor y política local: ${commandDescription(type, payload)}."
            approveAndExecuteCommand(deviceId, commandId, leaseToken, type, payload, policyAction)
            return
        }

        val description = commandDescription(type, payload)
        commandDialogShowing = true
        val confirmationDialog = AlertDialog.Builder(this)
            .setTitle("Confirmar acción")
            .setMessage("IA Personal solicita: $description.\n\n¿Autorizás esta acción ahora?")
            .setPositiveButton("Autorizar") { _, _ ->
                approveAndExecuteCommand(deviceId, commandId, leaseToken, type, payload)
            }
            .setNegativeButton("Rechazar") { _, _ ->
                updateCommandState(deviceId, commandId, leaseToken, "rejected", "user_rejected", "El usuario rechazó la orden.")
            }
            .setCancelable(false)
            .create()
        confirmationDialog.setOnDismissListener { commandDialogShowing = false }
        confirmationDialog.show()
    }

    private fun isAllowedCommand(type: String, payload: JSONObject): Boolean {
        val keys = payload.keys().asSequence().toSet()
        return when (type) {
            "open_app" -> keys == setOf("package") &&
                payload.optString("package") in setOf("com.whatsapp", "com.android.chrome")
            "open_settings" -> keys == setOf("screen") &&
                payload.optString("screen") in setOf("general", "bluetooth")
            "open_camera", "open_alarms" -> keys.isEmpty()
            else -> false
        }
    }

    private fun commandDescription(type: String, payload: JSONObject): String = when (type) {
        "open_app" -> if (payload.optString("package") == "com.whatsapp") "abrir WhatsApp" else "abrir Chrome"
        "open_camera" -> "abrir la cámara"
        "open_settings" -> if (payload.optString("screen") == "bluetooth") "abrir ajustes de Bluetooth" else "abrir ajustes"
        "open_alarms" -> "mostrar tus alarmas"
        else -> "acción desconocida"
    }

    private fun approveAndExecuteCommand(
        deviceId: String,
        commandId: String,
        leaseToken: String,
        type: String,
        payload: JSONObject,
        automaticPolicyAction: String? = null
    ) {
        status.text = "Registrando tu autorización…"
        Thread {
            try {
                updateCommandStateBlocking(deviceId, commandId, leaseToken, "approved", null, null)
                updateCommandStateBlocking(deviceId, commandId, leaseToken, "executing", null, null)
                runOnUiThread {
                    // Volver a comprobar la política justo antes de abrir la app.
                    // Si se pausó o revocó mientras se validaba la orden, no ejecutar.
                    val stillAuthorized = automaticPolicyAction == null ||
                        DeviceExecutionPolicyStore(this).allows(automaticPolicyAction)
                    val launched = stillAuthorized && executeRemoteCommand(type, payload)
                    status.text = if (!stillAuthorized) {
                        "La autorización local se pausó o revocó. La orden no se ejecutó."
                    } else if (launched) {
                        "Android aceptó la solicitud: ${commandDescription(type, payload)}."
                    } else {
                        "Android no pudo completar la apertura solicitada."
                    }
                    Thread {
                        try {
                            updateCommandStateBlocking(
                                deviceId, commandId, leaseToken,
                                if (launched) "completed" else "failed",
                                when {
                                    !stillAuthorized -> "local_policy_revoked_before_execution"
                                    launched -> "android_start_activity_accepted"
                                    else -> "android_start_activity_failed"
                                },
                                when {
                                    !stillAuthorized -> "La política local fue pausada o revocada antes de ejecutar."
                                    launched -> "Android aceptó startActivity."
                                    else -> "No se pudo iniciar la actividad permitida."
                                }
                            )
                        } catch (_: Exception) {
                            runOnUiThread { status.text = "La acción fue procesada, pero no se pudo registrar el resultado en el servidor." }
                        }
                    }.start()
                }
            } catch (e: Exception) {
                runOnUiThread { status.text = "No se autorizó ni ejecutó la orden: ${friendlyNetworkError(e)}" }
            }
        }.start()
    }

    private fun updateCommandState(
        deviceId: String,
        commandId: String,
        leaseToken: String,
        newStatus: String,
        resultCode: String?,
        resultDetail: String?
    ) {
        Thread {
            try {
                updateCommandStateBlocking(deviceId, commandId, leaseToken, newStatus, resultCode, resultDetail)
                runOnUiThread {
                    status.text = if (newStatus == "rejected") "Orden rechazada. No se ejecutó." else "Estado de la orden actualizado."
                }
            } catch (e: Exception) {
                runOnUiThread { status.text = "No se pudo registrar la respuesta: ${friendlyNetworkError(e)}" }
            }
        }.start()
    }

    private fun updateCommandStateBlocking(
        deviceId: String,
        commandId: String,
        leaseToken: String,
        newStatus: String,
        resultCode: String?,
        resultDetail: String?
    ) {
        val body = JSONObject()
            .put("lease_token", leaseToken)
            .put("status", newStatus)
        if (resultCode != null) body.put("result_code", resultCode)
        if (resultDetail != null) body.put("result_detail", resultDetail)
        val bytes = body.toString().toByteArray(Charsets.UTF_8)
        signedPost(deviceId, "/commands/$commandId/state", bytes)
    }

    private fun executeRemoteCommand(type: String, payload: JSONObject): Boolean {
        return try {
            val intent = when (type) {
                "open_app" -> {
                    val packageName = payload.optString("package")
                    if (packageName !in setOf("com.whatsapp", "com.android.chrome")) return false
                    packageManager.getLaunchIntentForPackage(packageName) ?: return false
                }
                "open_camera" -> Intent(MediaStore.ACTION_IMAGE_CAPTURE)
                "open_alarms" -> Intent(AlarmClock.ACTION_SHOW_ALARMS)
                "open_settings" -> if (payload.optString("screen") == "bluetooth") {
                    Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
                } else {
                    Intent(Settings.ACTION_SETTINGS)
                }
                else -> return false
            }
            if (type != "open_app" && intent.resolveActivity(packageManager) == null) return false
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun friendlyNetworkError(error: Exception): String = when (error.message) {
        "request_expired" -> "La solicitud venció. Volvé a intentar."
        "request_replayed" -> "La solicitud ya fue utilizada. Volvé a consultar."
        "device_not_active" -> "El teléfono fue desvinculado o no está activo."
        "invalid_device_signature" -> "El servidor no pudo validar la firma del teléfono."
        "command_lease_expired_or_invalid" -> "La autorización venció. Consultá nuevamente."
        "command_transition_not_allowed" -> "El servidor rechazó ese cambio de estado."
        "execution_consent_missing_or_revoked" -> "El permiso de ejecución automática ya no está vigente. La orden se canceló y no se ejecutó."
        else -> "No se pudo conectar o validar la solicitud. Revisá Internet e intentá nuevamente."
    }

    private fun getOrCreateSigningKey(): KeyPair {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (keyStore.containsAlias(KEY_ALIAS)) {
            val privateKey = keyStore.getKey(KEY_ALIAS, null) as java.security.PrivateKey
            val publicKey = keyStore.getCertificate(KEY_ALIAS).publicKey
            return KeyPair(publicKey, privateKey)
        }

        val generator = KeyPairGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_EC,
            "AndroidKeyStore"
        )
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY
        )
            .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
            .setDigests(KeyProperties.DIGEST_SHA256)
            .setUserAuthenticationRequired(false)
            .build()
        generator.initialize(spec)
        return generator.generateKeyPair()
    }

    private fun addAction(parent: LinearLayout, label: String, action: () -> Unit) {
        val button = Button(this).apply {
            text = label
            isAllCaps = false
            setOnClickListener { action() }
        }
        parent.addView(button, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { bottomMargin = 8 })
    }

    private fun openPackage(packageName: String, label: String) {
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        if (launch == null) {
            status.text = "$label no está instalada o Android no permite abrirla."
            return
        }
        try {
            startActivity(launch)
            status.text = "Se solicitó abrir $label."
        } catch (_: Exception) {
            status.text = "Android no permitió abrir $label."
        }
    }

    private fun launchIntent(action: Intent, label: String) {
        try {
            if (action.resolveActivity(packageManager) == null) {
                status.text = "No se encontró una aplicación compatible con $label."
                return
            }
            startActivity(action)
            status.text = "Se solicitó abrir $label."
        } catch (_: Exception) {
            status.text = "Android no permitió abrir $label."
        }
    }
}
