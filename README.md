# IA Personal Propia

Asistente personal privado para Android, pensado para conversar por texto y voz, usando el micrófono y la salida de audio activa del teléfono o de Bluetooth.

## Aplicación
La versión privada con inicio de sesión e historial se publica como PWA en Supabase:
https://nyoaaaapshdptqiwjtpv.supabase.co/functions/v1/ia-personal-web

La versión de GitHub Pages es el primer prototipo estático y no es la aplicación privada definitiva.

## Funciones preparadas
- Inicio de sesión con Supabase Auth.
- Conversaciones guardadas en Supabase.
- Motor de lenguaje conectado a Groq mediante una función segura de servidor.
- Modelo inicial: `openai/gpt-oss-20b`.
- Dictado por micrófono mediante Web Speech API, cuando Chrome/Android lo permita.
- Lectura de respuestas en voz alta mediante las voces disponibles en Android.
- Selector de voz y botón para escuchar una prueba antes de elegir.
- Instalación como PWA en la pantalla de inicio.
- Límite de consumo del chat: 20 solicitudes por propietario por ventana fija de 60 segundos; ante fallo del control de límite, el backend bloquea la solicitud.

## Estado de producción verificado — 21-12-2026

Esta sección refleja la consulta más reciente al proyecto Supabase y prevalece sobre los registros históricos de versiones anteriores que siguen más abajo.

- PWA privada `ia-personal-web`: versión **37** activa. `verify_jwt=false` porque entrega el shell de la aplicación; las operaciones privadas se autentican desde el cliente y sus funciones/API.
- API privada `ia-personal-api`: versión **43** activa. La puerta de enlace tiene `verify_jwt=false`, pero el código valida manualmente el Bearer token con `supabase.auth.getUser(token)` antes de atender rutas. No describir esta versión como `verify_jwt=true`.
- El código de GitHub de la API contiene cambios meteorológicos posteriores a la versión activa: consulta a Open-Meteo y mejoras para reconocer sensación térmica, amanecer/atardecer y evitar seleccionar una localidad de otra provincia. Esos cambios **todavía no están desplegados**; producción sigue en v43.
- No se realizó todavía una prueba integral de clima desde una sesión autenticada de la PWA ni desde el Motorola. Una respuesta HTTP exitosa de otros endpoints no demuestra que el clima funcione.
- La activación del trabajador autónomo/cron continúa pendiente y no debe habilitarse hasta completar las pruebas y revisar sus permisos.

## Estado técnico
- PWA privada: función `ia-personal-web` versión 15 activa. Se corrigieron las rutas del manifiesto, icono y trabajador de servicio para que apunten a las rutas reales de Supabase.
- API privada: función `ia-personal-api` versión 27 activa y con JWT obligatorio; las respuestas incluyen `Cache-Control: no-store`.
- La clave de Groq se mantiene como secreto de servidor `GROQ_API_KEY`; no se incluye en el navegador ni en el repositorio.
- No se configuró una tarjeta ni facturación de pago para este proyecto.
- El trabajador autónomo en segundo plano todavía no está activado. El cron permanece pausado hasta completar las pruebas y autorizar expresamente su activación.

## Corrección de instalación PWA — 17-12-2026
- Se detectó que el HTML conservaba rutas relativas antiguas para el manifiesto, el icono y el trabajador de servicio, aunque el servidor ya entregaba esos recursos mediante parámetros `manifest`, `icon` y `sw`.
- Se corrigieron las tres rutas en `index.html` y en la función privada desplegada.
- La versión 15 quedó activa. Se recuperó su fuente y se verificó que el HTML desplegado coincide exactamente con `index.html` de GitHub y que ya no contiene las rutas relativas anteriores.
- La comprobación fue estática de la fuente desplegada; todavía falta probar instalación, manifiesto y trabajador de servicio en un navegador real.

## Registro y aislamiento de cuentas
- La interfaz web todavía muestra el botón «Crear mi cuenta» y llama a Supabase Auth `signUp`.
- En la última revisión del 17-12-2026, la base de datos tenía una sola cuenta registrada. Este recuento no demuestra que el registro público esté desactivado.
- La configuración global de altas de Supabase Auth no se pudo verificar desde las herramientas disponibles; no se modificó para evitar bloquear el acceso del propietario.
- Las tablas de datos personales revisadas usan RLS y políticas de propiedad por `auth.uid()`. Las tablas internas de emparejamiento y límites permanecen cerradas al acceso directo de usuarios.
- Pendiente: comprobar en el panel de Supabase si se permiten nuevas altas y decidir una política de acceso (registro cerrado o altas controladas) después de validar el inicio de sesión del propietario.

## Instalación en Android
Abrir la URL de la aplicación en Chrome y elegir **Instalar** o **Agregar a pantalla principal**. No instalar APK ni cambiar permisos especiales del teléfono hasta terminar las pruebas guiadas.

## Seguridad
Las claves privadas permanecen en el servidor. Nunca incluir claves de proveedores en archivos públicos, JavaScript del navegador o capturas. Las conversaciones requieren autenticación y se guardan en el proyecto privado de Supabase. Las acciones del teléfono requieren autorización y la autenticación del sistema, cuando corresponda, la completa el usuario.

## Autonomía y trabajo continuo
La arquitectura y el estado real del trabajador autónomo están documentados en [docs/AUTONOMIA-Y-TRABAJO-CONTINUO.md](docs/AUTONOMIA-Y-TRABAJO-CONTINUO.md). La ejecución programada en la nube todavía no está activada; se habilitará después de probar el motor y configurar la autorización segura.

## Caché y aislamiento de la PWA — 17-12-2026
- Se revisó el trabajador de servicio que entrega la función privada: solo responde a navegaciones GET del shell; no intercepta solicitudes API autenticadas (fetch/XHR), POST ni las respuestas de chat, memorias o proyectos.
- La caché usa el prefijo exclusivo `ia-personal-shell-`; al activar una versión nueva solo elimina cachés anteriores de esta misma aplicación, no las de otras aplicaciones del mismo origen.
- El servidor entrega HTML, manifiesto, icono y trabajador con `Cache-Control: no-store`. El shell se conserva únicamente para ofrecer una pantalla de respaldo si no hay conexión.
- Se sincronizaron `service-worker.js` y `manifest.webmanifest` del repositorio con las rutas reales de la PWA privada. Estos archivos estáticos del repositorio no sustituyen la función desplegada.
- La revisión fue de código y configuración; todavía falta comprobar el comportamiento HTTP y en Chrome/Android real.
- También se sincronizó `supabase/functions/ia-personal-web/index.ts` con la versión 15 realmente desplegada; antes conservaba rutas antiguas y podía provocar una regresión en un futuro despliegue. La fuente del trabajador de servicio del repositorio se comprobó idéntica a la incrustada en la PWA activa.

## Respuestas privadas sin caché — 17-12-2026
- La API autenticada ahora envía `Cache-Control: no-store` en sus respuestas, incluidas respuestas de error y preflight CORS, para evitar almacenamiento HTTP de datos personales.
- Desplegada `ia-personal-api` versión 27, con `verify_jwt=true`.
- Se recuperó la fuente desplegada y se verificó que coincide exactamente con GitHub; también se confirmó que conserva la validación del usuario y el límite de 20 respuestas por minuto.
- Verificación estática completada. Todavía falta una prueba HTTP/navegador real con sesión del propietario.

## Límite de tamaño de mensajes — 17-12-2026
- La API privada rechaza con HTTP 413 los mensajes de más de 6.000 caracteres antes de guardarlos.
- El límite coincide con el máximo de caracteres que el chat incorpora por mensaje al contexto del modelo; evita almacenar mensajes enormes que luego se procesarían solo parcialmente.
- Desplegada `ia-personal-api` versión 27 con JWT obligatorio. Se verificó que la fuente activa coincide exactamente con GitHub y conserva `Cache-Control: no-store`.
- La validación fue estática; no se envió un mensaje de prueba ni se consumió cuota del modelo.


## Auditoría de aislamiento de memoria y proyectos — 17-12-2026
- Se revisó la fuente activa de `ia-personal-api` versión 27: las rutas de conversaciones, memoria, propuestas, proyectos, tareas y contexto utilizan funciones RPC; la API no consulta directamente esas tablas.
- Se comprobó que las rutas se procesan después de validar el token Bearer con Supabase Auth. La función mantiene `verify_jwt=true`.
- Se revisaron las funciones RPC utilizadas por la API: las funciones encontradas son `SECURITY INVOKER`, no permiten `EXECUTE` al rol `anon`, requieren identidad autenticada y aplican filtros/validaciones de propiedad mediante `auth.uid()` y `owner_id`.
- Se verificaron las nueve tablas privadas de conversaciones, mensajes, memorias, propuestas, proyectos, memorias de proyecto, eventos, tareas y eventos de tareas: todas tienen RLS habilitado y políticas de propietario con `auth.uid() = owner_id`; las políticas de modificación también verifican el propietario con `WITH CHECK`.
- Se revisaron en particular las funciones que crean propuestas de memoria, agregan memorias a proyectos, construyen contexto de chat, consultan mensajes, crean tareas y actualizan planes/estados. Las operaciones comprueban la pertenencia de la conversación, proyecto, memoria o tarea al usuario autenticado antes de leer o modificar.
- No se detectó en esta revisión estática una ruta de memoria/proyectos que omita autenticación o un RPC de esas rutas que opere sin control de propietario. No se hicieron cambios en la base de datos porque no se encontró un defecto concreto que justificara una modificación.
- Alcance: auditoría de código y definiciones SQL; todavía no equivale a una prueba de aislamiento con dos cuentas reales ni a una prueba HTTP desde Chrome. Esas verificaciones quedan pendientes para cuando el propietario esté disponible.


## Autenticación de la aplicación web — 17-12-2026
- Se revisó la PWA activa versión 15. El navegador utiliza una clave pública de Supabase (publishable key); no se encontró la clave `service_role` ni la clave privada de Groq en el HTML/JavaScript entregado.
- El cliente obtiene la sesión de Supabase Auth y envía el access token como `Authorization: Bearer` en las llamadas a la API privada y a las funciones administrativas del dispositivo. Si no hay sesión, las funciones cliente no envían la operación.
- El inicio de sesión usa correo y contraseña mediante Supabase Auth. El botón «Crear mi cuenta» sigue presente y llama a `signUp`; la configuración global de altas no puede confirmarse desde esta inspección de código. No se cambió esa configuración.
- La revisión fue estática de la fuente activa. Falta validar en Chrome/Android el inicio de sesión, persistencia/renovación de sesión, cierre de sesión y respuestas HTTP reales.


## Auditoría y corrección del canal Android — 17-12-2026
- Se revisaron las funciones activas de vinculación, autenticación criptográfica, administración de dispositivos y órdenes Android.
- Las funciones administrativas exigen un Bearer token validado por Supabase Auth y derivan el propietario del usuario autenticado; las operaciones de listado, revocación, estado y creación de órdenes reciben ese identificador, y las funciones SQL filtran por propietario/dispositivo.
- El enrolamiento público está limitado por IP mediante HMAC y una ventana de 10 minutos; el código de vinculación es de un solo uso y caduca a los 5 minutos. La clave pública del dispositivo se valida como ECDSA P-256.
- La autenticación del dispositivo verifica firma ECDSA sobre ruta, marca temporal, nonce y hash del cuerpo; exige una ventana temporal de 60 segundos y registra nonces para impedir repetición. Las órdenes usan lease temporal y transiciones de estado controladas.
- Se verificó que las funciones RPC de dispositivos no son ejecutables por `anon` ni `authenticated`; solo por `service_role`. Las funciones SQL revisadas son `SECURITY INVOKER`.
- Hallazgo corregido: `ia-device-auth` verificaba la firma usando el método canónico POST, pero no rechazaba expresamente otros métodos HTTP. Ahora devuelve HTTP 405 para cualquier método distinto de POST (después del preflight OPTIONS).
- `ia-device-auth` desplegada versión 6, `verify_jwt=false` porque realiza autenticación propia mediante firma ECDSA del dispositivo. SHA-256 activo: `f05e72d08e870f234dc3e448888eafde4e5590528d0576a71e7ae96354e302e8`.
- Código activo y archivo de GitHub comprobados idénticos. Commit de corrección: `04c59ee175b03549691337f6c5342d3aea2cfc90`.
- No se ejecutaron órdenes reales ni se vinculó un teléfono. Falta prueba funcional desde Android con confirmación local, revocación y vencimiento de órdenes.


## Refuerzo adicional del enrolamiento Android — 17-12-2026
- Se corrigió `ia-device-enroll`: antes de la corrección, el límite de 8 KiB se comprobaba después de leer el cuerpo completo cuando el cliente omitía `Content-Length`. Ahora el cuerpo se lee por fragmentos y se cancela inmediatamente al superar 8 KiB.
- Desplegada versión 4, `verify_jwt=false` porque el enrolamiento público valida código de un solo uso, clave ECDSA P-256 y límite de solicitudes por IP.
- SHA-256 activo: `6bf3132969cce9e84830d26d25ad5018e58db9a26de6b721b8eb13598a2224d9`. Commit: `f7180d31901794840a596e1f4e50c75a3f96a1d8`.
- Verificación de la versión activa y coincidencia del código desplegado con GitHub realizada después del despliegue.

## Integración web y administración de dispositivos — 17-12-2026
- Se revisó estáticamente la PWA privada versión 15: la pantalla de teléfono crea códigos temporales mediante `ia-device-pairing-admin`, lista y revoca dispositivos mediante esa misma función, y envía/consulta órdenes mediante `ia-device-command-admin`.
- Las llamadas del navegador obtienen la sesión actual de Supabase Auth y envían el token Bearer. La interfaz no utiliza la clave `service_role`; las funciones administrativas validan el token con `auth.getUser` y derivan el propietario del usuario autenticado.
- La creación de órdenes exige un dispositivo activo del propietario, limita el cuerpo a 2 KiB, valida tipo/payload e idempotencia y fija vencimiento de 2 minutos. El estado se consulta con una RPC que recibe tanto el propietario autenticado como el ID de orden.
- La vinculación genera un código aleatorio de un solo uso con vencimiento de 5 minutos; la revocación confirma la pertenencia al propietario y cancela las órdenes pendientes según la lógica de base de datos revisada anteriormente.
- Funciones activas: `ia-device-pairing-admin` versión 2 y `ia-device-command-admin` versión 4. Coincidencia exacta entre fuente activa y GitHub: pairing=sí, command=sí.
- No se detectó en esta revisión estática una ruta que permita listar, revocar, consultar o crear órdenes para dispositivos de otro propietario, ni una ejecución remota sin autorización local del Motorola.
- Observación pendiente no bloqueante: la PWA no registra un listener `onAuthStateChange`; si la sesión se invalida mientras la pantalla permanece abierta, la interfaz puede seguir mostrándose hasta la siguiente operación autenticada, que devolverá error. Conviene mejorar la actualización visual del estado de sesión antes de las pruebas finales.
- Alcance: inspección estática de frontend, funciones desplegadas y RPC previamente auditadas. No se generó código de vínculo, no se creó ni envió ninguna orden, no se revocó ningún dispositivo y no se realizaron pruebas HTTP/navegador.

## PWA v16 — sincronización del estado de sesión — 17-12-2026
- Desplegada `ia-personal-web` versión 16, `verify_jwt=false` (solo entrega el shell; los datos privados siguen protegidos por Bearer token y API autenticada).
- Se agregó un listener de Supabase Auth: al cerrar sesión limpia el estado y las vistas privadas de la interfaz; al iniciar sesión desde otra pestaña/dispositivo actualiza el estado y vuelve a cargar los datos del usuario activo.
- Se evita ejecutar operaciones asíncronas dentro del callback de Auth: la recarga se difiere a una microtarea y comprueba que siga existiendo una sesión.
- Se eliminaron recargas duplicadas de conversaciones en los controladores de inicio de sesión/registro; la carga se coordina desde el evento de autenticación o la sesión inicial.
- SHA-256 de la fuente activa: `7b579d25800385f84624a67cc79b43b067903b7195c445da85ce043d98ab38a0`. Fuente desplegada recuperada y sincronizada en GitHub. Commit GitHub: `dc069d0cd2211e539da78052a5e8e2653ae58c92`.
- Validación realizada: inspección de fuente activa y condiciones del listener. No se probó en Chrome/Android ni se invalidó una sesión real; esas pruebas siguen pendientes.

## PWA v17 — limpieza de vistas privadas al cerrar sesión — 17-12-2026
- Desplegada `ia-personal-web` versión 17, `verify_jwt=false` (shell público; operaciones privadas autenticadas).
- Se amplió el cierre de sesión para vaciar listas y vistas de conversaciones, proyectos, tareas, memorias, eventos y dispositivos; también se limpia el resumen, el contenido del mensaje en edición, el código temporal de vinculación y los mensajes de error visibles.
- Se oculta el detalle del proyecto y se detiene la lectura por voz si estaba activa.
- Se conserva el listener de Auth agregado en v16: la interfaz reacciona a cierre de sesión y a nuevos inicios de sesión.
- SHA-256 de fuente activa: `d89d0c633f6eefc9af566faa6689a0a2a11b9fff4bce5768b761ada9f18e1908`. Commit de sincronización GitHub: `d9728a28d6a3871328131deb9196898c733c27d7`.
- Validación estática de fuente desplegada; falta probar cierre de sesión, cambio de cuenta y expiración real en Chrome/Android.

## Revisión de caché y rutas PWA/API — 17-12-2026
- Se comprobó que el service worker solo intercepta navegaciones GET del mismo origen. Las respuestas API, solicitudes POST y otros recursos no entran en su caché.
- El shell PWA se sirve con `Cache-Control: no-store`; el service worker conserva una copia local únicamente para abrir la pantalla sin conexión. Las llamadas privadas siguen dependiendo de sesión y red.
- El borrado de cachés antiguas se limita al prefijo `ia-personal-shell-`; no borra cachés de otras aplicaciones.
- Se compararon las rutas principales invocadas por la PWA con las rutas declaradas en `ia-personal-api` v27: conversaciones, mensajes, chat, resumen, proyectos, tareas, memorias y propuestas tienen sus controladores correspondientes.
- Se inspeccionaron los puntos de inserción HTML: los dos usos de `innerHTML` encontrados contienen únicamente plantillas constantes, mientras que mensajes y datos de usuario se insertan mediante `textContent` o nodos de texto.
- No se hicieron cambios de código en esta revisión. Sigue pendiente validar el comportamiento real sin conexión y con sesión desde Chrome/Motorola.


## PWA v18 — recuperación ante expiración de sesión — 17-12-2026
- Desplegada `ia-personal-web` versión 18, `verify_jwt=false` (continúa sirviendo únicamente el shell; los datos y acciones privadas requieren sesión autenticada).
- Se centralizaron las solicitudes autenticadas de API, administración de dispositivos y órdenes del teléfono.
- Ante HTTP 401, la PWA intenta renovar la sesión una sola vez y reintenta la solicitud una sola vez con el token renovado. Si la renovación falla o el servidor vuelve a responder 401, cierra la sesión local; el listener de Auth limpia las vistas y muestra el acceso.
- No se reintentan automáticamente errores de red, HTTP 403 ni otras respuestas. Así se evita repetir operaciones cuando no hay evidencia de que la autenticación haya fallado.
- SHA-256 de la fuente activa: `9a9c9433d742215491de79d12f2beaee6562269aecb5d073945deb84eea8eba2`. Commit GitHub de sincronización: `110fddc129e4e95859f445d4b77ba69c6995eee1`.
- Verificación: versión activa 18 y fuente GitHub sincronizada. No se provocó expiración real, no se generaron órdenes ni se ejecutaron pruebas en el Motorola; las pruebas de navegador siguen pendientes.


## PWA v19 — protección ante fallos al enviar mensajes — 17-12-2026
- Se separó el guardado del mensaje del pedido de respuesta a la IA para distinguir cuándo el texto ya quedó persistido.
- Si falla la generación después de guardar el mensaje, la interfaz informa que el mensaje ya está guardado y evita pedir que se lo vuelva a enviar como si no existiera.
- Se agregó «Reintentar respuesta» únicamente ante fallos clasificados como seguros para reintentar: límite de uso antes de procesar, fallo del proveedor, timeout del proveedor o falta de contexto previo a la generación. El botón vuelve a llamar solo al endpoint de respuesta; no inserta otro mensaje de usuario.
- Ante fallos ambiguos o cuando una herramienta pudo haber ejecutado una acción, no se ofrece reintento automático. Se informa que el mensaje original permanece guardado y que no debe reenviarse a ciegas.
- Los errores HTTP conservan ahora su código y estado en el cliente para tomar esa decisión. Si el guardado falla con un error HTTP de cliente, se conserva el texto en el cuadro para corregirlo o volver a intentar.
- SHA-256 de fuente activa: `a436ae7a471f523599f0343f286caf8fe7d4eeba57464079cef3bc5b2b46ba80`. Commit GitHub: `78e232c361f70b71c5e4b8c4a04ef412ad1276ff`.
- Verificación estática de fuente activa y sincronización GitHub. No se enviaron mensajes reales ni se consumió cuota del modelo; falta probar fallos controlados desde navegador/Android.

- Ajuste de robustez en PWA v20: si un reintento seguro vuelve a fallar por una condición que sigue clasificada como segura, el botón «Reintentar respuesta» permanece disponible. Se verificó que el botón se vuelve a insertar en la interfaz después de actualizar el mensaje de error. SHA-256 activo v20: `82c4f7536113d92479a8d46d93eed7de21d759cb5c8ac00f5530559169fe2355`. Commit de fuente GitHub: `e6b6876ad0012e0f77a868f86dd01d1e726ff1d1`.



## Control concurrente de tareas — 17-12-2026
- La función `ia_personal_set_task_status` ahora recibe el estado esperado y bloquea la fila con `FOR UPDATE`. Si otra acción ya cambió la tarea, devuelve el conflicto `task_status_conflict` sin sobrescribir el estado ni duplicar eventos. Repetir el mismo estado no agrega un evento nuevo.
- API v28 agregó el estado esperado en la llamada RPC; API v29 traduce el conflicto de concurrencia a HTTP 409 con un mensaje claro. API v29 activa, `verify_jwt=true`, SHA-256 `73ec7f7905029443c8c04de0996d2d53705cdd9342b5f28fe1e29a34a2b4f686`. Fuente sincronizada con GitHub; commit API v28 `9bd85085cd36d93ff9c0a861b77cfc6844eba02c`, commit API v29 `a43105235319fabd299293c842501a29b25e70aa`.
- PWA v21 envía el estado que vio al cargar la tarea. PWA v22 deshabilita también los botones alternativos mientras se procesa una acción de tarea o una decisión de memoria, evitando dobles toques en la misma tarjeta. PWA v22 activa, SHA-256 `5a32ace67a3221872975fadf603a97365225f1f20ac587a09947db4a02a13457`; commits GitHub PWA v21 `30213b2cb52e90e6eee740264482da9dc2bcd273`, PWA v22 `5e0ed8f85258aa703dcf74104e7ea29915ed4fc6`.
- Migraciones registradas y guardadas en GitHub: `20261217162332_serialize_task_status_transitions.sql` y `20261217162445_preserve_task_schedule_when_paused.sql`. La segunda conserva `next_run_at` al pausar, porque la columna no admite NULL; el worker ya filtra por estados activos.
- Prueba transaccional con tarea temporal: transición pendiente→pausada correcta; un segundo cambio usando estado esperado obsoleto fue rechazado; el estado final permaneció pausado y solo se generó un evento de cambio. La transacción terminó en ROLLBACK, sin dejar tareas ni eventos de prueba.
- Falta probar los controles desde Chrome/Android y verificar el comportamiento visual en el Motorola. No se ejecutaron órdenes del teléfono ni se modificaron datos reales del usuario.


## Creación segura e idempotente — 17-12-2026
- Se agregó `private.api_idempotency_requests`, con RLS habilitado, sin políticas y sin permisos de lectura directa para `anon` ni `authenticated`. Solo las funciones controladas del servidor pueden registrar y recuperar respuestas.
- Se agregaron RPC idempotentes para crear proyectos, tareas, tareas dentro de proyectos y conversaciones. Cada operación recibe un UUID de solicitud, guarda su resultado junto con la operación y el contenido; si se repite la misma solicitud devuelve el mismo registro sin volver a crearlo. Si se reutiliza la clave con datos distintos, rechaza el pedido.
- API v30 activa, `verify_jwt=true`, SHA-256 `5bfc350c646d193ae60d83d56e53a7d5ed093188290ff83c010ed56455ede7bb`. Nuevos endpoints aceptan `request_id` y usan las RPC idempotentes; las llamadas de clientes antiguos sin clave conservan compatibilidad. Fuente activa idéntica a GitHub; commit `37b33e5a40966b5f34e126423a69545a4986492d`.
- PWA v23 introdujo `createOnce`: conserva la clave de solicitud en `sessionStorage` antes de enviar y la reutiliza si la respuesta se pierde; al confirmar éxito elimina la clave. PWA v24 agrega respaldo en memoria si el almacenamiento de sesión no está disponible. PWA v24 activa, `verify_jwt=false`, SHA-256 `77a7a943d036a647c45d0e24ebeb7ef128c3f8ae4b336900cf6cfdd00cc6723d`. Fuente activa idéntica a GitHub; commit v23 `7c5fec8581a482110c5db291c6b7c00cbb23c849`, commit v24 `1aaa198960f0db37f5424483bd722d2486b9cdc8`.
- Se corrigió el CHECK de `private.project_events`: ahora admite `task_created` y `task_status_changed`, que ya eran usados por las RPC de tareas de proyecto pero no estaban permitidos por la restricción anterior. Migración `20261217165100_allow_project_task_event_types.sql`.
- Migración idempotencia `20261217165000_add_idempotent_create_requests.sql`; ambas migraciones registradas en GitHub.
- Pruebas transaccionales con rollback: doble llamada con la misma clave devolvió el mismo ID para proyecto, tarea, tarea de proyecto y conversación; se verificó un solo evento de creación por tarea. La misma clave con contenido distinto fue rechazada. También se comprobó pausar una tarea de proyecto, registrar el evento y rechazar una transición obsoleta. Las pruebas terminaron en ROLLBACK; no quedaron filas de prueba.
- No se hicieron pruebas reales desde Chrome/Android ni se crearon datos de trabajo reales. La verificación física de la PWA y la experiencia de usuario en el Motorola siguen pendientes.

- Auditoría posterior: `ia_personal_update_project_plan` también registraba `plan_updated`, ausente en el CHECK de eventos. Se incorporó el tipo mediante la migración `20261217165200_allow_project_plan_update_event.sql`; prueba transaccional de actualización del plan y registro del evento aprobada con rollback.

## Protección contra memorias duplicadas — 17-12-2026
- Se agregaron índices únicos parciales para propuestas pendientes, memorias personales activas y memorias activas de cada proyecto, comparando título y contenido sin distinguir mayúsculas/minúsculas. Antes de crearlos se comprobó que no existieran grupos duplicados.
- Las RPC de propuestas personales y de proyecto ahora toleran inserciones simultáneas y solo cuentan/registan eventos cuando efectivamente insertan una memoria nueva. Aprobar una propuesta que ya existe como memoria activa no vuelve a insertar la misma memoria.
- Agregar una memoria directa a un proyecto devuelve el registro existente cuando ya existe el mismo título/contenido; no crea un segundo evento de alta. La inserción nueva sigue registrando su evento una sola vez.
- Migraciones: `20261217165300_protect_memory_creation_from_concurrent_duplicates.sql`, `20261217165400_fix_project_memory_idempotent_conflict_handling.sql` y `20261217165500_avoid_duplicate_project_memory_events.sql`.
- Pruebas transaccionales con rollback: propuestas personales repetidas (1 creación y luego 0), memorias de proyecto directas repetidas (mismo ID y un solo evento), propuestas de memoria de proyecto repetidas (1 y luego 0), y aprobación de una propuesta cuando la memoria ya existía (una sola memoria activa). No quedaron datos de prueba.


## PWA v25 — creación idempotente de conversaciones — 17-12-2026
- Se corrigió la creación de conversaciones nuevas desde los tres accesos de la interfaz: Nuevo, Historial y bienvenida. Ahora utiliza `createOnce` y el endpoint idempotente de API v30; si se pierde la respuesta y se repite el toque, se recupera la misma conversación en lugar de crear otra.
- También se protegió la creación de conversaciones vinculadas a proyectos con una clave idempotente propia por proyecto. Los reintentos por respuesta perdida no deben duplicar conversaciones ni asociaciones.
- PWA v25 activa, `verify_jwt=false` (solo shell público; datos y operaciones privadas continúan autenticados). SHA-256 activo: `72290ffddd2f71ae3968c113c58a8dc8f84b8c60e2e6f22c770951c2a21e971b`. Commit de código: `8d51ee7617c1dd219370ae46e883779c745e81d7`.
- Fuente desplegada comparada con GitHub; la comprobación de coincidencia se realizó al recuperar la versión activa. No se crearon conversaciones reales ni se enviaron mensajes durante esta corrección.
- Pendiente: revisar idempotencia del guardado de mensajes (actualmente la interfaz evita reenviarlos ante resultado ambiguo y pide revisar historial), operaciones de actualización y pruebas reales desde Chrome/Motorola.


## Guardado idempotente de mensajes — 17-12-2026
- Se añadió `client_request_id` opcional a `private.conversation_messages` y un índice único parcial por propietario/conversación/solicitud. Los mensajes existentes no cambian; los clientes antiguos siguen usando la RPC de dos parámetros.
- Nueva sobrecarga `public.ia_personal_add_user_message(uuid,text,uuid)`: exige usuario autenticado y conversación propia; la misma clave con el mismo contenido devuelve el mensaje original sin insertar otro ni incrementar dos veces el contador. Reutilizar la clave con contenido distinto se rechaza. La función usa `search_path` vacío y permisos explícitos: `anon` no ejecuta; `authenticated` y `service_role` sí.
- Migración `20261217231500_idempotent_conversation_message_insert.sql`, aplicada y guardada en GitHub (commit `429215f271fe743b1ef2f84e3aade9d30e946646`).
- API v31 activa, `verify_jwt=true`, SHA-256 `c74d54922be35a5edc83673af8be4f09ac3c8e39d641183d495b15e7d6d0321d`; commit `3b33000b02bf2b3bb5475e737aef056c976e8dba`. Si recibe `request_id`, valida UUID y llama a la nueva sobrecarga; sin clave conserva compatibilidad.
- PWA v26 activa, `verify_jwt=false` (shell público; datos y operaciones privadas autenticados), SHA-256 `d88f8fb4da66709aa4a3093ba8f70c51c0120266037db994d359517ff240c521`; commit final `02304b105d00f283fec2aa3c336842ae4476a2ef`. Antes de enviar, guarda la clave en `sessionStorage` con respaldo en memoria; si se pierde la respuesta, repetir el mismo mensaje reutiliza la clave y evita duplicar el registro.
- Prueba SQL transaccional con rollback: dos llamadas iguales devolvieron el mismo ID; contenido distinto con la misma clave fue rechazado; `message_count` quedó en 1. No quedaron registros de prueba. Fuentes activas API/PWA verificadas idénticas a GitHub.
- Alcance: esto hace idempotente el guardado del mensaje. La generación de respuesta y las herramientas del chat siguen teniendo su propio tratamiento de reintentos; no se repite automáticamente una acción de resultado ambiguo.


## Creación inicial de proyectos y guardado idempotente del plan — 17-12-2026
- El alta automática de proyectos base ahora usa `createOnce` con una clave estable por `slug`; evita duplicados ante reintentos o respuestas perdidas. Las memorias iniciales ya cuentan con deduplicación transaccional en `ia_personal_add_project_memory`.
- Se añadió `client_request_id` a `private.project_events` y un índice único parcial por propietario/proyecto/solicitud.
- Nueva RPC `public.ia_personal_update_project_plan(uuid,text,text,uuid)`: bloquea el proyecto propio, guarda estado y próximo paso, y registra un solo evento `plan_updated`. La misma clave y contenido devuelve el estado actual sin otro evento; la misma clave con contenido distinto se rechaza. `anon` no tiene EXECUTE; `authenticated` sí.
- Migración `20261217234000_idempotent_project_plan_updates.sql`, aplicada y guardada en GitHub (commit `22cfb1fd2b74723ab76da5b2fa426feddba9da2f`).
- API v32 activa, `verify_jwt=true`, SHA-256 `b24589552aa4acef3fdfb057ebd22a5ac3b12007f670466be3707603abe1ff5f`; commit API `ea3ad83e60a60adbc97fdf6b772d57aeb6faf993`.
- PWA v28 activa, `verify_jwt=false` (shell público; operaciones privadas autenticadas), SHA-256 `056325936d6040de2bffc56b091462ce9f011ab1b55329303ef70692b464511f`; commit PWA `04ebc79c19723a5ac4eb8f1603ea3164f7d36fac`. El guardado del plan utiliza `createOnce` con clave por proyecto.
- Prueba SQL transaccional con rollback: doble solicitud idéntica dejó un único evento; clave reutilizada con otro contenido fue rechazada. No quedaron proyectos ni eventos de prueba. Fuentes activas API/PWA verificadas idénticas a GitHub.
- Pendiente: operaciones no creadoras y de estado restantes; el código de vinculación del teléfono genera un secreto aleatorio de un solo uso y no se debe reintentar automáticamente ante una respuesta ambigua, porque el servidor no puede recuperar el código original. Se revisará el mensaje de interfaz para orientar la recuperación segura.


## Confirmación idempotente de memoria de proyecto — 17-12-2026
- Se añadió una sobrecarga de `ia_personal_set_project_memory_verification(uuid,text,uuid)` que bloquea el recuerdo del propietario, actualiza su verificación y registra un evento con `client_request_id`. Una repetición de la misma solicitud/contenido devuelve el estado actual sin generar otro evento; reutilizar la clave con otro estado se rechaza.
- Reutiliza el índice único parcial de `project_events(owner_id,project_id,client_request_id)` creado en la migración anterior. Permisos: `anon` sin EXECUTE; `authenticated` y `service_role` habilitados.
- Migración `20261217235500_idempotent_project_memory_verification.sql`, aplicada y guardada en GitHub (commit `7b5c77078311f05c49125dc876dd06be26ddd1d8`). API v33 activa, `verify_jwt=true`, SHA-256 `894c68bdfe8669bbe69510ab853ba56f0347f115efa56a59a8905f259512400f`, commit `1e83acf519bdf30db836af320721e3ab9e949685`. PWA v29 activa, SHA-256 `8adfe9bd1c3efcc882d3f47a00d80a2780d6641918f62fec097f844c0cd41974`, commit `270e93780e783851f1552cb55130719ce8c6512e`; el botón usa `createOnce`.
- Prueba transaccional con rollback: doble confirmación con la misma clave produjo un solo evento; cambiar el estado con la misma clave fue rechazado; no quedaron datos de prueba. Fuentes activas API/PWA comparadas con GitHub y coinciden.



## Recuperación segura de vínculo Android — 17-12-2026
- PWA v30 activa: si falla la creación del código temporal con resultado ambiguo (corte de red o error 5xx), la pantalla no reintenta ni muestra un error genérico. Avisa que no se puede saber si el servidor ya generó el secreto, recomienda esperar los 5 minutos de vigencia y recién después generar otro.
- El código es de un solo uso y el servidor conserva solo su hash; por eso no es posible recuperar el valor original tras perder la respuesta.
- Commit PWA: `d3b5e0b8f86d349b4f107382cb561c55d5c695f6`. SHA-256 activo: `7e97a336f978535a7c5e3b28e62690477abaa48e94153d1a6c9c2a7f8f06e778`. Código activo comparado con GitHub y coincide.


## Reintentos seguros de acciones desde el chat — 17-12-2026
- API v34 activa: las acciones del chat ahora toman como clave idempotente el UUID del último mensaje del usuario. Así, si se pierde la respuesta y el chat se reintenta, no se duplica la creación de una tarea, la actualización del plan ni la orden pendiente para Android.
- La creación de tareas usa `ia_personal_create_project_task_idempotent`; la actualización del plan usa la sobrecarga con `p_request_id`; la orden Android reutiliza el mismo ID como clave de idempotencia.
- Las acciones fallan de forma segura si no se puede identificar el mensaje que las originó; no se genera una clave aleatoria nueva para cada reintento.
- Se corrigió además el cambio de estado de tareas: ahora se envía `p_expected_status` con el estado leído del proyecto. La RPC exige ese estado esperado y evita sobrescribir cambios concurrentes; si ya alcanzó el estado pedido, devuelve el estado sin duplicar eventos.
- Verificación de permisos y firmas en base: las RPC idempotentes permiten `authenticated` y `service_role`, no `anon`; la función de estado es `SECURITY INVOKER`.
- Commit API: `1c7e40fcf141d7f69d7cb679dc8510a19659f61f`. API v34 activa, `verify_jwt=true`, SHA-256 `2bf4df8f10b88706926544b5f5d824fb9e297c720efc2df9b634fc4a49394f1b`. Código activo comparado con GitHub y coincide.
- Pendiente: prueba real del flujo autenticado de chat y de la autorización local en el Motorola; no se generó ningún código ni se envió una orden al teléfono durante esta revisión.
- Ajuste adicional API v35: cuando se repite una orden Android, la respuesta informa el estado real de la orden existente. Solo pide autorización local si sigue `queued` o `awaiting_confirmation`; si ya está en otro estado, advierte que no se cree otra orden. Commit `574266c04177129fb47288bbb9ab2fab442dd61c`; SHA-256 activo `a7ea084b628cf845a74a82e09921e577c1538d141f0b43affa6900f6c2d31ae5`.


## Cambios de estado de tareas idempotentes — 17-12-2026
- Migración `20261218001500_idempotent_task_status_transitions.sql`: `private.task_events.client_request_id` y un índice único parcial por propietario/tarea/solicitud.
- Nueva sobrecarga `ia_personal_set_task_status(uuid,text,text,text,uuid)`: bloquea la tarea propia, compara estado esperado y registra una sola transición con los datos de la solicitud. Repetir la misma clave y contenido devuelve el estado actual sin duplicar eventos; reutilizarla con otro contenido se rechaza. Permisos: `anon` sin EXECUTE; `authenticated` y `service_role` habilitados; `SECURITY INVOKER`.
- API v36 pasa el ID del mensaje del usuario como `p_request_id`, completando la protección de reintentos para cambios de estado de tareas.
- Prueba de integración SQL: doble llamada con la misma clave devolvió el estado completado y produjo un único evento; contenido distinto con la misma clave fue rechazado. Se eliminaron explícitamente los registros temporales de prueba y se verificó que no quedaran tareas de prueba.
- Migración commit `721bc921115a1d7378733044fe11c82f43f6c67f`; API commit `532c47ae2320280a58214a1b89a713c7700373be`. API v36 activa, SHA-256 `783a56cd21377d09e6071333219433c1501f16e39881f2ff9ae74cd83b10b2af`.


## Reintentos idempotentes de respuestas y memorias — 17-12-2026
- Migración `20261218003000_idempotent_assistant_replies.sql`: agrega una sobrecarga de `ia_personal_add_assistant_message` que vincula cada respuesta al UUID del mensaje del usuario. Una repetición conserva la primera respuesta y no incrementa dos veces `message_count`.
- Nueva RPC `ia_personal_get_assistant_message_for_request`: permite a la API comprobar si la respuesta ya quedó guardada antes de volver a llamar al modelo. Si no puede verificarlo, la API falla de forma segura y no genera otra respuesta.
- API v37 activa: recupera una respuesta guardada para el último mensaje de usuario y guarda la nueva respuesta usando ese mismo UUID. `verify_jwt=true`. SHA-256 activo: `69b650d7be131911c313c082a76ad9805f049fd3e0af449f001549243eaff6ed`.
- Migración `20261218004500_idempotent_memory_decisions.sql`: aprobar/rechazar nuevamente una propuesta con la misma decisión devuelve su estado ya confirmado; una decisión opuesta se rechaza. Archivar nuevamente un recuerdo devuelve la fecha de archivo existente.
- Permisos verificados para las nuevas RPC: `anon` sin EXECUTE, `authenticated` habilitado; funciones `SECURITY INVOKER`.
- Commits: migración respuestas `4c5d62a10495df15145be7c394bb6a3ded31064b`; API `d42e548c3a3b1d2d950eb0a5e4d03d8edda26f2e`; migración memorias `bf4a924d89f0e9971650285bf14686d15cd9ae64`.
- Verificación de código activo: API v37 comparada con el archivo GitHub y coincide. Pendiente: prueba de extremo a extremo con sesión real y prueba visual/física en el Motorola; no se alteraron conversaciones ni recuerdos reales durante esta revisión.


## Reintentos idempotentes de cambios de estado de tareas — 17-12-2026
- Se detectó que la ruta REST `POST /tasks/:id/status` seguía llamando a la sobrecarga antigua de cuatro argumentos, sin clave de idempotencia, aunque los cambios de estado originados desde herramientas del chat ya usaban la versión de cinco argumentos.
- API v38 valida `request_id` cuando se proporciona y pasa `p_request_id` a `ia_personal_set_task_status`. Se mantiene compatibilidad con clientes antiguos que no envían clave.
- PWA v31 agrega `taskStatusOnce`: conserva la clave UUID en `sessionStorage` antes del envío, reutiliza la misma clave al reintentar el mismo cambio y la elimina solo después de una respuesta exitosa. Se conectaron los cuatro botones de pausar/reanudar/completar de las listas de tareas y proyectos.
- Verificación posterior al despliegue: API v38 activa, `verify_jwt=true`, SHA-256 `b2b2d38b274f17f552c9f12bbd87c6b1bc33607432a098547234d6bed09b1bbd`; PWA v31 activa, `verify_jwt=false`, SHA-256 `f7cd2753eb1e3713e47ca65f7888e1457efb174081b4b434c901e5eb2ee1ddbf`. Ambas fuentes activas coinciden exactamente con GitHub.
- La base confirma las sobrecargas de cuatro y cinco argumentos; ambas son `SECURITY INVOKER`, `anon` no tiene EXECUTE y `authenticated` sí. No se modificaron tareas reales ni se ejecutó una prueba con sesión de usuario.
- Commits API `bd7937e378e32d5b46faba6009f94703cfe0756d` y PWA `fb56ce2c65a82531fe32bd804ab9fdc97ba4566a`.
- Pendiente: pruebas de extremo a extremo con sesión autenticada y verificación visual/física en Chrome y Motorola.


## Registro idempotente de movimientos de proyectos — 17-12-2026
- Se detectó que `ia_personal_log_project_event` solo tenía una firma sin clave de solicitud: repetir un registro después de un corte podía crear movimientos duplicados.
- Se agregó la sobrecarga `ia_personal_log_project_event(uuid,text,text,text,uuid,text,uuid)`, que guarda `client_request_id` y usa el índice único existente por propietario/proyecto/solicitud. La misma clave y el mismo contenido devuelven el evento original; reutilizarla con contenido diferente se rechaza.
- La función es `SECURITY INVOKER`, exige usuario autenticado y mantiene `search_path` vacío. Verificado: `anon` sin EXECUTE; `authenticated` y `service_role` habilitados. Se conserva la firma antigua para compatibilidad.
- API v39 admite `request_id` en `POST /projects/:id/events` y responde conflicto HTTP 409 si la clave se reutiliza con contenido distinto. API activa, `verify_jwt=true`, SHA-256 `668b02c9ca3edcf44804dccf8c82b425b9617ffc4a478d4d0783c888f7a90aad`; fuente activa coincide exactamente con GitHub.
- Migración `20261218010000_idempotent_project_event_logging.sql`, commit `a99b803a2dc36d9dc3a89d16924704c980aa2c05`; API commit `d8e2b5b63ef724a2f40df438dc5f2a0955314700`.
- No se insertaron eventos ni se modificaron proyectos reales durante esta revisión. Pendiente: prueba con sesión autenticada y verificación visual/física en Chrome y Motorola.


## Corrección de validación UUID en rutas de proyectos — 17-12-2026
- Durante la revisión de la nueva clave idempotente se detectó que el validador UUID estaba declarado dentro del handler, después de algunas rutas que lo utilizaban. Por el orden de ejecución, esas rutas podían fallar al recibir `request_id` antes de alcanzar la declaración.
- Se movió `validUuid` al ámbito superior del módulo, antes de todas las rutas. Así queda disponible para verificación de memoria de proyecto, actualización de plan, registro idempotente de eventos y rutas posteriores.
- API v40 activa, `verify_jwt=true`, SHA-256 `91df84175819c5c0779fde91425aba2f0d327c6fdc974919c5ee33f2842ca23a`; fuente activa coincide exactamente con GitHub. Commit API `a6d99be36bd1369a4b7703fb2586ca87c2de61d0`.
- La corrección fue desplegada; aún falta prueba HTTP autenticada de estas rutas. No se modificaron recuerdos, proyectos ni eventos reales.



## Corrección de idempotencia en verificación de memorias de proyecto — 17-12-2026
- La auditoría encontró que la RPC idempotente de verificación comparaba solamente el texto del evento al reutilizar un `request_id`. Una clave usada por error en otro recuerdo del mismo proyecto podía confundirse con un reintento válido si ambos compartían el mismo estado.
- Se corrigió la función para comparar también el tipo de evento, título y `related_memory_id`, además del detalle. Si la clave pertenece a otra operación o recuerdo, ahora rechaza el reintento con `idempotency_key_payload_mismatch`.
- Migración `20261218020000_harden_project_memory_verification_idempotency.sql` aplicada y guardada en GitHub. Verificación posterior: función `SECURITY INVOKER`, `search_path` vacío, `anon` sin EXECUTE y `authenticated`/`service_role` con EXECUTE.
- La interfaz ya usa `createOnce` para confirmar recuerdos de proyecto. El endpoint de registro de eventos existe y acepta `request_id`, pero la PWA no tiene todavía una acción de usuario que lo invoque directamente.
- Las acciones de aprobar/rechazar propuestas y archivar memorias no llevan clave desde la PWA; la seguridad ante repetición se apoya en RPC transaccionales: la misma decisión devuelve el estado ya decidido, la decisión contraria se rechaza y archivar devuelve la fecha existente.
- No se modificaron recuerdos ni proyectos reales. No se ejecutó una prueba autenticada de navegador; queda pendiente la validación end-to-end en Chrome/Motorola.


## API v41 — validación estricta de claves idempotentes — 17-12-2026
- Se unificó la validación de `request_id` en las cinco rutas REST de creación y cambio de estado que todavía usaban una expresión regular permisiva. Ahora todas utilizan `validUuid`, el mismo validador UUID estricto del módulo.
- API v41 activa con `verify_jwt=true`. SHA-256: `1aee5ce54af47356b4489d4b0e6ae0ff6853336a8a1b64009e44778bf8a3a6ef`. Fuente activa comprobada idéntica a GitHub; commit `45bd9bf21f50c00c121447e8261db0ada0f36e29`.
- Verificación estática: cero validadores permisivos restantes; cinco validaciones antes permisivas fueron reemplazadas. El validador común está declarado antes de `Deno.serve`.
- No se modificaron datos de usuario. Pendiente: pruebas HTTP autenticadas con claves válidas e inválidas desde Chrome y Motorola.


## Auditoría de idempotencia de operaciones restantes — 17-12-2026
- Revisión estática de las rutas POST de API y de los puntos de llamada de la PWA: crear conversaciones/proyectos/tareas, crear tareas de proyecto, guardar planes, confirmar memorias de proyecto, guardar mensajes, cambiar estados y emitir órdenes Android reutilizan claves de solicitud. La PWA usa `createOnce`, `taskStatusOnce` y `saveMessageOnce` para conservarlas ante respuestas perdidas.
- Archivar memorias es idempotente mediante bloqueo de la fila: una segunda solicitud devuelve la fecha de archivo original. Aprobar/rechazar propuestas también bloquea la propuesta: repetir la misma decisión devuelve el resultado existente y una decisión opuesta se rechaza.
- Las propuestas de memoria personal y de proyecto tienen índices únicos parciales y `ON CONFLICT DO NOTHING`; aprobar una propuesta no duplica una memoria activa. Agregar memoria directa a proyecto devuelve la existente ante duplicados y solo crea evento si insertó una memoria nueva.
- La cola Android reutiliza el UUID del mensaje que originó la orden como clave idempotente y verifica que el contenido coincida con la orden existente. No se envió ninguna orden al dispositivo.
- El endpoint `POST /projects/:id/events` acepta `request_id` y tiene RPC idempotente; la PWA no tiene un botón o llamada directa a ese endpoint. Los eventos automáticos de tareas, planes y memorias se crean dentro de sus respectivas RPC transaccionales.
- La tabla privada `api_idempotency_requests` tiene RLS activado, sin permisos directos de tabla para `anon` ni `authenticated`; al momento de la consulta contenía 0 filas y ocupaba 32 kB. No se encontró una limpieza programada. El cron del trabajador sigue pausado; la retención/limpieza queda pendiente para diseñarla antes de habilitar automatización, sin borrar claves que aún puedan necesitarse para reintentos.
- Las RPC revisadas usan `search_path` vacío y no conceden EXECUTE a `anon`. Las cuatro RPC de creación idempotente usan `SECURITY DEFINER` con `auth.uid()` y tabla privada; el resto de las operaciones revisadas usa `SECURITY INVOKER`.
- API v41 y PWA v31 activas; fuentes activas verificadas idénticas a GitHub. No se alteraron recuerdos, conversaciones, proyectos ni tareas reales.
- Alcance completado: auditoría estática de las rutas y funciones de mutación conocidas. Pendiente: pruebas HTTP autenticadas, dos cuentas para aislamiento, Chrome y Motorola; también definir y probar la retención de claves antes de activar el trabajador.

- Verificación adicional del canal Android: `ia_personal_enqueue_device_command_for_conversation` es `SECURITY INVOKER`, no permite EXECUTE a `anon` ni `authenticated` y solo permite `service_role`. La función valida propiedad de conversación y dispositivo, lista permitida de comandos, vencimiento y coincidencia del contenido al reutilizar la clave.

## Política de retención de claves idempotentes — 17-12-2026
- Decisión actual: **retención indefinida; no ejecutar limpieza automática ni manual** sobre `private.api_idempotency_requests`.
- Motivo: las cuatro RPC de creación idempotente (conversaciones, proyectos, tareas y tareas de proyecto) dependen de la fila para devolver la respuesta original y comprobar que la misma clave no se reutilice con otra operación o contenido. Borrar una fila permite que una solicitud antigua vuelva a crear un registro y pierda la protección contra duplicados.
- La PWA conserva la clave pendiente en `sessionStorage` hasta recibir una respuesta exitosa. No hay una caducidad máxima explícita ni una garantía de que todos los clientes abandonen sus reintentos después de un plazo. Cerrar la pestaña puede perder el almacenamiento de sesión, pero no demuestra que la operación no haya llegado al servidor.
- La tabla almacena la clave, propietario, operación, carga original, respuesta y fecha de creación. El índice único por propietario/clave es parte de la protección. La respuesta guardada permite devolver el mismo recurso ante un reintento; no debe eliminarse mientras la clave siga siendo válida.
- En la inspección del 17-12-2026 la tabla tenía 0 filas y ocupaba aproximadamente 32 kB. No se encontró un trabajo cron de limpieza para esta tabla. El trabajador autónomo continúa pausado.
- **No se establece todavía un plazo de 7, 30 ni 90 días**: cualquiera de esos plazos sería arbitrario mientras el cliente y el servidor no compartan un límite de reintento verificable.
- Para habilitar retención finita en el futuro, primero habrá que diseñar y probar un protocolo de expiración que el servidor pueda validar (no depender solo de un reloj o dato declarado por el navegador). Después de expirar una clave, el servidor deberá rechazarla incluso si su respuesta detallada ya fue purgada; una marca mínima de rechazo deberá conservarse hasta que exista una garantía técnica de que esa clave ya no puede volver a presentarse.
- Antes de cualquier limpieza futura: probar reintentos dentro y fuera del plazo, respuesta perdida, cierre/reapertura de pestaña, payload distinto con la misma clave, aislamiento por propietario y concurrencia. La limpieza deberá ser por lotes pequeños, medible y reversible cuando corresponda.
- Esta política es de diseño y documentación; no se alteró la tabla, no se borraron filas, no se creó ni activó ningún cron y no se desplegaron cambios de API/PWA.

## Diseño propuesto de vencimiento y compactación idempotente — 17-12-2026
Este diseño todavía **no está implementado ni autorizado para activar limpieza**. Se documenta para cerrar los riesgos antes de modificar la base de datos.

### Alcance
- La tabla `private.api_idempotency_requests` cubre actualmente cuatro operaciones de creación: conversación, proyecto, tarea y tarea de proyecto.
- Los mensajes, estados de tareas, eventos y otras operaciones tienen mecanismos idempotentes propios en sus tablas/RPC. No se deben incluir en esta limpieza sin una auditoría separada.
- La fecha válida debe ser la del servidor (`created_at`) al insertar por primera vez la clave; nunca una fecha enviada por el navegador.

### Propuesta técnica
1. Ventana de repetición candidata: **30 días desde `created_at`**. Durante ese plazo, la misma clave y el mismo contenido devuelven exactamente la respuesta original; el mismo identificador con otro contenido u operación se rechaza.
2. Al vencer, la RPC debe rechazar la clave con un error inequívoco (`idempotency_key_expired`) antes de comparar la carga o intentar crear el recurso. La API lo traducirá a HTTP 409.
3. Después del vencimiento, una limpieza por lotes podrá borrar `request_payload` y `response`, pero conservará indefinidamente una lápida mínima: `owner_id`, `request_id`, `operation` y `created_at`. El índice único se mantiene. Así, una clave antigua jamás vuelve a considerarse nueva aunque se purgue su contenido.
4. Para permitir la lápida, `request_payload` deberá aceptar NULL. Las RPC deberán distinguir explícitamente una lápida vencida de una fila incompleta: toda fila vencida se rechaza; una fila sin respuesta antes del vencimiento falla cerrada y nunca vuelve a ejecutar la creación.
5. La limpieza no se habilitará hasta que la API y las RPC apliquen el rechazo por vencimiento. Orden obligatorio: migración compatible, actualización de RPC, actualización de API, pruebas autenticadas, y recién después evaluar un trabajo programado.
6. La PWA debe conservar las claves pendientes frente a cierre/reapertura del navegador y pérdida de respuesta. Antes de cambiar `sessionStorage` por almacenamiento persistente, revisar el aislamiento por cuenta, cierre de sesión, cambios de usuario y recuperación de errores. Una clave vencida no debe reemplazarse silenciosamente por otra: la interfaz debe informar el conflicto y permitir comprobar el recurso antes de iniciar una operación nueva.
7. El plazo de 30 días es una **propuesta para evaluación**, no una regla activa. No se debe desplegar hasta comprobar con pruebas que cubre los reintentos reales y que la experiencia de recuperación es segura.

### Pruebas obligatorias antes de activar limpieza
- Reintento idéntico dentro del plazo devuelve el mismo ID y no duplica recursos.
- Misma clave con contenido distinto devuelve conflicto.
- Reintento posterior al vencimiento devuelve 409 y no crea un segundo recurso.
- Una lápida purgada sigue bloqueando la clave.
- Una fila sin respuesta antes de vencer falla cerrada.
- Respuesta perdida, recarga y cierre/reapertura recuperan la misma clave.
- Dos cuentas no comparten ni pueden consultar las claves de la otra.
- Solicitudes concurrentes con la misma clave producen un único recurso.
- Limpieza por lotes no bloquea operaciones normales y registra métricas.

### Estado
No se agregó ninguna columna, no se cambió ninguna RPC ni ruta, no se cambió el almacenamiento del navegador, no se purgó información y no se programó limpieza. El worker permanece pausado.


## Inspección de almacenamiento persistente de reintentos — 17-12-2026
- Se localizó la fuente desplegada real de la PWA: `supabase/functions/ia-personal-web/index.ts`, Edge Function `ia-personal-web`, versión 31, SHA-256 `f7cd2753eb1e3713e47ca65f7888e1457efb174081b4b434c901e5eb2ee1ddbf`. Verificación exacta: el contenido de GitHub coincide byte por byte con el contenido activo de Supabase (67.467 caracteres; blob GitHub `1e8beceb4528ec6f0503f4b10f4e5ddff56ae1f8`). La primera consulta del árbol de GitHub no mostró el archivo, pero sí estaba presente; no hubo que crear ni desplegar una copia.
- La fuente activa confirma tres mecanismos pendientes: `createOnce`, `taskStatusOnce` y `saveMessageOnce`. Los tres guardan primero en `sessionStorage`, conservan la clave ante errores y la eliminan solo tras respuesta exitosa.
- La clave de creación se forma con un espacio `ia-personal-pending-create:${slot}`; estado de tarea con `ia-personal-pending-task-status:${slot}`; mensaje con `ia-personal-pending-message:${conversationId}`. No se observó que estas claves incluyan explícitamente el ID del usuario autenticado. Aunque los UUID de conversación/tarea reducen colisiones, los slots de creación y estado deben aislarse por cuenta.
- La autenticación usa `sb.auth.getSession()` y el evento `onAuthStateChange`. Por tanto, la implementación futura puede obtener `session.user.id` antes de acceder al almacenamiento y usarlo como parte de cada clave. No guardar tokens ni datos de sesión en IndexedDB.
- Diseño elegido para la siguiente implementación: IndexedDB, con almacén de pendientes y clave primaria compuesta por usuario + tipo de operación + slot/recurso. Persistir únicamente fingerprint y UUID de solicitud; no guardar tokens ni contenido sensible. Mantener el registro al cerrar sesión y al cambiar de cuenta, de modo que cada usuario recupere solo sus propias claves al volver a autenticarse. Eliminar un pendiente únicamente después de una respuesta HTTP exitosa inequívoca; ante error de red, timeout o respuesta ambigua, conservarlo.
- Si IndexedDB no está disponible, fallback temporal a `sessionStorage` con el mismo aislamiento por usuario; informar internamente que no se garantiza recuperación tras cerrar pestaña. Nunca generar silenciosamente otra clave para una operación cuyo resultado sea ambiguo.
- **No se modificó ni desplegó la PWA v31**, no se alteró la base de datos y no se activó ningún proceso automático. Antes de implementar hay que incorporar la fuente exacta de la Edge Function al control de versiones para que GitHub y producción no diverjan.

- Corrección de inspección: la fuente de PWA v31 ya estaba versionada en GitHub y coincide exactamente con producción. La implementación futura debe editar este archivo y validar el diff contra la fuente activa antes de desplegar.

## Hallazgos adicionales para endurecer reintentos PWA — 17-12-2026
- Revisión de los tres wrappers en la fuente exacta v31: las claves de almacenamiento usan `slot`/ID de conversación, pero no incluyen explícitamente `session.user.id`. El almacenamiento de sesión es por origen/navegador, no un espacio de nombres de cuenta diseñado por la aplicación. Antes de migrar a IndexedDB hay que prefijar cada clave con el ID autenticado y separar los tipos de operación.
- Hallazgo de seguridad funcional: los wrappers actuales generan un UUID nuevo cuando el fingerprint cambia aunque exista un pendiente anterior para el mismo slot. Esto puede abandonar una clave con resultado ambiguo. El comportamiento futuro debe fallar de forma explícita si existe una solicitud pendiente para ese slot con otro contenido, en vez de reemplazarla silenciosamente. La persona deberá resolver/verificar la operación anterior antes de iniciar otra distinta en ese slot.
- Persistencia propuesta: IndexedDB con almacén dedicado y clave compuesta lógica `user_id + operation_type + slot`; registro mínimo `fingerprint + request_id`, sin token, contraseña ni cuerpo del mensaje. Leer y escribir la clave antes de la llamada de red; borrar solo tras respuesta exitosa inequívoca. Ante error de red, timeout, cierre o respuesta ambigua, conservar.
- Fallback: si IndexedDB no está disponible, intentar `sessionStorage`; si ambos fallan, no enviar la mutación sin una clave persistida. La UI debe comunicar el problema en lugar de enviar una operación sin idempotencia recuperable.
- Cambio de cuenta/cierre de sesión: no borrar pendientes de otras cuentas; no exponerlos al usuario actual. Recuperarlos solo cuando se autentique el mismo `session.user.id`. Nunca persistir access/refresh tokens.
- No se ha implementado ni desplegado este cambio. La PWA v31 permanece activa y sin modificaciones; no se tocó la base ni se activó el worker.

## Endurecimiento de reintentos PWA — trabajo versionado 17-12-2026
- Se actualizó en GitHub la fuente de `supabase/functions/ia-personal-web/index.ts` (commits `b7bf260` y `b321d6b`); la versión activa en Supabase sigue siendo la v31 anterior. No se desplegó el cambio.
- Los tres wrappers (`createOnce`, `taskStatusOnce`, `saveMessageOnce`) ahora comparten un mecanismo con IndexedDB y fallback a `sessionStorage`. La clave lógica incluye `session.user.id`, tipo de operación y slot/recurso; el registro persistido contiene solo la huella SHA-256, el UUID de idempotencia y la fecha de actualización.
- Si el mismo slot ya tiene una operación pendiente con datos diferentes, la llamada se bloquea y no genera otra clave. Si hay otra llamada simultánea al mismo slot y mismos datos, comparte la promesa en curso; con datos distintos, se bloquea.
- Si no se puede persistir la clave en IndexedDB ni en `sessionStorage`, la mutación no se envía. Ante error de red, el pendiente se conserva; después de respuesta exitosa se intenta eliminar.
- Comprobaciones realizadas hasta ahora: la fuente activa v31 se mantuvo intacta; GitHub contiene una sola definición de cada wrapper; se verificó estáticamente la presencia de aislamiento por cuenta, hash, bloqueo concurrente, bloqueo de pendientes incompatibles y fallback. No se ha ejecutado todavía una prueba de navegador ni una compilación/validación sintáctica integral.
- Próximo paso: validar el código embebido en el HTML de la PWA y probar escenarios simulados (éxito, error de red, cambio de cuenta, almacenamiento no disponible y dos llamadas concurrentes). Solo después evaluar despliegue controlado. No activar cron/worker ni ejecutar limpieza de datos.

- Validación adicional: se extrajo el módulo JavaScript embebido en el HTML y pasó una comprobación de compilación sintáctica tras retirar únicamente su import remoto de Supabase para el chequeo. Se añadió además una segunda lectura de sesión justo antes del envío; si cambió la cuenta desde que se creó la clave pendiente, la operación se detiene.
- Esta validación no sustituye las pruebas funcionales en navegador: IndexedDB, fallback, errores de red, concurrencia y cambio de cuenta aún deben probarse en un entorno controlado antes de publicar.

- Endurecimiento posterior: la reserva de IndexedDB usa `add` (no `put`) para que la primera pestaña que reserva una clave sea la única que la cree. Las demás recuperan el registro ya existente y reutilizan su mismo UUID; si no pueden verificarlo, se detienen sin enviar. La copia de respaldo en `sessionStorage` se mantiene sincronizada cuando es posible.
- Revalidación: el módulo JavaScript embebido vuelve a pasar la comprobación sintáctica tras estos cambios. La versión activa de producción continúa siendo v31 y no coincide con la fuente nueva de GitHub, como corresponde porque no se desplegó.
- Límite de pruebas de esta etapa: el entorno disponible no incluye navegador automatizado ni IndexedDB real, por lo que no se declaran aprobadas pruebas funcionales. Antes del despliegue quedan pendientes las pruebas reales de persistencia, reintentos después de desconexión, dos pestañas simultáneas, cambio de cuenta, almacenamiento bloqueado y limpieza posterior al éxito.
