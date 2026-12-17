# IA Personal Propia — aplicación Android complementaria

Primera base nativa para el Motorola Edge 60 Fusion y otros teléfonos Android compatibles.

## Qué incluye esta versión inicial

- Aplicación Android nativa en Kotlin, separada de la PWA existente.
- Pantalla de prueba para abrir WhatsApp, Chrome, cámara, ajustes de Bluetooth, ajustes generales y alarmas.
- Enlace interno limitado: `iapersonal://accion/abrir?destino=whatsapp` (también admite `chrome`, `camara`, `bluetooth`, `ajustes` y `alarmas`).
- Lista cerrada de destinos. No acepta nombres de paquetes ni intents arbitrarios desde un enlace.
- No solicita permisos de micrófono, contactos, archivos, accesibilidad ni administración del dispositivo.
- No incluye acceso a Internet ni conexión al backend todavía.

## Cómo abrir el proyecto

Abrir la carpeta `android` con Android Studio actualizado. Usar JDK 17 y permitir que Android Studio sincronice Gradle. El proyecto usa Android Gradle Plugin 8.7.3, Kotlin 2.0.21 y SDK 35.

## Límites deliberados

Esta es una base de desarrollo, no un APK publicado ni una integración terminada con el motor de IA. La PWA todavía no envía órdenes automáticamente a esta app. La siguiente etapa conectará órdenes estructuradas y autenticadas desde IA Personal Propia, con permisos mínimos, expiración y registro de actividad.

No se implementa servicio de accesibilidad ni control oculto de otras aplicaciones. Las pantallas bancarias, autenticaciones biométricas, PIN, contraseñas y códigos de un solo uso quedan fuera del alcance de la IA. Si una app pide autenticación, la persona la completa directamente en la interfaz oficial.

## Seguridad

- Solo se ejecutan destinos explícitos enumerados en `MainActivity.kt`.
- Las acciones sensibles y las que afectan a terceros requerirán confirmación adicional en la integración futura.
- Abrir una app o pantalla no significa que la operación dentro de esa app haya sido completada.
- No se deben agregar permisos amplios sin justificar su necesidad, explicar su uso y obtener consentimiento.

## Estado de compilación

La primera compilación detectó que Java compilaba con destino 1.8 y Kotlin con destino 17. Se alinearon ambos destinos en JVM 17 en `app/build.gradle.kts`. La compilación debe repetirse para confirmar que el APK se genera correctamente antes de distribuirlo.
