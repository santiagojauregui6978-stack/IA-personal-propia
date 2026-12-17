# IA Personal Propia — aplicación Android complementaria

Primera base nativa para el Motorola Edge 60 Fusion y otros teléfonos Android compatibles.

## Qué incluye esta versión inicial

- Aplicación Android nativa en Kotlin, separada de la PWA existente.
- Pantalla de prueba para abrir WhatsApp, Chrome, cámara, ajustes de Bluetooth, ajustes generales y alarmas.
- Pantalla manual de pruebas; todavía no recibe órdenes externas.
- Lista cerrada de destinos. No acepta órdenes externas ni intents arbitrarios.
- No solicita permisos de micrófono, contactos, archivos, accesibilidad ni administración del dispositivo.
- Usa Internet solo para enviar el código temporal y la clave pública al endpoint de emparejamiento HTTPS. No tiene servicio de fondo ni recibe órdenes remotas.

## Cómo abrir el proyecto

Abrir la carpeta `android` con Android Studio actualizado. Usar JDK 17 y permitir que Android Studio sincronice Gradle. El proyecto usa Android Gradle Plugin 8.7.3, Kotlin 2.0.21 y SDK 35.

## Límites deliberados

Esta es una base de desarrollo, no un APK publicado ni una integración terminada con el motor de IA. La PWA todavía no envía órdenes a esta app. Se retiró deliberadamente la recepción por enlaces externos sin autenticar. La siguiente etapa diseñará un emparejamiento autenticado entre la sesión del propietario y el dispositivo, con permisos mínimos, órdenes firmadas/expirables y registro de actividad antes de habilitar el control remoto.

No se implementa servicio de accesibilidad ni control oculto de otras aplicaciones. Las pantallas bancarias, autenticaciones biométricas, PIN, contraseñas y códigos de un solo uso quedan fuera del alcance de la IA. Si una app pide autenticación, la persona la completa directamente en la interfaz oficial.

## Seguridad

- Solo se ejecutan destinos explícitos enumerados en `MainActivity.kt`.
- Las acciones sensibles y las que afectan a terceros requerirán confirmación adicional en la integración futura.
- Abrir una app o pantalla no significa que la operación dentro de esa app haya sido completada.
- No se deben agregar permisos amplios sin justificar su necesidad, explicar su uso y obtener consentimiento.

## Estado de compilación

La primera compilación detectó que Java compilaba con destino 1.8 y Kotlin con destino 17. Se alinearon ambos destinos en JVM 17 en `app/build.gradle.kts`; la compilación posterior terminó correctamente y generó el artefacto `ia-personal-android-debug` (17 dic 2026). Tras esa compilación se reforzó el límite de seguridad retirando la recepción de enlaces externos; esa última modificación requiere una nueva compilación.
