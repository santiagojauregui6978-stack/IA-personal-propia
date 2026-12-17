package com.iapersonal.propia

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.AlarmClock
import android.provider.MediaStore
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * Primer puente Android de IA Personal Propia.
 *
 * Solo acepta destinos enumerados en esta clase. No interpreta intents arbitrarios,
 * no solicita permisos de accesibilidad y no puede leer credenciales ni autenticación.
 */
class MainActivity : Activity() {
    private lateinit var status: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        render()
        handleCommand(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleCommand(intent)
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
            setPadding(0, 8, 0, 22)
        }
        status = TextView(this).apply {
            text = "Listo. Elegí una acción de prueba."
            textSize = 14f
            setTextColor(android.graphics.Color.rgb(190, 220, 210))
            gravity = Gravity.CENTER
            setPadding(0, 8, 0, 18)
        }
        root.addView(title)
        root.addView(subtitle)
        root.addView(status)
        addAction(root, "Abrir WhatsApp") { openPackage("com.whatsapp", "WhatsApp") }
        addAction(root, "Abrir Chrome") { openPackage("com.android.chrome", "Chrome") }
        addAction(root, "Abrir cámara") { launchIntent(Intent(MediaStore.ACTION_IMAGE_CAPTURE), "Cámara") }
        addAction(root, "Abrir Bluetooth") { launchIntent(Intent(Settings.ACTION_BLUETOOTH_SETTINGS), "Ajustes de Bluetooth") }
        addAction(root, "Abrir ajustes") { launchIntent(Intent(Settings.ACTION_SETTINGS), "Ajustes") }
        addAction(root, "Mostrar alarmas") { launchIntent(Intent(AlarmClock.ACTION_SHOW_ALARMS), "Alarmas") }

        val foot = TextView(this).apply {
            text = "La autenticación biométrica y las claves quedan siempre bajo tu control."
            textSize = 12f
            setTextColor(android.graphics.Color.LTGRAY)
            gravity = Gravity.CENTER
            setPadding(0, 24, 0, 0)
        }
        root.addView(foot)
        val scroll = ScrollView(this).apply { addView(root) }
        setContentView(scroll)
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

    private fun handleCommand(source: Intent?) {
        val uri: Uri = source?.data ?: return
        if (uri.scheme != "iapersonal" || uri.host != "accion" || uri.path != "/abrir") {
            status.text = "Orden no reconocida."
            return
        }
        when (uri.getQueryParameter("destino")?.lowercase()) {
            "whatsapp" -> openPackage("com.whatsapp", "WhatsApp")
            "chrome" -> openPackage("com.android.chrome", "Chrome")
            "camara", "cámara" -> launchIntent(Intent(MediaStore.ACTION_IMAGE_CAPTURE), "Cámara")
            "bluetooth" -> launchIntent(Intent(Settings.ACTION_BLUETOOTH_SETTINGS), "Ajustes de Bluetooth")
            "ajustes" -> launchIntent(Intent(Settings.ACTION_SETTINGS), "Ajustes")
            "alarmas" -> launchIntent(Intent(AlarmClock.ACTION_SHOW_ALARMS), "Alarmas")
            else -> status.text = "Destino no autorizado o desconocido."
        }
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
