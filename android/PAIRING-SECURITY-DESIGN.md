# Emparejamiento seguro del teléfono — diseño técnico

Fecha inicial: 2026-12-17
Estado actualizado al 2026-12-21: backend y cliente Android implementados y desplegados/compilados; pendiente de prueba funcional de extremo a extremo con un teléfono real.

## Objetivo

Vincular la aplicación Android nativa IA Personal con la cuenta autenticada de IA Personal Propia, de modo que el propietario pueda autorizar órdenes desde su asistente sin compartir contraseñas, códigos OTP, claves privadas ni autenticación biométrica.

Este módulo forma parte de IA Personal Propia. No es un proyecto separado.

## Principios obligatorios

- El usuario inicia sesión en la aplicación web mediante el flujo normal de Supabase Auth. La aplicación Android no solicita ni recibe la contraseña de Supabase.
- El cliente web solo usa la clave publicable. Nunca se distribuyen la clave service-role, la clave de Groq ni secretos de Edge Functions.
- El emparejamiento requiere una aprobación explícita desde una sesión web autenticada y un código de un solo uso, de corta duración.
- El dispositivo genera su propio par de claves ECDSA P-256 dentro de Android Keystore. La clave privada no sale del dispositivo ni se exporta.
- El backend guarda únicamente la clave pública, el propietario, el estado y metadatos mínimos del dispositivo.
- Cada orden remota debe estar autenticada criptográficamente, tener protección contra repetición y quedar registrada.
- Revocar un dispositivo debe invalidarlo inmediatamente en el backend.
- No se capturan, almacenan ni transmiten huella, rostro, PIN, patrón, contraseña ni códigos OTP.
- Las acciones externas o sensibles requieren confirmación explícita en el teléfono o en la interfaz autenticada del propietario.
- La app Android no ejecuta intents arbitrarios. Solo acciones permitidas mediante una lista explícita.

## Flujo de emparejamiento

1. El propietario abre IA Personal Propia en el navegador y ya tiene una sesión autenticada.
2. La interfaz solicita al backend una sesión de emparejamiento. El backend genera un código aleatorio de alta entropía, guarda solo su hash, lo vincula al usuario autenticado y le asigna vencimiento breve (objetivo: 5 minutos).
3. Android genera una clave ECDSA P-256 en Android Keystore y muestra una pantalla para introducir el código.
4. Android envía el código y la clave pública al endpoint de emparejamiento por HTTPS.
5. El backend valida el hash, el vencimiento y el estado no utilizado; consume el código atómicamente y crea el dispositivo asociado al propietario. No se debe afirmar que existe un límite de intentos o de frecuencia en el endpoint público de inscripción: ese control queda pendiente de implementar y verificar.
6. Android recibe solo el identificador público del dispositivo y la confirmación de emparejamiento. La clave privada permanece en Android Keystore.
7. La web muestra el nuevo dispositivo y permite revocarlo.

El código de emparejamiento no es una contraseña permanente ni se reutiliza para firmar órdenes.

## Autenticación de órdenes posteriores

- Cada solicitud incluye device_id, marca temporal, identificador aleatorio de solicitud, método/ruta y hash del cuerpo.
- Android firma el mensaje canónico con ECDSA P-256/SHA-256 usando la clave privada del Keystore.
- Un endpoint específico de dispositivos verifica la firma con la clave pública registrada, comprueba que el dispositivo siga activo, valida la ventana temporal y rechaza identificadores de solicitud ya usados.
- La verificación de firma debe ocurrir en el backend antes de interpretar o ejecutar cualquier orden.
- El endpoint de dispositivos no debe confiar en un owner_id enviado por Android; obtiene el propietario exclusivamente del registro de dispositivo verificado.
- Las solicitudes firmadas no sustituyen las reglas de autorización por acción. Cada acción se valida contra el propietario, permisos concedidos, límites y política de confirmación.

## Separación de endpoints y secretos

- Mantener ia-personal-api con verify_jwt=true para el uso normal autenticado desde la web.
- El endpoint separado `ia-device-auth` ya está desplegado con `verify_jwt=false`; cada ruta operativa exige firma ECDSA válida, dispositivo activo, timestamp vigente y nonce único. El endpoint público de inscripción `ia-device-enroll` también usa `verify_jwt=false`, pero solo acepta un código de un solo uso y una clave pública; el límite de frecuencia por IP ya está implementado; las defensas contra automatización distribuida siguen siendo una mejora futura.
- El secreto service-role, si se necesita para operaciones internas, permanece únicamente en secretos de Edge Functions. Nunca se incorpora al APK, a index.html, a GitHub ni a logs.
- No aceptar enlaces profundos con órdenes, tokens persistentes en URLs ni comandos externos sin autenticación.

## Datos que habrá que persistir

En el esquema privado de Supabase, sin exposición directa por Data API:
- device_pairing_sessions: propietario, hash del código, vencimiento, fecha de consumo. No hay contador de intentos en el esquema actual.
- paired_devices: propietario, identificador, clave pública, nombre descriptivo, versión de app, fecha de alta, último uso, revocación y estado.
- device_request_nonces o tabla equivalente: identificador de solicitud único, dispositivo, vencimiento y fecha de consumo para impedir repetición.

Las tablas tendrán RLS de defensa en profundidad, índices únicos para códigos/solicitudes consumidos y acceso de cliente restringido. Las operaciones de emisión, consumo, firma y revocación se implementarán mediante funciones autenticadas o Edge Functions con validaciones explícitas. No se crearán funciones SECURITY DEFINER sin necesidad demostrada y revisión de permisos.

## Permisos Android

La versión base no necesita permisos de contactos, SMS, micrófono, archivos generales, administración del dispositivo ni Accessibility. Se evaluará cada permiso por separado cuando una función concreta lo requiera. No habilitar Accessibility en esta etapa.

## Fases de implementación

1. Completar revisión de amenazas y contratos de API.
2. Crear tablas privadas, índices, políticas y funciones atómicas de emparejamiento/revocación.
3. Implementar emisión de código desde la web autenticada.
4. Implementar generación/almacenamiento de claves en Android Keystore y pantalla para introducir el código.
5. Implementar el endpoint de intercambio con consumo atómico y límite de frecuencia por IP (completado); evaluar defensas adicionales contra automatización distribuida.
6. Implementar firma de solicitudes, protección contra repetición y revocación (completado en código y backend).
7. Probar con un dispositivo real y una sesión autenticada, sin compartir credenciales (pendiente).
8. Mantener las órdenes remotas de bajo riesgo con confirmación local; ampliar capacidades solo después de pruebas y revisión específicas.


## Implementación de base de datos — 2026-12-17

Estado: estructura aplicada y verificada en Supabase. Los endpoints y el cliente están implementados; el emparejamiento real todavía no fue probado.

Migraciones aplicadas y guardadas en `supabase/migrations/` de la rama `main`:
- `20261217093829_add_secure_device_pairing_tables.sql`
- `20261217093912_support_android_spki_and_atomic_pairing.sql`

Tablas privadas:
- `private.device_pairing_sessions`: guarda el hash SHA-256 del código, propietario, vencimiento y consumo; nunca el código en claro.
- `private.paired_devices`: guarda la clave pública ECDSA P-256 en formato DER SubjectPublicKeyInfo (SPKI), su huella SHA-256, etiqueta y estado.
- `private.device_request_nonces`: guarda hashes de nonces únicos por dispositivo.

Las tres tablas tienen RLS habilitado. `anon` y `authenticated` no tienen permisos directos; `service_role` es el único rol con acceso de backend. Las funciones `public.ia_personal_consume_device_pairing`, `public.ia_personal_create_device_pairing_session`, `public.ia_personal_list_paired_devices` y `public.ia_personal_revoke_paired_device` son `SECURITY INVOKER`, tienen `search_path = ''`, y su ejecución está revocada a `PUBLIC`, `anon` y `authenticated`; solo `service_role` puede ejecutarlas. El consumo del desafío y el alta del dispositivo ocurren en una transacción, evitando que dos solicitudes utilicen el mismo código. La Edge Function administrativa v2 opera mediante estas RPC y no consulta directamente el esquema privado.

La clave pública se almacena como SPKI porque Android `PublicKey.encoded` produce esa representación DER; la restricción de base acepta 80–200 bytes y la huella se calcula sobre esos mismos bytes. La clave privada sigue en Android Keystore.

Verificación de base de datos:
- Las tres tablas muestran RLS activado.
- SELECT directo está denegado a `anon` y `authenticated`; permitido a `service_role`.
- La función de consumo no es SECURITY DEFINER; ejecución denegada a `anon` y `authenticated`, permitida a `service_role`.
- El proyecto sigue mostrando dos avisos de seguridad preexistentes no causados por esta etapa: protección de contraseñas filtradas desactivada y extensión `pg_net` en `public`.

## Contrato de endpoints — desplegado, pendiente de prueba funcional

Mantener separadas las rutas administrativas autenticadas y el intercambio inicial del teléfono:

1. `ia-device-pairing-admin` v2 (`verify_jwt=true`): desplegada. Verifica sesión Supabase del propietario; emite código aleatorio de 32 bytes con vencimiento de 5 minutos, almacena solo SHA-256, lista dispositivos y revoca por `device_id + owner_id`. Devuelve el código en claro una sola vez al navegador autorizado.
2. `ia-device-enroll` v1 (`verify_jwt=false`): desplegada. Endpoint público mínimo para el primer vínculo. Acepta solo código, clave pública SPKI y etiqueta; valida tamaño y formato, calcula hashes y llama a `ia_personal_consume_device_pairing` con cliente de backend. No acepta ni confía en `owner_id`; responde solo con `device_id`, nunca con el identificador del propietario.
3. Los endpoints de órdenes firmadas ya están implementados: `ia-device-auth` v5 verifica firma, vigencia, dispositivo activo y nonce antes de aceptar verificación, consulta manual o actualización de estado. El flujo de órdenes sigue pendiente de prueba funcional con un dispositivo real.

El código de 32 bytes tiene alta entropía y dura solo 5 minutos. Las dos funciones están desplegadas, pero todavía no se probó una emisión real con sesión autenticada ni un intercambio desde Android; no se emitieron códigos ni se vinculó ningún dispositivo. El endpoint de inscripción limita el tamaño del cuerpo, responde con errores genéricos, no registra códigos ni claves y aplica 10 solicitudes por IP cada 10 minutos. La ausencia de JWT en ese endpoint se compensa con el desafío de un solo uso, el consumo atómico y el límite de frecuencia; no habilita órdenes remotas. El límite por IP no sustituye defensas contra automatización distribuida.


## Cliente Android — implementación inicial

Se incorporó a `MainActivity.kt`:
- Generación de clave ECDSA P-256 con alias local `ia_personal_device_signing_v1` en Android Keystore.
- La clave privada no se exporta ni se envía; el cliente transmite solo `PublicKey.encoded` (SPKI).
- Pantalla para pegar el código temporal generado por la web.
- Intercambio HTTPS con `ia-device-enroll`, incluyendo únicamente la clave publicable del proyecto y el cuerpo de inscripción.
- Almacena localmente el `device_id` devuelto; nunca guarda el código de emparejamiento.
- No exige autenticación biométrica ni permisos de Accessibility. Se añadió solo el permiso normal `INTERNET`, con tráfico HTTP sin cifrar deshabilitado.
- No interpreta comandos remotos ni ejecuta órdenes recibidas.

La web tiene una pantalla Teléfono para emitir el código, copiarlo, listar dispositivos y revocar un dispositivo. El código se muestra solo en la sesión actual del navegador.

Estado de validación: el primer build detectó una propiedad Kotlin incorrecta (`singleLine`); se corrigió a `isSingleLine` en el commit `aeaed5981c9e9493e256dc524a03c6425c4e689e`. La compilación del commit `4badf63cdd9555c7b2ff01634736a21df91ecc20` terminó en success (run `50023490729`). Artefacto `ia-personal-android-debug`, ID `17100359976`, SHA-256 `770bf8f158b46d723a586fcacc95f85c5eecc3d656858ce10554e87200352b22`, con vencimiento 24-12-2026. La pantalla web superó validación JavaScript, build y deploy de Pages (run `50023382530`). Todavía no se instaló ni probó en el Motorola y no se ha realizado un emparejamiento real.

## Estado verificado al iniciar este diseño

- Rama Android aislada: android-companion-foundation.
- App Android base compilada correctamente en GitHub Actions después de retirar el manejador de órdenes no autenticadas.
- La app todavía solo ejecuta acciones manuales locales; no está vinculada a Supabase, no recibe órdenes remotas y no se ha instalado ni probado en el Motorola.
- La aplicación web principal continúa en main; esta especificación se mantiene en la rama Android hasta que se integre conscientemente.
- No activar cron ni facturación como parte de este trabajo.

## Revocación de órdenes pendientes — 2026-12-17

La migración `20261217110000_cancel_pending_device_commands_on_revoke.sql` actualizó `ia_personal_revoke_paired_device`: al revocar, cancela las órdenes `queued`, `awaiting_confirmation` y `approved`, elimina sus leases y registra `device_revoked`. No altera órdenes `executing`, porque no es posible garantizar que una acción ya iniciada se detenga. Se verificaron el estado permitido `cancelled` y los permisos de la RPC: SECURITY INVOKER, search_path vacío, ejecución solo para service_role.

La migración se aplicó en Supabase y se guardó en la rama `main`. No se crearon filas de prueba ni se emitieron códigos o comandos reales.


### Protección antiabuso del vínculo — 2026-12-17

`ia-device-enroll` v3 aplica un límite atómico de 10 solicitudes por IP cada 10 minutos usando `cf-connecting-ip`, HMAC-SHA-256 y una RPC privada accesible solo por `service_role`. Si no llega el encabezado confiable, el endpoint falla cerrado. No se confía en `X-Forwarded-For` del cliente. El límite es una capa adicional, no una protección completa contra redes distribuidas.

## Verificación de versiones y protección de inscripción — 2026-12-21

- Endpoint público de inscripción activo: `ia-device-enroll` v4. Requiere `cf-connecting-ip` del ingreso alojado y falla cerrado si falta.
- La IP no se almacena directamente: se calcula HMAC-SHA-256 usando el secreto de backend. La RPC privada `ia_personal_check_device_enroll_rate_limit` limita a 10 solicitudes por origen derivado en 10 minutos; al exceder responde 429 con `Retry-After`.
- La tabla `private.device_enroll_rate_limits` tiene RLS y no concede acceso a `anon` ni `authenticated`; la RPC solo concede ejecución a `service_role`.
- Autenticación de solicitudes firmadas activa: `ia-device-auth` v6. Administración de emparejamiento: `ia-device-pairing-admin` v2. Administración de órdenes: `ia-device-command-admin` v4.
- La web activa incluye generación de código de 5 minutos, copia, lista y revocación de dispositivos y controles para crear órdenes de prueba.
- No se realizó una solicitud real de inscripción ni se consumió código durante esta auditoría. La prueba de extremo a extremo en el Motorola continúa pendiente.
