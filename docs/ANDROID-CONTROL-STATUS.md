# Control del teléfono — estado y siguiente etapa

Actualizado: 2026-12-17

## Estado confirmado

- El control del teléfono es un módulo de IA Personal Propia, no un producto separado.
- Existe una app Android nativa inicial en la rama android-companion-foundation.
- La app base compila correctamente en GitHub Actions.
- La app Android permite acciones manuales locales predefinidas: abrir WhatsApp, Chrome, cámara, Bluetooth, ajustes y alarmas.
- La app ya puede enviar el código temporal y la clave pública del teléfono a `ia-device-enroll` por HTTPS. El vínculo todavía no fue probado de extremo a extremo ni en el Motorola Edge 60 Fusion.
- La app ahora incorpora consulta manual de órdenes y un diálogo de confirmación local; la compilación de esta nueva versión está en curso y todavía no se instaló ni probó físicamente en el Motorola.
- Se retiró el mecanismo anterior de órdenes por enlaces profundos sin autenticación.
- La app no solicita permisos de accesibilidad, contactos, SMS, administración del dispositivo ni permisos amplios de archivos.

## Emparejamiento seguro

Se documentó el diseño técnico en la rama android-companion-foundation, archivo android/PAIRING-SECURITY-DESIGN.md.

El diseño requiere:
- Sesión normal de Supabase Auth en la web para que el propietario autorice el vínculo.
- Código de emparejamiento aleatorio de un solo uso, con hash en backend, vencimiento breve y consumo atómico.
- Clave ECDSA P-256 generada y protegida por Android Keystore; la clave privada nunca se exporta.
- Clave pública registrada en el backend y asociada al propietario.
- Firma criptográfica de cada orden, protección contra repetición, auditoría y revocación inmediata.
- Ninguna contraseña, OTP, PIN, patrón, huella o rostro compartido con la IA.
- Ninguna clave service-role, Groq o secreto de backend dentro del APK o del frontend.

## Base de datos — 2026-12-17

Se aplicaron siete migraciones aditivas al proyecto Supabase:
- `20261217093829_add_secure_device_pairing_tables`
- `20261217093912_support_android_spki_and_atomic_pairing`
- `20261217094349_add_private_device_admin_rpcs`
- `20261217095039_add_device_nonce_registration_rpc`
- `20261217095224_add_device_verification_key_rpc`
- `20261217095946_add_private_android_command_queue`
- `20261217100003_harden_device_command_payload_validation`
- `20261217100343_fix_jsonb_command_payload_key_count`
- `20261217100555_recover_unexecuted_approved_device_commands`

Tablas privadas:
- `private.device_pairing_sessions`: desafíos temporales; guarda solo hash SHA-256 del código, vencimiento y marca de consumo.
- `private.paired_devices`: clave pública ECDSA P-256 en formato SPKI, huella SHA-256, etiqueta, estado y revocación.
- `private.device_request_nonces`: hashes de nonces únicos asociados al dispositivo para bloquear repeticiones.

Seguridad verificada:
- Las tres tablas tienen RLS activado.
- `anon` y `authenticated` no tienen permisos directos sobre estas tablas.
- Las RPC `ia_personal_consume_device_pairing`, `ia_personal_create_device_pairing_session`, `ia_personal_list_paired_devices` y `ia_personal_revoke_paired_device` son `SECURITY INVOKER`, usan `search_path = ''` y solo pueden ejecutarse por `service_role`. La consulta de privilegios confirmó `anon_execute=false`, `authenticated_execute=false`, `service_role_execute=true` y `security_definer=false` para las cuatro.
- No se crearon funciones `SECURITY DEFINER`.
- La inscripción consume el desafío y registra la clave pública en una sola transacción.

Supabase Security Advisor muestra un aviso informativo de RLS activado sin políticas en las tablas privadas: es intencional, porque el acceso directo está revocado para `anon` y `authenticated` y solo se opera mediante RPC/Edge Functions internas. También mantiene avisos del proyecto sobre protección contra contraseñas filtradas desactivada y `pg_net` en `public`; no se modificaron.


- Se añadió `public.ia_personal_register_device_nonce`: inserta el nonce de forma atómica, rechaza repeticiones, exige que el dispositivo siga activo y actualiza `last_seen_at`.
- La consulta de privilegios confirmó para esta RPC: `security_definer=false`, `anon_execute=false`, `authenticated_execute=false`, `service_role_execute=true`.
- La Edge Function `ia-device-auth` verifica primero la firma ECDSA y solo entonces llama a esta RPC. La RPC por sí sola no autentica una firma y no está expuesta a usuarios normales.
- La RPC `ia_personal_get_device_verification_key` entrega la clave pública solo a `service_role`; permite verificar firmas sin exponer la tabla privada.

## Edge Functions de emparejamiento — 2026-12-17

Se desplegaron y versionaron dos funciones independientes:
- `ia-device-pairing-admin` v2, `verify_jwt=true`: valida la sesión del propietario; usa RPC `SECURITY INVOKER` con permisos solo de `service_role` para emitir un código aleatorio de 32 bytes con vencimiento de 5 minutos, listar hasta 50 dispositivos y revocar un dispositivo propio. El código se devuelve una sola vez y en la base solo queda su hash.
- `ia-device-enroll` v1, `verify_jwt=false`: endpoint público mínimo para el primer vínculo; valida tamaño/formato del código y la clave SPKI P-256, calcula hashes y llama a la operación SQL atómica. No acepta owner_id y devuelve solo el identificador del dispositivo.
- Los secretos de backend se leen desde variables de entorno de Edge Functions; no están en GitHub, frontend ni APK.
- No se emitió ningún código ni se registró un teléfono real todavía. El emparejamiento, la autenticación firmada y la cola de órdenes están desplegados; el flujo completo sigue pendiente de una prueba con un teléfono emparejado.


## Interfaz web y app Android — 2026-12-17

- La web ahora tiene una sección **Teléfono** para generar un código de emparejamiento de un solo uso, copiarlo, consultar dispositivos y revocar uno propio.
- El código solo se muestra en la sesión actual, vence a los 5 minutos y no se guarda en el navegador.
- Se añadió la migración `20261217094349_add_private_device_admin_rpcs.sql`; la Edge Function ya no consulta directamente tablas del esquema privado.
- La app Android ahora genera una clave ECDSA P-256 en Android Keystore, conserva la clave privada allí y envía solo la clave pública SPKI al endpoint de inscripción por HTTPS.
- Se añadió únicamente el permiso normal de Internet; no se añadieron permisos de contactos, SMS, accesibilidad, micrófono ni administración del dispositivo.
- El código se pega manualmente en la app Android. No se implementó lectura QR.
- Se añadió la cabecera `apikey` publicable también al endpoint de inscripción Android, igual que en la verificación de identidad. La clave coincide con la de la web y no es un secreto.
- La compilación APK más reciente confirmada está documentada en la sección Validación Android.


## Validación Android — 2026-12-17

- La compilación Android más reciente del commit `540411472108b3adae60fb4e5f3db1f1434a491a` terminó en **success** (run `50025498933`).
- Nueva compilación tras añadir `apikey` publicable también al emparejamiento: run `50025749340`, commit `afe67487e7925ad272d04bf90adb61d5d7521fda`, terminó en **success**.
- Artefacto actualizado: `ia-personal-android-debug`, ID `17101962574`, SHA-256 `64877d10f685b9b7c9098888c68ddf334e04326c41a859d1caa203926a4a6535`, vence el 24-12-2026.
- Artefacto generado: `ia-personal-android-debug`, ID `17102197942`, SHA-256 `c120c3c9d895f4ed4a4bf2fdd3b1241e1f6fa0e4060992323d359e16dbd73928`.
- El artefacto vence el 24-12-2026. Es una compilación de prueba; no está instalada ni probada en el Motorola.
- La compilación anterior había fallado por una propiedad Kotlin mal nombrada; se corrigió y la nueva compilación terminó correctamente.
- La pantalla web superó validación JavaScript, build y deploy de GitHub Pages en el run `50023382530`.


## Protocolo de solicitudes firmadas — diseño y helper Android

- Contrato documentado en `android/DEVICE-REQUEST-PROTOCOL.md` (rama `android-companion-foundation`).
- Define ECDSA P-256/SHA-256, canonicalización exacta, timestamp, nonce aleatorio, verificación del dispositivo activo y rechazo de repeticiones.
- Se añadió `DeviceRequestSigner.kt`: obtiene la clave privada no exportable de Android Keystore, firma una solicitud canonicalizada y convierte la firma DER a formato raw de 64 bytes para Web Crypto.
- `ia-device-auth` v3, `verify_jwt=false`: endpoint con autenticación criptográfica propia; valida UUID, timestamp de ±60 segundos, nonce de 32 bytes, firma ECDSA P-256, clave de dispositivo activo y registra el nonce solo después de verificar la firma. Limita el cuerpo a 8 KB incluso sin `Content-Length` y responde correctamente al preflight CORS. No devuelve propietario ni permite acciones.
- La app Android incorpora el botón «Verificar identidad del teléfono» que firma un POST vacío a `/verify`, envía la clave publicable de Supabase y muestra el resultado. No ejecuta órdenes remotas.
- El commit más reciente añade también la cabecera publicable `apikey` a la solicitud firmada de verificación. La verificación criptográfica real requiere emparejar e instalar la app en el Motorola.


## Cola privada de órdenes Android — 2026-12-17

Se creó `private.device_commands` y tres RPC internas:
- `ia_personal_enqueue_device_command`: encola una orden para un dispositivo activo del propietario, con clave idempotente y vencimiento máximo de 5 minutos.
- `ia_personal_claim_device_command`: toma una orden atómicamente con `FOR UPDATE SKIP LOCKED`, asigna un lease temporal y la entrega en estado `awaiting_confirmation`. Si una orden fue aprobada pero no llegó al estado `executing` y vence el lease, vuelve a pedir confirmación; nunca reintenta automáticamente una orden que ya entró en ejecución.
- `ia_personal_set_device_command_state`: exige el lease vigente y permite solo las transiciones `awaiting_confirmation → approved/rejected → executing → completed/failed`.

Lista inicial permitida:
- Abrir WhatsApp o Chrome.
- Abrir cámara.
- Abrir ajustes generales o Bluetooth.
- Abrir lista de alarmas.

No acepta comandos arbitrarios, shell, código, URL ni intents libres. Toda orden requiere confirmación local en el teléfono. Los comandos vencen rápidamente, usan clave idempotente y el dispositivo debe seguir activo.

Verificación:
- La tabla tiene RLS y 11/11 restricciones validadas; no concede acceso directo a `anon` ni `authenticated`.
- La RPC de reclamo fue reforzada para recuperar aprobaciones sin ejecución, manteniendo `SECURITY INVOKER` y ejecución exclusiva de `service_role`.
- Las tres RPC son `SECURITY INVOKER`, `search_path = ''`; los privilegios verificados son `anon_execute=false`, `authenticated_execute=false`, `service_role_execute=true`.
- La validación de payload exige campos obligatorios y rechaza paquetes o pantallas fuera de la lista permitida. Se corrigió el conteo de claves JSONB con `jsonb_object_keys` y se probaron ambos caminos: payload incompleto rechazado y payload permitido avanzando hasta la validación de propiedad del dispositivo.
- La cola ya está conectada a `ia-device-auth` y a la interfaz Android. El sondeo es manual y cada orden exige confirmación local. No se han creado órdenes reales ni se ha probado el flujo con un dispositivo emparejado.


## API firmada y confirmación local — 2026-12-17

- `ia-device-auth` v5, `verify_jwt=false`: además de `/verify`, admite `/commands/next` y `/commands/{id}/state`. Todas las rutas requieren firma ECDSA válida, dispositivo activo, timestamp dentro de 60 segundos y nonce no repetido. El cuerpo JSON de los cambios de estado también queda cubierto por la firma.
- `/commands/next` reclama una orden mediante RPC atómica y devuelve solo una orden con lease vigente.
- `/commands/{id}/state` aplica la máquina de estados en el servidor; no permite saltar de espera de confirmación a ejecución.
- `ia-device-command-admin` v2, `verify_jwt=true`: acepta una solicitud de orden solo con JWT de usuario validado por Supabase Auth y limita el cuerpo a 2 KB mediante lectura acotada. El propietario se obtiene de la sesión, nunca de un `owner_id` enviado por el navegador.
- La app Android añade «Buscar órdenes pendientes». El usuario debe tocar el botón; no hay servicio en segundo plano. Si existe una orden, aparece un diálogo con la acción exacta y botones «Autorizar» o «Rechazar».
- Antes de abrir una pantalla, Android vuelve a validar el tipo y el payload contra su propia lista permitida. Registra autorización, inicio y resultado mediante nuevas solicitudes firmadas.
- La ejecución solo abre actividades explícitas enumeradas; no envía mensajes, no compra, no paga, no borra archivos y no automatiza autenticaciones.
- La compilación Android de la interfaz de consulta y confirmación terminó en **success** (run `50026852169`, commit `cdee8b88eeb8f1f32892bed14241eab0edf07f79`). Artefacto `ia-personal-android-debug`, ID `17102409619`, SHA-256 `590313381abe46221001a45877eb223f6a2fe161e9bbd977edf0c07f17f9e998`, vence el 24-12-2026.
- La publicación web de los controles de prueba terminó en **success** (run `50027020467`, commit `6dcc353b5422778c5f05f1b82fe63d77ccdc8d7d`).


## Órdenes desde el chat de IA Personal — 2026-12-17

- `ia-personal-api` v21 ofrece la herramienta `queue_phone_command` únicamente cuando el último mensaje contiene una orden directa y un destino permitido (WhatsApp, Chrome, cámara, Bluetooth, ajustes o alarmas).
- El servidor vuelve a validar el verbo y el destino en el texto original; no confía solo en los argumentos que propone el modelo.
- La API busca dispositivos del propietario mediante RPC interna. Si no hay ninguno activo, no crea una orden; si hay más de uno activo, pide elegir desde la sección Teléfono.
- Si hay un único dispositivo activo, crea una orden con idempotencia y vencimiento de 2 minutos. El chat informa que quedó pendiente y que todavía requiere confirmación física.
- Frases como «continuá», preguntas o sugerencias no activan la herramienta.
- La herramienta no ejecuta directamente ninguna acción en Android; solo encola. La app debe consultar manualmente y el usuario debe autorizar en el diálogo local.
- La versión 21 está desplegada con `verify_jwt=true`. El código fuente se guardó en GitHub en `supabase/functions/ia-personal-api/index.ts`.

## Próximos pasos

1. Revisión estática de cliente, firma, endpoints, interfaz web, manifiesto, índices y restricciones: completada; las precisiones quedaron documentadas.
2. Evaluar controles antiabuso para el endpoint público de inscripción y una limpieza prudente de sesiones de vínculo antiguas, sin activar cron ni servicios pagos.
3. Si esa revisión no requiere cambios Kotlin, conservar la compilación Android exitosa del commit `5dfd8f7`; si se modifica el cliente, generar y verificar una compilación nueva.
4. Instalar la compilación elegida y probar el primer emparejamiento en el Motorola, sin compartir contraseñas ni códigos de autenticación.
5. Probar verificación de identidad, consulta manual, autorización, rechazo y revocación; mantener el sondeo manual y la confirmación local.

## Límites operativos

No habilitar el trabajador cron, facturación ni servicios pagos como parte de esta etapa. Las órdenes que puedan enviar mensajes, publicar, comprar, pagar, borrar datos o afectar a terceros seguirán requiriendo confirmación explícita.

## Verificación de CI — 2026-12-17

- Android build del commit 46dd2a729f0e8cb4308d713d1b7447c80e2047b4: success.
- Android build de los dos commits previos de endurecimiento: success.
- Android build del commit c6d53401323636d98f9dc9c59ee34d73b7e9d2ef: success (run 50018516932).
- Publicación de GitHub Pages del commit 969ff202f1850f5a540f35a88d1d9a7bc03099c6: success.
- Estos resultados verifican compilación y publicación, no instalación ni prueba física en el teléfono.


## Revocación y cancelación de órdenes pendientes — 2026-12-17

Se aplicó y verificó la migración `20261217110000_cancel_pending_device_commands_on_revoke.sql`. Al revocar un dispositivo, la RPC `ia_personal_revoke_paired_device` ahora cancela atómicamente sus órdenes en estado `queued`, `awaiting_confirmation` o `approved`, limpia los leases y registra `device_revoked`. No modifica órdenes `executing`, porque una acción ya iniciada no debe marcarse falsamente como cancelada.

Verificación posterior:
- El estado `cancelled` está permitido por la restricción de la cola.
- La RPC continúa como `SECURITY INVOKER`, con `search_path = ''`.
- Ejecución: `anon=false`, `authenticated=false`, `service_role=true`.
- La migración también quedó guardada en GitHub `main`.
- No se generaron dispositivos, códigos de vínculo ni órdenes de prueba.


## Última compilación Android disponible — 2026-12-17

- Run de GitHub Actions: `50028007798`, commit `5dfd8f7df6ca050f9aad7d7d73db20c3593fa61f`, resultado **success**.
- Artefacto: `ia-personal-android-debug`, ID `17103381305`, SHA-256 `c5a674a5c5152bf762eec9dca2a93ec4e347eb20bd542ad1ca6075b3768cc215`, vence el 24-12-2026.
- Incluye la app Android con consulta manual y confirmación local. Aún no se instaló ni probó en el Motorola; no instalar hasta terminar la revisión y generar la compilación final.


## Emisión de códigos de vínculo simultáneos — 2026-12-17

Se detectó y corrigió una condición de carrera: dos solicitudes simultáneas para generar códigos de vínculo de la misma cuenta podían insertar dos sesiones pendientes. La migración `20261217113000_serialize_device_pairing_sessions_per_owner.sql` incorpora un bloqueo transaccional por propietario antes de eliminar la sesión anterior e insertar la nueva.

Verificación en Supabase:
- La función quedó actualizada con `SECURITY INVOKER` y `search_path = ''`.
- Ejecución: `anon=false`, `authenticated=false`, `service_role=true`.
- Se mantiene la validación de hash de 32 bytes y vencimiento máximo de seis minutos (la interfaz emite códigos de cinco minutos).
- La migración también quedó guardada en GitHub `main`.
- No se emitieron códigos reales ni se crearon dispositivos de prueba.


## Revisión estática adicional — 2026-12-17

Se revisaron nuevamente el cliente Android, el firmador ECDSA, las Edge Functions de inscripción, administración y autenticación, el manifiesto Android y los índices/restricciones de las tablas privadas.

Hallazgos confirmados:
- Android limita las órdenes remotas a cuatro tipos enumerados y vuelve a validar cada payload antes de mostrar la confirmación. La apertura se realiza solo después de registrar los estados `approved` y `executing` en el servidor.
- El manifiesto solo declara `INTERNET`, desactiva las copias de seguridad de la app y bloquea tráfico HTTP sin cifrar. No solicita Accessibility, SMS, contactos, micrófono ni administración del dispositivo.
- El endpoint administrativo valida el JWT con Supabase Auth, deriva el propietario del token y devuelve el código solo a esa sesión. Las respuestas de las funciones administrativas y de autenticación incluyen `Cache-Control: no-store`.
- El endpoint público de inscripción limita el cuerpo, valida el formato y la curva P-256, y consume el código de forma atómica. No se encontró un límite explícito de frecuencia/antiabuso en ese endpoint; debe evaluarse antes de ampliar su exposición. El código tiene 256 bits de entropía, es de un solo uso y vence a los cinco minutos.
- La RPC de registro de nonce elimina nonces vencidos del dispositivo antes de insertar uno nuevo. La tabla de sesiones de emparejamiento conserva registros consumidos/vencidos hasta que exista una política de limpieza; no se activará cron para resolverlo en esta etapa.
- Los índices y restricciones revisados cubren unicidad de códigos, huellas de dispositivos, nonces e idempotencia de órdenes, además de la búsqueda de órdenes pendientes.

No se ejecutaron códigos de vínculo, no se crearon dispositivos u órdenes de prueba y no se modificaron permisos del teléfono. La revisión estática no sustituye la prueba real de extremo a extremo en el Motorola Edge 60 Fusion.


## Protección del endpoint de inscripción — 2026-12-17

- Se aplicó la migración `20261217150000_add_device_enrollment_rate_limit.sql`.
- La función pública `ia-device-enroll` quedó en versión 3, con `verify_jwt=false` conservado porque el vínculo inicial usa el desafío de un solo uso.
- Antes de procesar el cuerpo, el endpoint exige el encabezado de origen `cf-connecting-ip` del ingreso alojado; no usa `X-Forwarded-For` enviado por el cliente como alternativa. Si el encabezado confiable no está disponible, falla cerrado con HTTP 503.
- El identificador de origen se protege con HMAC-SHA-256 usando el secreto de servicio como clave; la base guarda solo el HMAC, nunca la IP en claro.
- Límite atómico: 10 solicitudes por IP en una ventana de 10 minutos. Al excederlo devuelve HTTP 429 y `Retry-After`. Las filas antiguas se limpian oportunistamente después de 30 días.
- La tabla nueva está en el esquema privado, con RLS habilitado y sin acceso SELECT para `anon` ni `authenticated`. La RPC es `SECURITY INVOKER`, usa `search_path = ''` y solo `service_role` puede ejecutarla.
- Al emitir un nuevo código de vínculo, la RPC elimina los registros de sesión anteriores de ese propietario (incluidos consumidos y vencidos), evitando acumularlos sin cron.

Verificación: la función está activa en versión 3; se confirmó RLS, ausencia de SELECT directo para clientes y permisos de ejecución restringidos de la RPC. No se generaron códigos, no se insertaron dispositivos ni se enviaron solicitudes de prueba para no crear datos artificiales. La limitación por IP reduce abuso desde una sola fuente, pero no reemplaza controles contra redes distribuidas o automatización sofisticada; cualquier protección adicional debe evaluarse sin bloquear el uso legítimo.


Prueba controlada de la RPC: dentro de una transacción revertida se simularon 11 solicitudes con un identificador ficticio; las primeras 10 fueron permitidas y la número 11 fue bloqueada con un tiempo de espera positivo. La transacción se revirtió y se comprobó que no quedó ninguna fila de prueba. No se llamó al endpoint público ni se generaron códigos o dispositivos.


## Afinado de índices y asesores — 2026-12-17

Se aplicó y registró la migración `20261217153000_index_device_owner_foreign_keys.sql`, que agrega índices compuestos para las claves foráneas `(device_id, owner_id)` de `private.device_commands` y `private.device_request_nonces`. La revisión posterior de asesores dejó de señalar esas dos claves foráneas como no indexadas (los hallazgos generales restantes corresponden a otras tablas del proyecto). No se eliminaron índices existentes.

Los avisos de seguridad restantes siguen siendo los ya conocidos: RLS sin políticas en tablas privadas (modelo de denegación por defecto intencional), `pg_net` instalado en `public` y protección de contraseñas filtradas desactivada. No se modificaron porque requieren análisis separado y no son necesarios para el vínculo Android.


## Auditoría del recorrido de órdenes — 2026-12-17

Se revisó el flujo completo disponible en el código fuente y las funciones desplegadas: solicitud desde el chat, validación de intención, creación en cola privada, consulta firmada del Motorola, confirmación local, ejecución mediante Android Intent y registro del resultado.

### Controles verificados
- El chat solo ofrece la herramienta de teléfono si el último mensaje contiene una instrucción directa reconocida y menciona un destino permitido. La validación vuelve a comprobar el texto original antes de encolar.
- La IA no elige un teléfono arbitrariamente: si no hay dispositivo activo, informa que falta vincularlo; si hay más de uno, no encola desde el chat.
- La cola valida propietario, dispositivo activo, tipo y contenido exacto del comando, vencimiento e idempotencia.
- La consulta de órdenes requiere firma del dispositivo, timestamp reciente y nonce único. La reclamación usa bloqueo de fila y SKIP LOCKED.
- Una orden se presenta al usuario en un diálogo local no cancelable. Android vuelve a validar tipo y payload antes de actuar.
- La secuencia del cliente es awaiting_confirmation → approved → executing → completed o failed. La RPC impide saltar directamente de pendiente a completed; solo permite completed desde executing.
- El cliente solo informa completed después de que startActivity() retorna sin excepción. Esto acredita que Android aceptó iniciar la pantalla, no que una acción posterior dentro de WhatsApp, Chrome u otra app se haya completado.
- La revocación cancela las órdenes pendientes y aprobadas, pero no falsea la cancelación de una orden que ya está executing.

### Límites y fallos seguros observados
- Si se pierde la conexión después de que el servidor registra executing, el comando puede quedar en ese estado. No se reintenta automáticamente porque la acción podría haberse iniciado; esto evita duplicar una apertura o declarar un resultado incierto como fallido.
- Si vence el lease antes de ejecutar, una orden pendiente/aprobada puede volver a presentarse y requiere una nueva confirmación. Una confirmación anterior con lease vencido no sirve.
- El estado completed es una declaración firmada del propio dispositivo, no una observación independiente del servidor. El servidor no puede demostrar por sí solo que la pantalla quedó visible.
- El panel web encola órdenes manuales de prueba; el chat automatiza la selección solo cuando existe exactamente un dispositivo activo. Si hay varios, la selección debe hacerse desde el panel.
- La prueba estática no reemplaza una prueba física: aún falta verificar en el Motorola el vínculo, la firma real, la recepción del diálogo, la apertura y el registro de estados.

### Resultado de esta revisión
No se detectó una ruta que permita al chat marcar una orden como ejecutada sin pasar por la confirmación local y el inicio de la actividad en el cliente oficial. No se modificaron datos, funciones, permisos, APK ni órdenes reales durante esta revisión. La siguiente etapa será cerrar la revisión de interfaz/estado visible y, cuando corresponda, hacer una prueba física controlada con el usuario presente.


## Consulta manual del estado de órdenes — 2026-12-17

Se agregó una consulta autenticada para que la interfaz web pueda conocer el estado de una orden ya enviada, sin sondeo automático.

- Nueva RPC `public.ia_personal_get_device_command_status(uuid,uuid)`: devuelve únicamente el estado y los datos de resultado de una orden que pertenezca al propietario autenticado (el endpoint deriva el propietario del JWT). No devuelve payload, lease ni secretos.
- La RPC usa `SECURITY INVOKER`, `search_path = ''`; ejecución denegada a `anon` y `authenticated`, permitida solo a `service_role`.
- Migración aplicada: `20261217170000_add_owner_scoped_device_command_status.sql`, también guardada en GitHub `main`.
- `ia-device-command-admin` versión 4 ACTIVE, `verify_jwt=true`: POST crea órdenes; GET `/commands/{id}` consulta el estado con sesión autenticada. CORS permite GET, POST y OPTIONS.
- La interfaz muestra un botón «Consultar estado» después de encolar. La consulta ocurre únicamente al tocarlo; no hay polling ni tareas en segundo plano.
- Estados traducidos: pendiente, esperando autorización, autorizada, en ejecución, completada, rechazada, fallida, cancelada o vencida. La expiración se presenta como estado efectivo si una orden no terminal ya superó su vencimiento.
- «Completada» se describe con precisión: Android aceptó iniciar la pantalla solicitada; no certifica que una operación interna de esa aplicación haya terminado.

Verificación: permisos de la RPC comprobados (`anon=false`, `authenticated=false`, `service_role=true`), `SECURITY INVOKER` confirmado y `search_path` vacío. No se consultaron órdenes reales ni se generaron órdenes de prueba. La interfaz aún requiere prueba en navegador y Motorola.

### Corrección de interfaz — 2026-12-17

Durante la integración se corrigió también la declaración de `sendDeviceCommand` para que sea `async`, ya que utiliza `await` al recuperar la sesión y enviar la orden. La consulta manual crea el botón de estado solo después de recibir un `command_id` válido. La interfaz no consulta de forma automática; cada actualización depende del toque del usuario. Cambio guardado en `index.html` (commit `08bf52d74a3b1b64df3640456b6ffcd9b2840a14`).

La función administrativa quedó desplegada como versión 4 ACTIVE con `verify_jwt=true`. El despliegue de la función sí fue confirmado; todavía no se ha realizado una prueba desde navegador real ni desde el Motorola.

## Asociación de órdenes del teléfono con conversaciones — 2026-12-17

Se cerró la primera parte de la integración para que el chat pueda consultar el estado de sus propias órdenes sin depender de un identificador que el modelo tenga que inventar o recordar.

- Migración `20261217180000_link_phone_commands_to_conversations`: agrega `conversation_id` nullable a `private.device_commands`, FK a `private.conversations` e índice por propietario, conversación y fecha.
- Nueva RPC `ia_personal_enqueue_device_command_for_conversation`: valida que la conversación y el dispositivo activo pertenezcan al mismo propietario; crea la orden ya asociada a esa conversación. Conserva validación de tipos, payload, vencimiento e idempotencia.
- Nueva RPC `ia_personal_get_latest_device_command_status`: devuelve solo la última orden de esa conversación y propietario, sin aceptar un ID arbitrario del modelo.
- Ambas RPC son `SECURITY INVOKER`, usan `search_path = ''` y solo permiten ejecución a `service_role`.
- `ia-personal-api` versión 22: el chat encola órdenes asociadas a la conversación actual y ofrece la herramienta de consulta solo ante una petición explícita de revisar el estado. La consulta deriva propietario desde el JWT y conversación desde la ruta autenticada.
- No hay polling, consultas automáticas ni tareas en segundo plano. Las órdenes antiguas quedan con `conversation_id` nulo y no se atribuyen retrospectivamente a ninguna conversación.

Verificación pendiente: pruebas funcionales con dos cuentas/conversaciones, confirmación del flujo desde navegador y revisión de publicación de Pages. No se crearon órdenes reales ni se probó el Motorola.

- Corrección de detección en `ia-personal-api` versión 23: «mostrame WhatsApp» ya no activa por error la herramienta de consulta de estado; esta requiere una expresión explícita de consulta/revisión/estado. La herramienta de abrir aplicaciones sigue sujeta a la instrucción directa y a confirmación local.

- Verificación posterior: Edge Function `ia-personal-api` v23 ACTIVE con `verify_jwt=true`; ambas RPC de asociación/consulta permanecen `SECURITY INVOKER`, `search_path='' `, sin ejecución para `anon` ni `authenticated`, y solo para `service_role`.
- Prueba negativa de consulta con propietario/conversación inexistentes: cero resultados. La RPC de encolado rechaza una conversación inexistente/no propia antes de crear una orden. No se insertaron filas de prueba.
- Pruebas de regresión de expresiones: «Mostrame WhatsApp» y «Abrime Chrome» no habilitan consulta de estado; «Consultá el estado de la orden del teléfono» y «Decime cómo va la orden de WhatsApp» sí la habilitan.
- GitHub Pages build y deploy del commit `c8c5735`: ambos jobs completados con éxito (run `50059685268`). La verificación autenticada desde navegador y el recorrido real con el Motorola siguen pendientes.

- Endurecimiento de API v24: la ruta autenticada `GET/POST /conversations/{id}/messages` ahora rechaza explícitamente cualquier método distinto de GET o POST con HTTP 405; antes cualquier método no-GET que llegara a esa ruta podía intentar guardar un mensaje. Despliegue ACTIVE con `verify_jwt=true`; el archivo desplegado coincide exactamente con `supabase/functions/ia-personal-api/index.ts` en `main`. Prueba estática del guard de método confirmada; la prueba real autenticada sigue pendiente.

- API v24: la ruta de mensajes acepta explícitamente GET y POST; cualquier otro método devuelve 405. Despliegue ACTIVE con JWT obligatorio. El archivo activo coincide byte por byte con la fuente de GitHub.
- Optimización de claves foráneas privadas: migraciones `20261217190000_index_private_fk_columns` y `20261217200000_optimize_private_rls_and_fk` agregaron índices de cobertura para las relaciones conversación, órdenes, eventos, memoria y tareas. La verificación de catálogo confirmó que todas las claves foráneas privadas revisadas tienen índice de cobertura.
- Optimización RLS: las tres políticas de `private.memory_proposals` ahora evalúan `(select auth.uid())`, manteniendo el mismo aislamiento por propietario. El asesor de rendimiento dejó de reportar claves foráneas sin índice y las tres advertencias de reevaluación RLS.
- Los avisos de índices sin uso se mantienen como informativos: en una base pequeña y recién creada todavía no hay tráfico suficiente para concluir que deban eliminarse. No se quitó ningún índice.

- Revisión de tablas privadas de control: las cinco tablas sensibles de dispositivos/órdenes mantienen RLS activado y no tienen políticas; los grants inspeccionados muestran acceso de tabla solo para `service_role`, sin grants directos para `anon` ni `authenticated`. El aviso INFO del asesor por RLS sin políticas es intencional: mantiene el bloqueo por defecto.
- Worker: el registro de cron existe pero `active=false`; no ejecuta tareas programadas. La Edge Function del worker figura ACTIVE como endpoint, lo que por sí solo no significa que haya ejecución automática.
- Avisos de seguridad que quedan sin tocar: `pg_net` instalado en `public` y protección de contraseñas filtradas de Auth desactivada. Requieren revisar dependencias/configuración del proyecto antes de cambiarse; no se hizo ningún cambio potencialmente disruptivo.


## Auditoría de superficies públicas y funciones privilegiadas — 2026-12-17

Se revisaron las Edge Functions activas y los permisos de las funciones SQL privilegiadas:

- ia-personal-api y ia-device-command-admin exigen JWT (verify_jwt=true).
- ia-personal-chat también exige JWT, aunque ya no es la ruta principal del chat.
- Las funciones públicas con verify_jwt=false fueron inspeccionadas individualmente: ia-personal-web, ia-personal-app e ia-personal-inicio sirven una interfaz estática o una redirección; ia-personal-worker valida un secreto interno mediante RPC antes de reclamar tareas; ia-device-auth usa autenticación criptográfica del dispositivo; ia-device-enroll conserva el desafío de vínculo de un solo uso y el límite de frecuencia.
- La consulta de funciones SQL SECURITY DEFINER en el esquema public encontró únicamente las tres funciones internas del trabajador (ia_personal_worker_claim_task, ia_personal_worker_finish_step, ia_personal_worker_validate_secret). Las tres tienen search_path='' y ejecución denegada a anon y authenticated, permitida solo a service_role.
- Se revisó la validación de propiedad de mensajes y conversaciones. Las RPC de lectura/escritura derivan el propietario desde auth.uid() y verifican que la conversación pertenezca a esa cuenta. Los mensajes de usuario tienen límite de 12.000 caracteres y los del asistente de 24.000; el historial de conversación devuelve como máximo 300 mensajes.

No se hicieron llamadas a endpoints públicos, no se enviaron órdenes ni se modificaron credenciales o permisos.

Los avisos restantes del asesor de seguridad siguen siendo: pg_net instalado en public y protección de contraseñas filtradas de Auth desactivada. No se cambió ninguno: mover una extensión requiere revisar sus dependencias y la protección de contraseñas modifica el comportamiento del inicio de sesión. Las cinco tablas privadas de dispositivos/órdenes con RLS sin políticas siguen siendo una denegación por defecto intencional.


## Protección de consumo del chat — 2026-12-17

- `ia-personal-api` desplegada en versión 25, con `verify_jwt=true`.
- Antes de llamar al proveedor de IA, la ruta de chat consulta un límite atómico por propietario: máximo 20 respuestas por ventana fija de 60 segundos.
- El límite usa `private.chat_rate_limits`; la tabla tiene RLS habilitado y no concede acceso directo a `anon` ni `authenticated`.
- La RPC `public.ia_personal_check_chat_rate_limit(uuid)` es `SECURITY INVOKER`, `search_path=''` y ejecutable únicamente por `service_role`. La API ya autenticó al usuario y pasa el ID derivado del JWT; el cliente no puede elegir otro propietario.
- Si la protección no responde, la API falla de forma cerrada y no llama al modelo. Si se supera el límite, devuelve HTTP 429 y tiempo de espera.
- Prueba transaccional bajo `service_role`: solicitudes 1–20 permitidas, solicitud 21 bloqueada y tiempo de espera positivo. Se hizo rollback; quedaron cero filas de prueba.
- No se enviaron mensajes reales al modelo ni se generaron consumos de Groq durante la prueba.


## Diferencia detectada entre la PWA privada y el prototipo de GitHub Pages — 2026-12-17

- La función pública `ia-personal-web` continúa en versión 11 y entrega una interfaz anterior, más reducida.
- El archivo `index.html` de GitHub Pages contiene una interfaz posterior con navegación por proyectos, memoria, tareas, voz configurable, resumen de conversación, herramientas de archivos y controles del teléfono.
- Ambas interfaces usan el mismo backend autenticado, pero no son visualmente/funcionalmente equivalentes.
- No se reemplazó todavía la PWA en producción: antes hay que adaptar sus rutas de manifiesto, icono y service worker al alojamiento de Supabase y revisar todos los endpoints usados por la interfaz nueva. No conviene cambiar la aplicación que el usuario ya puede tener instalada sin validar ese empaquetado.
- Próximo paso de desarrollo: preparar y revisar la versión unificada de la PWA privada; luego probar el inicio de sesión y el chat real en navegador. La prueba en Motorola sigue pendiente y requiere que el usuario esté en casa.

## Unificación de la PWA privada — 2026-12-17

- Se reemplazó la interfaz HTML reducida de `ia-personal-web` por la interfaz completa mantenida en `index.html` de GitHub.
- Edge Function `ia-personal-web`: versión 12 ACTIVE; `verify_jwt=false` porque entrega únicamente el shell público de la aplicación. El acceso a datos sigue pasando por Supabase Auth y `ia-personal-api` con JWT validado.
- Se adaptaron manifest, icono y service worker a las rutas de Supabase:
  - `?manifest=1`
  - `?icon=1`
  - `?sw=1`
- El service worker ahora usa caché `ia-personal-shell-v2` y elimina cachés anteriores de la misma familia al activarse.
- La interfaz nueva incluye proyectos, conversaciones, tareas, memorias, resumen de conversación, herramientas de archivos, voz/escritura y controles de vinculación del teléfono.
- Las llamadas de datos apuntan a `ia-personal-api`; administración de dispositivos y emparejamiento siguen en `ia-device-pairing-admin`; órdenes siguen en `ia-device-command-admin`.
- Revisión estática: las rutas de proyectos, tareas, memorias, conversaciones/resumen/chat y administración de dispositivos existen en las funciones activas. No se encontraron referencias restantes a manifest/icon/service worker relativos de GitHub Pages. El contenido de mensajes se inserta como nodos de texto; los únicos `innerHTML` inspeccionados son fragmentos HTML constantes.
- Fuente versionada en `supabase/functions/ia-personal-web/index.ts`; commit `951ebfdbd2224e744b45da9383e3b1830fa97478`.
- Se recuperó la función desplegada y se comparó su fuente byte por byte con el archivo generado: coincidencia exacta.
- No se hizo inicio de sesión, prueba autenticada, ni prueba física en Motorola. La disponibilidad de los recursos HTTP y el comportamiento del navegador aún deben confirmarse desde una sesión real.
- No se modificó la app Android, no se habilitó el worker cron ni se activó ejecución en segundo plano.

### Compatibilidad estática de la interfaz unificada — revisión posterior al despliegue

- Se volvió a recuperar la versión 12 desplegada y se comprobó:
  - registro del service worker mediante `?sw=1`, con alcance autorizado para la ruta privada;
  - manifest e icono servidos mediante `?manifest=1` y `?icon=1`;
  - caché `ia-personal-shell-v2`; sin referencias relativas antiguas a archivos de GitHub Pages;
  - ausencia de la clave `service_role` en el HTML.
- Se cotejaron las llamadas de la interfaz con las rutas de backend:
  - API v25: conversaciones, mensajes, chat, resumen, proyectos, contexto y memoria de proyecto, tareas y estados, memorias y propuestas.
  - Pairing admin v2: creación de sesiones de vínculo, listado y revocación de dispositivos.
  - Command admin v4: envío de órdenes.
- Los nombres de rutas dinámicas se validaron contra las expresiones de enrutamiento del servidor, no solo por coincidencia literal.
- Límite de esta revisión: no se pudo ejecutar una navegación HTTP verificable contra la URL pública desde las herramientas disponibles en esta sesión. Los logs consultados muestran accesos anteriores a la versión 11, no una prueba de navegador de la versión 12. Por eso no se declara comprobado el renderizado, la carga de módulos externos, el manifest ni el service worker en un navegador real.
- Próxima prueba: abrir la PWA con la sesión del propietario, verificar inicio, conversaciones, proyectos, tareas, memorias y voz; después prueba física controlada en Motorola. No pedir contraseñas ni códigos al asistente.

## Revisión de aislamiento de cuentas y permisos — 2026-12-17

- Se inspeccionó el catálogo real de PostgreSQL para todas las tablas de los esquemas `public` y `private`.
- Las tablas de datos de usuario (`conversations`, `conversation_messages`, `memories`, `memory_proposals`, `projects`, `project_memory_entries`, `project_events`, `tasks` y `task_events`) tienen RLS habilitado. Sus políticas para `authenticated` comparan `owner_id` con `auth.uid()`; las operaciones no permitidas por política quedan denegadas.
- Las tablas de emparejamiento y control del teléfono (`paired_devices`, `device_pairing_sessions`, `device_commands`, `device_request_nonces` y `device_enroll_rate_limits`) tienen RLS habilitado y no tienen políticas para acceso directo. Tampoco conceden privilegios de tabla a `anon` ni a `authenticated`; las funciones de backend operan con el rol de servicio cuando corresponde.
- `chat_rate_limits` tiene RLS habilitado, sin políticas y sin privilegios directos para `anon` ni `authenticated`; el acceso está limitado a `service_role`.
- El rol `anon` no tiene permiso USAGE sobre el esquema `private`. `authenticated` sí tiene USAGE, pero las tablas sensibles siguen protegidas por sus políticas RLS y privilegios específicos.
- Resultado: la revisión de permisos respalda el aislamiento por propietario de las tablas de datos y la denegación de acceso directo a las tablas de control del teléfono. Esto no sustituye una prueba autenticada con dos cuentas independientes ni una prueba HTTP real.
- El formulario de registro público sigue presente en la interfaz. No se cambió el ajuste de registro de Supabase Auth ni se aplicó una lista de permitidos: la integración disponible no ofrece una operación segura para modificar esa configuración y no se debe arriesgar el acceso del propietario. Queda pendiente decidir el cierre del registro después de verificar el acceso principal.
- No se consultaron ni divulgaron correos, contraseñas, tokens ni datos personales de cuentas. No se modificaron tablas, políticas, permisos ni ajustes de autenticación en esta revisión.

### Restauración de sesión y llamadas de datos — verificación estática

- La PWA v12 crea el cliente Supabase con la misma URL del proyecto y la clave pública; no incluye secretos de servidor.
- Al iniciar, consulta `sb.auth.getSession()`: si encuentra una sesión local, muestra la aplicación e intenta cargar las conversaciones; si no, muestra el acceso.
- Cada llamada a la API vuelve a obtener la sesión y envía su token como `Bearer`; la API valida el JWT antes de atender solicitudes.
- Esto confirma que el mecanismo de restauración está implementado en el código. No confirma que el navegador del usuario conserve una sesión anterior: eso depende de la sesión real y del almacenamiento del navegador y requiere prueba de inicio de sesión.

## Corrección de puntuación en lectura por voz — 2026-12-17

- Se corrigió `cleanTextForSpeech()` para que la lectura no pronuncie como palabras la secuencia literal «punto punto punto» usada como puntuación, ni lea puntos suspensivos separados por espacios.
- La limpieza también elimina comas duplicadas y signos de puntuación sobrantes al comienzo o al final, y conserva signos normales de pregunta.
- La corrección se guardó en `index.html` (commit `3ef96869445b335bc8dd3d56ab44a193a1371693`) y en la fuente de la PWA privada `supabase/functions/ia-personal-web/index.ts` (commit `b3ec5d9e9b7fba6de3b70ad46e60531e6b730bf1`).
- Edge Function `ia-personal-web` está en versión 13 ACTIVE. Se recuperó el código desplegado, se decodificó el HTML servido por la función y se confirmó que contiene la corrección. La fuente desplegada coincide byte por byte con el archivo de GitHub.
- Pruebas de transformación: «Hola. Punto punto punto. Seguimos.» → «Hola, Seguimos.»; «Primer paso... segundo paso.» → «Primer paso, segundo paso.»; «Texto . . . y sigue.» → «Texto, y sigue.»; una pregunta normal conserva sus signos.
- Estas son pruebas del procesamiento de texto, no una prueba auditiva en el Motorola. La voz elegida y su calidad siguen pendientes de probar con el usuario en navegador real.

## Prueba previa para elegir la voz — 2026-12-17

- Se agregó junto al selector de voces un botón «Escuchar prueba de voz».
- La prueba utiliza la voz española actualmente seleccionada, el idioma es-AR y la misma velocidad/tono base de las respuestas.
- Durante la reproducción, el botón cambia a «Detener prueba»; al finalizar o fallar, vuelve a su estado normal.
- La interfaz principal `index.html` quedó actualizada (commit `de332de4dc5a6548a33fc2d5dee431ee0dd4a8ab`).
- La misma interfaz fue incorporada a `supabase/functions/ia-personal-web/index.ts` (commit `87cdd7f0df988bc0ef49df70d508f4b1f910ec11`) y desplegada como Edge Function `ia-personal-web` versión 14 ACTIVE, `verify_jwt=false` (shell público; datos privados siguen protegidos por API autenticada).
- Se recuperó el despliegue y se comprobó que la fuente coincide byte por byte con GitHub. El HTML desplegado contiene el botón de prueba, la opción de detener y la corrección anterior de puntuación; no contiene secretos de servidor.
- Pendiente: escuchar la prueba en un navegador real del Motorola y elegir la voz que resulte agradable. No se puede evaluar la calidad auditiva desde una revisión estática.

## Permisos de la función interna de actualización — 2026-12-17

- Una auditoría de privilegios detectó que la función auxiliar `private.set_updated_at()` heredaba EXECUTE de PUBLIC. Está asociada únicamente a los disparadores de actualización de `private.memories` y `private.tasks`.
- Se agregó la migración `20261217230000_restrict_private_trigger_function_execute.sql` (commit `d46d97167be9c24db5930524ae20759eb7b123f6`).
- Se revocó EXECUTE de PUBLIC, `anon` y `authenticated`; se concedió explícitamente a `service_role`. El propietario postgres conserva su privilegio implícito.
- Verificación posterior: `anon_execute=false`, `authenticated_execute=false`, `service_role_execute=true`, `owner_execute=true`. Una nueva consulta confirmó que no quedan funciones del esquema `private` ejecutables por anon ni authenticated.
- Se probó el disparador dentro de una transacción temporal bajo `service_role`: el timestamp se actualizó correctamente. La transacción se revirtió y no dejó filas ni cambios de prueba.
- No se modificaron las políticas RLS ni los permisos de las tablas de datos.

## Revisión de sincronización web–Android — 2026-12-21

Se realizó una nueva lectura de las funciones activas de Supabase y de las fuentes web/Android:

- `ia-personal-web` está ACTIVE en v37. Se comparó el archivo servido con `main`: el HTML y JavaScript coinciden; la única diferencia encontrada está en cabeceras HTTP (`Permissions-Policy: microphone=(self)`), no en la lógica de la interfaz.
- `ia-device-pairing-admin` v2 y `ia-device-command-admin` v4 están ACTIVE y exigen JWT en el gateway (`verify_jwt=true`). Ambas funciones vuelven a validar el token con `auth.getUser(token)` y derivan el propietario de la sesión; no aceptan un `owner_id` del navegador.
- `ia-device-enroll` v4 es público por diseño para el primer vínculo, pero solo acepta el código temporal y la clave pública; consume el desafío mediante una RPC atómica y no recibe un propietario elegido por el cliente.
- `ia-device-auth` v6 autentica al teléfono con firma ECDSA P-256, timestamp, nonce y clave pública registrada. El backend rechaza solicitudes repetidas y dispositivos revocados.
- La aplicación Android mantiene la clave privada en Android Keystore. El sondeo de órdenes es manual, mediante el botón «Buscar órdenes pendientes»; no hay servicio automático en segundo plano.
- Antes de ejecutar, Android vuelve a validar tipo y payload contra una lista local cerrada y muestra un diálogo «Autorizar / Rechazar». Solo después de autorizar registra los estados del comando e intenta abrir una actividad permitida.
- La lista remota sigue limitada a WhatsApp, Chrome, cámara, ajustes generales, Bluetooth y alarmas. No se encontró ejecución de comandos arbitrarios, shell, envío de mensajes ni automatización de pagos.

### Límites de esta revisión

- Esta fue una auditoría estática de código y versiones activas; no se generaron códigos, no se vincularon dispositivos ni se enviaron órdenes.
- No se probó el inicio de sesión desde el Motorola, el vínculo real, la firma desde Android ni el diálogo de confirmación en el equipo físico.
- La clave de firma Android está configurada sin autenticación biométrica del Keystore (`setUserAuthenticationRequired(false)`). La autorización de cada acción remota sigue dependiendo del diálogo explícito de la app; no se modificó ese diseño en esta revisión.
- Por lo tanto, la sincronización web–teléfono está implementada en código y desplegada en backend, pero todavía no puede declararse operativa en el Motorola hasta completar la prueba física.

No se habilitó el worker, cron ni sondeo automático. Se conserva la confirmación local obligatoria.

## APK Android recompilado — 2026-12-21

- La rama `android-companion-foundation`, commit `681565dc0e1dcb6eda2a456fc6d4c8a502abd679`, compiló correctamente en GitHub Actions, run `50795628972` (run 53).
- Los pasos de compilación, publicación del artefacto y publicación del Release terminaron en `success`.
- El APK publicado es `app-debug.apk`, tamaño 838.065 bytes, SHA-256 `46539ce302f1a925363ce75d427bea035e6d55fff2d1cf95357ad502083fb5cc`.
- Release estable de referencia `android-latest`: https://github.com/santiagojauregui6978-stack/IA-personal-propia/releases/tag/android-latest
- Descarga directa: https://github.com/santiagojauregui6978-stack/IA-personal-propia/releases/download/android-latest/app-debug.apk
- El artefacto de Actions `ia-personal-android-debug` (ID `17435142403`) también está disponible hasta el 21-03-2027.
- La compilación correcta confirma que el APK se genera; no confirma instalación, emparejamiento ni funcionamiento físico en el Motorola Edge 60 Fusion.
