# IA Personal Propia — aplicación Android complementaria

Primera base nativa para el Motorola Edge 60 Fusion y otros teléfonos Android compatibles.

## Qué incluye esta versión

- Aplicación Android nativa en Kotlin, separada de la PWA existente.
- Acciones manuales locales para abrir WhatsApp, Chrome, cámara, Bluetooth, ajustes y alarmas.
- Emparejamiento HTTPS con código temporal de un solo uso.
- Clave ECDSA P-256 generada y protegida por Android Keystore; la clave privada no sale del teléfono.
- Verificación de identidad del dispositivo con solicitudes firmadas.
- Consulta manual de órdenes pendientes desde un botón; no hay sondeo en segundo plano.
- Confirmación visible obligatoria antes de ejecutar cada orden recibida.
- Lista estricta de acciones permitidas: abrir WhatsApp o Chrome, cámara, ajustes generales/Bluetooth y alarmas.
- Registro firmado de autorización y resultado de ejecución.
- No solicita permisos de micrófono, contactos, SMS, archivos, accesibilidad ni administración del dispositivo.

## Cómo abrir el proyecto

Abrir la carpeta `android` con Android Studio actualizado. Usar JDK 17 y permitir que Android Studio sincronice Gradle. El proyecto usa Android Gradle Plugin 8.7.3, Kotlin 2.0.21 y SDK 35.

## Límites deliberados

Esta es una base de desarrollo. El vínculo y la ejecución todavía deben probarse físicamente en el Motorola Edge 60 Fusion. La app no tiene servicio de fondo, no se activa sola y no recibe enlaces externos ni intents arbitrarios.

No se implementa servicio de accesibilidad ni control oculto de otras aplicaciones. Las pantallas bancarias, autenticaciones biométricas, PIN, contraseñas y códigos de un solo uso quedan fuera del alcance de la IA. Si una app pide autenticación, la persona la completa directamente en la interfaz oficial.

## Seguridad

- Las solicitudes Android se firman con la clave privada no exportable de Android Keystore.
- El servidor valida dispositivo activo, firma ECDSA, timestamp y nonce único antes de atender una consulta o cambio de estado.
- Las órdenes vencen en un máximo de 5 minutos y se entregan con un lease temporal.
- Cada orden exige confirmación local; la app vuelve a validar la lista permitida antes de abrir una pantalla.
- El backend nunca entrega shell, código, URLs, nombres de componentes arbitrarios ni comandos libres.
- Abrir una app o pantalla no significa que una operación dentro de ella haya sido completada.
- No se solicitan ni almacenan huella, rostro, PIN, patrón, contraseña ni OTP.

## Estado de integración

- La cola privada y sus RPC están protegidas por autenticación de dispositivo, firma ECDSA y permisos de servicio restringidos.
- `ia-device-auth` v6 exige POST en las rutas firmadas y valida firma, timestamp y nonce.
- `ia-device-enroll` v4 limita la lectura del cuerpo a 8 KB y aplica protección antiabuso por origen.
- La administración de órdenes requiere JWT de usuario válido; la consulta de órdenes desde el Motorola es firmada por el dispositivo.
- La app Android consulta manualmente órdenes, presenta confirmación local y registra el resultado.
- La integración de extremo a extremo todavía no se probó con un teléfono físico; no se creó ninguna orden real.

## Estado de compilación — 2026-12-17

- Rama: `android-companion-foundation`.
- Commit compilado: `3c03b8987518ed8a000a6ba2a462bb7786a0224d`.
- GitHub Actions run `50050610997`, ejecución 41: **success**.
- Los pasos de Java 17, Gradle 8.9, compilación `:app:assembleDebug` y publicación del artefacto finalizaron correctamente.
- Artefacto `ia-personal-android-debug`, ID `17116116256`, digest SHA-256 del ZIP: `bd33364d6e08111d7427b3e724cfa7f1ba51f34b855c390273b57abadde4cd8f`.
- Disponible hasta el 24-12-2026.
- La compilación no sustituye la prueba real en el Motorola. No se instaló todavía.

## Auditoría estática del flujo de órdenes — 2026-12-17

- El cliente envía `POST` en verificación, consulta y actualización de estado; no utiliza `GET` para rutas firmadas.
- El servidor activo `ia-device-auth` v6 responde 405 a métodos distintos de POST (salvo OPTIONS de preflight). La fuente activa confirma SHA-256 `f05e72d08e870f234dc3e448888eafde4e5590528d0576a71e7ae96354e302e8`.
- La consulta obtiene una concesión temporal; la confirmación local ocurre antes de pasar a `approved` y luego `executing`.
- La base de datos valida el dispositivo activo, token de concesión, vencimiento de la concesión y vencimiento de la orden en cada transición.
- Las transiciones admitidas son estrictas: `awaiting_confirmation` → `approved` o `rejected`; `approved` → `executing`; `executing` → `completed` o `failed`.
- Una orden vencida o con concesión inválida se rechaza. Una orden que ya pasó a `executing` no se vuelve a reclamar automáticamente; esto evita repetir una acción si se pierde la respuesta de red.
- Si se pierde conexión entre registrar `executing` e iniciar la pantalla, la orden puede quedar sin resultado final, pero no se reejecuta automáticamente. Es un comportamiento conservador y seguro; deberá tratarse en una futura interfaz de recuperación, sin reintento ciego.
- La ejecución local vuelve a validar tipo y contenido exacto del payload y solo usa destinos Android enumerados. No acepta comandos, URLs ni componentes arbitrarios.
- Revisión estática sin defectos críticos detectados en el flujo examinado. No sustituye pruebas reales de red, expiración ni dispositivo físico.

## Ajuste posterior de seguridad — 2026-12-17

- Commit de código: `8d9cfb554be742a2dc3c48955986f24437aec4f5`.
- Si una orden recibida tiene un tipo o payload fuera de la lista permitida, Android la bloquea y ahora también informa el rechazo al servidor usando el ID y lease válidos. Esto libera la concesión y evita que una orden inválida reaparezca repetidamente.
- Si los identificadores de la orden o del lease no tienen formato válido, la app no intenta enviar una actualización ni ejecutar nada.
- GitHub Actions run `50089152855` (ejecución 44), sobre el commit `8d9cfb554be742a2dc3c48955986f24437aec4f5`: **success**. La compilación `:app:assembleDebug` y la publicación del APK terminaron correctamente.
- Artefacto nuevo `ia-personal-android-debug`, ID `17133492496`, tamaño 830725 bytes, digest SHA-256 del ZIP `93a53e911e7949b2977aee0e6aac3c88717249a806eb6412265c5656523d5d8e`, disponible hasta el 24-12-2026.
- Esta compilación certifica el ajuste de rechazo de órdenes inválidas. No significa que se haya instalado ni probado en el Motorola.
- No se generó ni instaló ninguna orden real y no se probó en el Motorola.

## Verificación de restricciones de órdenes — 2026-12-17

- La tabla privada `device_commands` restringe `command_type` a `open_app`, `open_camera`, `open_settings` y `open_alarms`; el payload debe ser un objeto JSON.
- `requires_confirmation` es obligatorio y su valor predeterminado es `true`.
- Los estados están limitados por una restricción de base de datos y los tokens/fechas de lease deben estar ambos presentes o ambos ausentes.
- Estas restricciones complementan la validación del backend y la lista permitida del cliente. Se verificaron mediante consultas de solo lectura; no se modificó la base de datos.

## Próximos pasos

1. Realizar pruebas controladas de vínculo y verificación desde el Motorola cuando el usuario esté disponible.
2. Probar una orden inocua con confirmación visible y comprobar su estado final en el servidor.
3. Revisar experiencia de voz/PWA y sesión autenticada desde Chrome real.
4. No habilitar servicios de fondo, accesibilidad ni permisos especiales sin diseño y consentimiento explícitos.
