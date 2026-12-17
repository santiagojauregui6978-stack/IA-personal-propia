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

- La cola privada y sus RPC están creadas en Supabase.
- `ia-device-auth` v4 verifica firmas y ofrece rutas firmadas para consultar y actualizar órdenes.
- `ia-device-command-admin` v1 acepta solicitudes de órdenes solo con JWT de usuario válido.
- La app Android tiene la interfaz de consulta y confirmación local.
- No se creó ninguna orden real ni se vinculó un teléfono físico durante el desarrollo.

## Estado de compilación

La versión con consulta manual y confirmación local compiló correctamente en GitHub Actions (run `50026852169`). Artefacto `ia-personal-android-debug`, ID `17102409619`, SHA-256 `590313381abe46221001a45877eb223f6a2fe161e9bbd977edf0c07f17f9e998`, disponible hasta el 24-12-2026. La compilación confirma el código, pero no sustituye la prueba real en el Motorola. No se instaló todavía.
