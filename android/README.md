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

## Próximos pasos

1. Revisar de forma estática el flujo de expiración y errores del cliente.
2. Confirmar que la compilación final corresponde al código revisado.
3. Cuando el usuario esté disponible, realizar una prueba controlada de vínculo y de una orden inocua, con confirmación visible.
4. No habilitar servicios de fondo, accesibilidad ni permisos especiales sin diseño y consentimiento explícitos.
