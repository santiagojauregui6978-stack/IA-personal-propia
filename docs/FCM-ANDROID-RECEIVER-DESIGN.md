# Diseño incremental: recepción de avisos FCM en Android

Estado: propuesta técnica; no implementada, no desplegada y no instalada.

## Objetivo y límites

Incorporar avisos Firebase Cloud Messaging (FCM) para que el Motorola se entere de que hay una orden pendiente sin sondeo permanente. FCM es solamente una señal. Nunca contiene una orden ejecutable, una autorización ni un token de sesión. La autoridad sigue siendo el servidor HTTPS existente y la política cifrada del dispositivo.

Se conserva sin cambios la identidad ECDSA P-256, Android Keystore, nonce, firma, TLS, lease, caducidad, emparejamiento y la arquitectura aprobada en PR #9.

## Flujo propuesto

1. Durante una configuración iniciada por el propietario, el SDK obtiene el token FCM.
2. Android registra o renueva ese token en el backend mediante una solicitud firmada con el mecanismo de dispositivo existente. El backend asocia el token exclusivamente al dispositivo emparejado y activo. Un token presentado por un cliente no autenticado nunca se acepta.
3. Al encolarse una orden válida, el backend envía un mensaje FCM mínimo al token asociado. El mensaje no incluye tipo de orden, payload, texto de conversación, lease, firma ni secreto. Puede incluir únicamente una versión fija del protocolo y un identificador opaco de aviso no autoritativo.
4. FirebaseMessagingService valida el formato mínimo y descarta datos desconocidos. No ejecuta acciones ni confía en el mensaje para identificar o autorizar una orden.
5. El servicio programa trabajo único con WorkManager. El Worker vuelve a consultar /commands/next usando el protocolo ECDSA firmado ya existente.
6. El teléfono valida la orden completa, caducidad, lease, lista cerrada y política local cifrada. Si la política no está activa o no permite la acción, conserva la confirmación/rechazo manual existente.
7. El teléfono reporta los estados mediante el endpoint firmado actual. El chat solo puede informar el resultado realmente confirmado por el backend.

## Entrega, reintentos y duplicados

- FCM puede retrasarse, agruparse, duplicarse o no llegar; nunca se considera una cola confiable.
- El Worker debe tener nombre único y política de reemplazo/append elegida para evitar trabajos simultáneos duplicados.
- La idempotencia final depende del ID de orden, lease y validación del servidor, no del ID del mensaje FCM.
- WorkManager es respaldo diferido, no una garantía de inmediatez ni un sustituto de FCM.
- No implementar polling agresivo periódico. Un trabajo de respaldo debe usar restricciones y frecuencia compatibles con Android y consumo razonable.
- Si el teléfono está sin red, desvinculado, pausado o con política revocada, no se ejecuta nada y el estado debe quedar explícito.

## Servicio en primer plano y Android moderno

No implementar un servicio infinito de tipo dataSync para mantener un socket o sondear la cola. La app apunta a targetSdk 35: Android 15 limita los servicios dataSync en primer plano a un total de seis horas por período de 24 horas y exige detenerlos al vencer el tiempo. Tampoco se debe iniciar ese tipo de servicio desde BOOT_COMPLETED.

La recepción normal de FCM debe ser breve: procesar el aviso y delegar la consulta autenticada a WorkManager. Una notificación persistente/servicio en primer plano solo se añadirá si una función visible y continua concreta lo justifica, con tipo de servicio permitido, consentimiento explícito, botón de pausa/detención y pruebas en el Motorola. No prometer funcionamiento continuo después de reinicio, cierre forzado, restricciones del fabricante o falta de red.

Para Android 13+, explicar y solicitar POST_NOTIFICATIONS cuando corresponda. Denegar la visualización de notificaciones no debe ampliar permisos ni habilitar ejecución; el estado de recepción y las limitaciones deben mostrarse claramente.

## Contrato de backend pendiente

Antes de programar la integración real, definir y revisar:

- operación autenticada para registrar, actualizar y eliminar el token FCM;
- asociación token-dispositivo-propietario, con reemplazo seguro y revocación;
- limpieza de tokens inválidos que FCM reporte;
- envío server-side con credenciales Firebase guardadas solo en el entorno seguro del backend;
- mensaje mínimo, sin datos privados ni comandos;
- protección contra reintentos y límites de frecuencia;
- respuesta explícita cuando el dispositivo está desvinculado o inactivo.

No guardar credenciales de cuenta de servicio en Android, APK, repositorio ni archivo de configuración cliente. El archivo google-services.json es configuración de cliente, no sustituye credenciales administrativas.

## Pruebas obligatorias antes de habilitar la función

1. Compilación debug y APK de pruebas con la configuración Firebase real del paquete com.iapersonal.propia.
2. Recepción con app en primer plano y segundo plano; aviso duplicado; token renovado.
3. Aviso falsificado, campos inesperados y versión desconocida: no ejecutan nada.
4. Token de dispositivo ajeno, dispositivo desvinculado y token revocado: rechazados.
5. FCM recibido pero backend sin órdenes: no ocurre ninguna acción.
6. Orden expirada, lease vencido, replay, payload inválido y acción no permitida: bloqueados.
7. Política desactivada, pausada o revocada entre recepción y ejecución: bloqueada localmente.
8. Sin red, Doze, ahorro de batería, reinicio, cierre forzado y restricciones del fabricante: resultado reportado sin falsas garantías.
9. Verificar que abrir una app solo se reporte como solicitud aceptada por Android, no como tarea terminada dentro de esa app.

## Dependencia externa real

El repositorio todavía no contiene google-services.json ni Firebase Messaging. La integración SDK no debe activarse ni fingirse con valores inventados. Cuando el propietario pueda aportar el archivo descargado del proyecto Firebase que registre exactamente el paquete com.iapersonal.propia, se podrá incorporar y probar la integración cliente. El backend seguirá requiriendo configuración segura independiente para enviar mensajes.

## Fuera de alcance de este cambio

- No modificar tablas, RPC, Edge Functions ni datos de producción.
- No cambiar el emparejamiento ECDSA ni las claves ya guardadas.
- No activar la política local ni instalar APK.
- No permitir mensajes, llamadas, pagos, compras, cambios de seguridad, lectura privada ni otras acciones sensibles.
- No fusionar los PR #10 o #11 como consecuencia de este documento.


## Auditoría del código y backend actual (2026-12-23)

La revisión de solo lectura de la rama Android y del proyecto Supabase confirmó estos puntos:

- `android/app/build.gradle.kts` solo declara los plugins Android/Kotlin y dependencias de pruebas; no incluye Firebase Messaging, WorkManager ni el plugin Google Services.
- `AndroidManifest.xml` solo declara INTERNET y la actividad principal. No declara `FirebaseMessagingService`, receptor de arranque, permisos de notificación ni un servicio de ejecución en primer plano.
- `MainActivity.pollForCommand()` consulta `/commands/next` únicamente al tocar «Buscar órdenes pendientes».
- El código actual no contiene referencias a Firebase, FCM ni tokens push.
- `private.paired_devices` no tiene columna de token push. En el esquema privado revisado no existe una tabla de tokens/notificaciones; las tablas relacionadas con dispositivos son pairing, dispositivos emparejados, nonces, órdenes y límites de enrolamiento.
- La función `ia-device-auth` inspeccionada no contiene referencias a Firebase/FCM ni a tokens push.

Por lo tanto, la integración necesita cambios coordinados de cliente Android y backend, además de una migración nueva y revisada para almacenar tokens. No se debe reutilizar `device_label`, `last_seen_at` ni otra columna con un significado distinto para esconder el token. Tampoco se debe crear una tabla o migración directamente en producción mientras el historial de migraciones siga sin reconciliarse.

## Secuencia de implementación obligatoria

1. **Cliente, sin credenciales inventadas:** preparar dependencias/versiones fijadas, manifiesto y pruebas usando la configuración Firebase real cuando esté disponible. El identificador de paquete debe coincidir exactamente con `com.iapersonal.propia`.
2. **Contrato backend revisable:** definir registro, renovación y revocación del token, vinculado al dispositivo autenticado por ECDSA. El token FCM se trata como dato de direccionamiento, nunca como secreto de autorización.
3. **Persistencia aislada:** diseñar una tabla privada de tokens con propietario/dispositivo, token, timestamps, estado y restricciones de unicidad; RLS y privilegios mínimos. La escritura debe ocurrir solo mediante la ruta autenticada del dispositivo, no desde el cliente usando la clave publicable directamente.
4. **Emisor server-side:** enviar mensajes mínimos desde un entorno backend con credenciales Firebase secretas. Nunca incluir credenciales administrativas en APK, repositorio ni `google-services.json`.
5. **Recepción y consulta:** FCM despierta el procesamiento breve; WorkManager agenda una consulta HTTPS firmada al endpoint existente. El servidor sigue siendo la autoridad y la política local sigue siendo el último control.
6. **Pruebas integrales y despliegue separado:** validar primero en un proyecto/entorno de pruebas y en un dispositivo físico. Solo después de revisar migraciones, permisos, costos y resultados se considerará producción.

**Bloqueo actual:** no hay configuración Firebase cliente ni credenciales server-side configuradas, y no existe persistencia/registro de tokens. Hasta resolverlo no se agregan dependencias FCM al APK, no se despliega código backend y no se habilita ejecución automática.


## Verificación adicional de configuración Android (2026-12-23)

Se revisó la rama de trabajo Android `android-policy-command-gate`:

- `applicationId` y `namespace`: `com.iapersonal.propia`.
- `minSdk = 26`, `targetSdk = 35`, `compileSdk = 35`.
- Plugins Gradle actuales: Android application y Kotlin Android; no está aplicado Google Services.
- Dependencias actuales: únicamente las tres dependencias de pruebas instrumentadas; no están Firebase Messaging ni WorkManager.
- El manifiesto declara únicamente permiso `INTERNET`, la actividad principal y consultas de paquetes WhatsApp/Chrome. No declara servicio FCM, permisos de notificaciones ni servicio en primer plano.
- La búsqueda de código del repositorio no encontró `google-services.json`, `FirebaseMessagingService` ni referencias de Firebase.

El identificador Android exacto que se deberá registrar en Firebase es `com.iapersonal.propia`. No se debe crear un archivo de configuración manual ni sustituirlo por un archivo de ejemplo: debe provenir del proyecto Firebase real y corresponder a ese identificador.

**Decisión:** no agregar todavía plugins ni dependencias. Primero debe resolverse la reconciliación de migraciones pendiente en PR #4 y confirmarse el proyecto Firebase real. Después se podrá crear una rama de implementación basada en la línea Android integrada, con dependencias fijadas y CI instrumentado.
