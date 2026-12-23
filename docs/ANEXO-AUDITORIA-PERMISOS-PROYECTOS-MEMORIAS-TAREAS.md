# Anexo de auditoría: permisos efectivos de proyectos, memorias y tareas

Fecha: 2026-12-23
Proyecto Supabase: nyoaaaapshdptqiwjtpv
Alcance: inspección de solo lectura de ACL, privilegios efectivos y definiciones activas de funciones. No se ejecutaron cambios SQL, migraciones, deploys ni modificaciones de datos.

## 1. Hallazgo confirmado: permisos directos de authenticated

Se consultaron `has_table_privilege` y `has_column_privilege` para los roles `anon`, `authenticated`, `service_role` y `postgres`, sobre las tablas privadas indicadas. Para `authenticated`, los permisos efectivos observados son:

| Tabla | SELECT | INSERT | UPDATE | DELETE |
|---|---:|---:|---:|---:|
| private.tasks | Sí | Sí | Sí | No |
| private.task_events | Sí | Sí | Sí | No |
| private.projects | Sí | Sí | Sí | Sí |
| private.project_events | Sí | Sí | No | Sí |
| private.project_memory_entries | Sí | Sí | Sí | Sí |

En `tasks`, authenticated tiene INSERT y UPDATE por columna para todas las columnas, incluyendo `autonomy_enabled`, `next_run_at`, `worker_lock_token`, `worker_lock_until`, `worker_attempts`, `worker_steps` y `last_error`. Esto confirma que el cliente autenticado no está limitado por grants a las columnas ordinarias de una tarea.

En `task_events`, authenticated tiene INSERT y UPDATE por columna. RLS permite SELECT e INSERT owner-scoped, pero no hay política UPDATE; por eso el UPDATE directo observado queda bloqueado por RLS. No tiene DELETE.

En `projects`, authenticated tiene INSERT, UPDATE y DELETE en todas las columnas, con RLS owner-scoped. Puede alterar o eliminar sus propios proyectos directamente sin que necesariamente se ejecute el flujo de eventos de proyecto.

En `project_events`, authenticated tiene INSERT y DELETE en todas las columnas, pero no UPDATE. Las políticas owner-scoped permiten insertar y borrar sus propios eventos. Por lo tanto, el historial de actividad no es inmutable ni constituye por sí solo prueba de consentimiento o de una operación ejecutada.

En `project_memory_entries`, authenticated tiene INSERT, UPDATE y DELETE en todas las columnas, owner-scoped. Puede crear, alterar o eliminar sus propias memorias de proyecto directamente, sin pasar obligatoriamente por las funciones que validan estados y registran eventos relacionados.

Para las cinco tablas, anon no tiene privilegios efectivos observados. Las comprobaciones de service_role para algunas tablas de proyectos devolvieron false; no se debe asumir que service_role tiene permisos directos universales sobre esas tablas. Las funciones de worker revisadas sí tienen EXECUTE explícito para service_role.

## 2. Funciones y relación con los permisos

Las funciones de usuario revisadas siguen siendo SECURITY INVOKER, con `search_path` vacío y EXECUTE para authenticated (no anon):
- `ia_personal_create_project_task`
- `ia_personal_add_project_memory`
- `ia_personal_log_project_event` (variantes con y sin request_id)
- `ia_personal_set_project_memory_verification` (variantes con y sin request_id)
- `ia_personal_update_project_plan` (variantes con y sin request_id)
- `ia_personal_set_task_status` (variantes con y sin request_id)

Estas funciones realizan validaciones de propietario y escriben en las tablas privadas. Al ser SECURITY INVOKER, sus operaciones SQL se ejecutan con los privilegios del usuario llamante. Por eso no se pueden retirar indiscriminadamente los INSERT/UPDATE requeridos sin rediseñar primero las funciones o sus privilegios.

Las funciones del trabajador:
- `ia_personal_worker_claim_task()`
- `ia_personal_worker_finish_step(...)`

son SECURITY DEFINER, tienen `search_path` vacío y EXECUTE concedido a service_role y postgres, no a authenticated ni anon. La función de claim reclama tareas solo con `autonomy_enabled=true`, estados pending/in_progress, fecha de ejecución vencida, lease libre o vencido y límites de pasos/intentos. La función finish exige token de lease coincidente y lease no vencido, actualiza los campos internos del worker y agrega el evento correspondiente.

## 3. Interacción concurrente entre cambio de estado y worker

Las dos variantes de `ia_personal_set_task_status` bloquean la fila de tarea con `FOR UPDATE`, verifican el estado esperado y, al cambiarlo, actualizan estado/fechas y limpian `worker_lock_token` y `worker_lock_until`. El worker finish también bloquea la misma fila y exige token y vencimiento válidos.

Esto hace que ambas rutas se serialicen sobre la fila: el cambio de estado puede invalidar el lease activo, y una finalización posterior con el token anterior debe fallar al no encontrar un lease válido. No se debe eliminar esa invalidación sin una sustitución equivalente. Tampoco se debe conceder al cliente escritura directa sobre los campos internos del worker.

## 4. Consecuencias para la integridad de los datos

Los filtros RLS observados limitan las filas al propietario y reducen el riesgo de acceso cruzado entre usuarios. Sin embargo, RLS no obliga a pasar por RPC ni garantiza que cada cambio quede registrado en el historial esperado.

El estado actual permite al propietario:
- modificar directamente campos internos de tareas, incluido el interruptor de autonomía;
- insertar eventos de tareas directamente y alterar eventos propios donde la política lo permita;
- modificar/eliminar proyectos propios sin registrar necesariamente un evento;
- insertar o borrar eventos de proyecto propios;
- insertar, modificar o eliminar memorias de proyecto propias sin pasar necesariamente por las funciones de validación y registro.

Esto es principalmente un problema de integridad, trazabilidad y aplicación consistente de reglas dentro del ámbito del propietario; no demuestra por sí solo una lectura o escritura entre propietarios.

## 5. Diseño recomendado para una futura migración (no aplicado)

1. Mantener las operaciones de usuario con comprobación explícita de `auth.uid()`, validación de propietario, validación de estado esperado e idempotencia.
2. Evaluar grants por columna para mantener lectura y escrituras ordinarias mínimas. No conceder al cliente columnas de worker, identidad, timestamps protegidos ni campos de control de autonomía.
3. Las operaciones que deban insertar eventos protegidos o actualizar varias tablas de forma atómica probablemente necesiten funciones SECURITY DEFINER acotadas, con `search_path = ''`, nombres de objetos cualificados, validación de `auth.uid()`, comprobación de propietario y EXECUTE revocado a PUBLIC/anon. No convertir masivamente todas las RPC invoker a definer.
4. Mantener la invalidación de lease al cambiar el estado de una tarea, pero encapsularla en la operación controlada; no permitir que el cliente elija ni escriba tokens de lease.
5. Para `project_events` y `task_events`, definir qué eventos son generados por el sistema y cuáles son notas explícitas del propietario. No tratar eventos de texto libre como consentimiento. Proteger contra inserción/borrado arbitrario si se requiere historial auditable.
6. Probar con JWT real en un entorno aislado: DML directo permitido/denegado por tabla y columna, owner isolation, operaciones RPC válidas, idempotencia, concurrencia worker/status, lease expirado, revocación y no modificación de campos internos.
7. Antes de retirar grants, inventariar todos los clientes y rutas activas, incluidas llamadas sin request_id. No ejecutar cambios de grants en producción hasta completar esa matriz y las pruebas.

## 6. Límites de esta inspección

- No se probaron requests REST con JWT real.
- No se probó concurrencia real entre worker y cambio de estado; la conclusión de serialización se basa en las definiciones SQL y los bloqueos observados.
- No se verificaron clientes externos o no versionados.
- No se cambió el default de `autonomy_enabled`, el cron permanece como estaba observado (inactivo), ni se activó el worker.
- No se modificaron tablas, políticas RLS, grants, funciones, triggers, datos, Edge Functions, APK, pairing ni configuración FCM.

Conclusión: no conviene activar autonomía ni reducir permisos de producción todavía. El próximo paso es diseñar y probar la matriz de operaciones controladas en un entorno aislado, empezando por tareas y registros de eventos, y luego aplicar el mismo criterio a proyectos y memorias.


## 7. Segunda pasada: matriz de escrituras de proyectos, memorias y eventos

Fecha de ampliación: 2026-12-23. Se inspeccionaron definiciones activas completas de las RPC de proyecto/memoria/eventos y privilegios efectivos por columna para las tablas de proyecto.

### 7.1 Permisos por columna confirmados

- `private.projects`: authenticated puede INSERT y UPDATE en todas las columnas, incluidas `id`, `owner_id`, `status`, `created_at` y `updated_at`. Además tiene DELETE a nivel de tabla según la matriz anterior.
- `private.project_memory_entries`: authenticated puede INSERT y UPDATE en todas las columnas, incluidas `owner_id`, `project_id`, `verification_status`, `supersedes_id`, `occurred_at` y timestamps. Además tiene DELETE a nivel de tabla.
- `private.project_events`: authenticated puede INSERT en todas las columnas, incluida `owner_id`, `event_type`, `created_at` y `client_request_id`; no tiene UPDATE y sí tiene DELETE a nivel de tabla.

Esto confirma que el alcance owner-scoped de RLS no obliga a que las inserciones de eventos o memorias pasen por la lógica de validación de las RPC. Tampoco protege por sí solo los campos de identidad y auditoría frente a escrituras directas del propio propietario.

### 7.2 Matriz de funciones y escrituras observadas

Las siguientes funciones están activas, son SECURITY INVOKER, fijan `search_path = ''` y tienen EXECUTE para authenticated. Las escrituras se hacen desde la función con los privilegios del usuario:

| Función | Escrituras observadas | Validaciones / efecto |
|---|---|---|
| `ia_personal_create_project` | INSERT `projects(owner_id,slug,name,description)` | Toma owner de `auth.uid()`, normaliza slug y valida longitudes. |
| `ia_personal_update_project_plan` (ambas variantes) | UPDATE `projects(current_state,next_step,updated_at)`; INSERT `project_events` | Comprueba owner; variante con request_id bloquea proyecto, valida idempotencia y registra evento. |
| `ia_personal_log_project_event` (ambas variantes) | INSERT `project_events` | Comprueba owner y allowlist de tipos; variante con request_id verifica payload repetido. |
| `ia_personal_add_project_memory` | INSERT `project_memory_entries`; INSERT `project_events` | Comprueba proyecto del owner, tipo, longitudes, confianza y estado; evita duplicados. |
| `ia_personal_set_project_memory_verification` (ambas variantes) | UPDATE `project_memory_entries(verification_status,updated_at)`; INSERT `project_events` | Comprueba owner y allowlist de estados; variante con request_id bloquea la memoria y valida idempotencia. |
| `ia_personal_create_project_task` | INSERT `tasks`; INSERT `task_events`; INSERT `project_events` | Comprueba que el proyecto pertenezca al owner y esté activo; valida título, descripción y prioridad. |

Los wrappers idempotentes de creación de proyecto y tarea de proyecto son SECURITY DEFINER, tienen `search_path = ''`, comprueban `auth.uid()`, exigen request_id, vinculan la clave al payload y llaman a la función base. No se propone cambiar su modo de seguridad sin revisar por separado sus permisos y dependencias.

### 7.3 Consecuencia para el diseño de permisos

No es seguro revocar ahora INSERT/UPDATE de las tablas de proyecto, memoria y eventos: las RPC SECURITY INVOKER anteriores dependen de esos privilegios y dejarían de funcionar. Tampoco basta con conceder solo algunas columnas a authenticated si una RPC invoker necesita insertar un evento completo.

El diseño debe separar dos clases de operación:

1. **Operación de dominio controlada:** la API llama a una RPC que valida sesión, propietario, payload, estado e idempotencia y realiza en una transacción el cambio de dominio más su evento asociado.
2. **Lectura del propietario:** conservar SELECT owner-scoped mediante RLS y grants mínimos necesarios.

Para las operaciones que requieran escribir en tablas protegidas sin conceder esos grants al cliente, evaluar una función privilegiada muy acotada. Solo usar SECURITY DEFINER cuando sea imprescindible; debe comprobar `auth.uid()`, validar cada identificador y propietario, usar `search_path = ''`, cualificar todos los objetos, no aceptar `owner_id` del cliente y tener EXECUTE revocado a PUBLIC/anon. No se debe transformar en bloque todas las funciones invoker a definer.

### 7.4 Orden de implementación recomendado

1. Inventariar rutas y clientes que llaman a cada overload, incluidos los caminos sin request_id.
2. Definir contratos de escritura por operación: columnas que puede cambiar el propietario, campos generados por sistema y eventos que se crean automáticamente.
3. Crear en un entorno aislado las funciones controladas necesarias, manteniendo nombres/contratos compatibles temporalmente.
4. Probar con JWT real: llamadas válidas, owner isolation, payload inválido, repetición idempotente, DML directo bloqueado y escritura atómica del evento.
5. Solo después de migrar y verificar todos los clientes, reducir grants por tabla/columna y retirar rutas antiguas.
6. Ejecutar pruebas de regresión de la aplicación y comprobar privilegios efectivos y Security Advisor antes de cualquier despliegue.

### 7.5 Límites de esta pasada

- Se inspeccionaron definiciones SQL activas y privilegios de catálogo; no se ejecutaron requests REST con JWT real.
- No se comprobó todavía la lista completa de clientes externos/no versionados ni se probó cada ruta de la Edge Function en ejecución.
- No se cambió ningún grant, política RLS, función, trigger, dato, cron, worker, Edge Function, APK ni pairing.
- No se creó ni aplicó una migración. El cron/worker y el default de autonomía permanecen sin cambios.

**Conclusión ampliada:** el camino correcto no es revocar permisos inmediatamente ni convertir todas las RPC a SECURITY DEFINER. Primero hay que encapsular cada operación de dominio y su evento en funciones pequeñas, probarlas con JWT real y luego reducir los privilegios directos del cliente. Hasta completar eso, la autonomía debe permanecer sin activarse.


## 8. Riesgo de borrado en cascada confirmado

Se inspeccionaron las claves foráneas activas de las tablas privadas. Los resultados relevantes son:

| Tabla hija | Tabla padre | Acción al borrar el padre |
|---|---|---|
| `private.tasks` | `private.projects` | CASCADE |
| `private.project_memory_entries` | `private.projects` | CASCADE |
| `private.project_events` | `private.projects` | CASCADE |
| `private.task_events` | `private.tasks` | CASCADE |
| `private.tasks` (tareas hijas) | `private.tasks` (tarea padre) | CASCADE |
| `private.project_memory_entries` (memoria sucesora) | `private.project_memory_entries` (memoria referenciada) | SET NULL |
| `private.project_events` | `private.project_memory_entries` | SET NULL |

Authenticated tiene DELETE efectivo sobre `private.projects` y `private.project_memory_entries`, con políticas RLS owner-scoped. Por tanto, un DELETE directo de un proyecto propio puede eliminar en cascada sus tareas, memorias y eventos; un DELETE directo de una memoria puede dejar sus referencias en eventos como NULL. El borrado de una tarea también elimina sus eventos y tareas descendientes por las relaciones observadas.

Este comportamiento aumenta la prioridad de retirar el DELETE directo del cliente después de introducir operaciones explícitas y probadas de archivo/borrado. No se debe quitar el privilegio antes de identificar las funciones y pantallas que dependen de él. Tampoco se debe sustituir por un borrado lógico sin decidir primero la política de retención y recuperación.

No se ejecutó ningún DELETE ni se modificó ninguna relación. El hallazgo procede exclusivamente de la inspección de claves foráneas y privilegios efectivos.


## 9. Contraste con las rutas activas de la API y operaciones de archivo

Fecha: 2026-12-23. Se recuperó la versión activa 43 de la Edge Function `ia-personal-api` (solo lectura) y se contrastó con las funciones SQL activas.

### 9.1 Rutas de proyecto expuestas por la API

La versión activa expone:
- `GET /projects` y `POST /projects`.
- `GET /projects/{id}/context`.
- `GET /projects/{id}/tasks` y `POST /projects/{id}/tasks`.
- `POST /projects/{id}/plan`.
- `POST /projects/{id}/memory`.
- `POST /projects/{id}/memory/{memory_id}/verify`.
- `POST /projects/{id}/events`.

No se encontró una ruta `DELETE` para proyectos, entradas de memoria de proyecto o eventos. La función no contiene una llamada directa `.delete()` del cliente Supabase. Las operaciones de escritura expuestas llaman RPC; esto no prueba que no existan clientes externos o APKs/versiones antiguas.

### 9.2 Operaciones de archivo disponibles

Se encontró `public.ia_personal_archive_memory(uuid)` para memorias globales:
- SECURITY INVOKER, `search_path = ''`, EXECUTE para authenticated.
- Comprueba `auth.uid()`, bloquea la fila del propietario con `FOR UPDATE`, y establece `archived_at`/ `updated_at`.
- Es idempotente si ya estaba archivada.
- No borra físicamente la memoria.

No se encontró una función equivalente para archivar/borrar proyectos, entradas de memoria de proyecto o eventos de proyecto en el conjunto de funciones inspeccionado. Esto debe cotejarse con cualquier cliente no versionado antes de cambiar grants.

### 9.3 Consecuencia práctica

Hay una oportunidad para reducir riesgo con una migración posterior, pero no debe aplicarse todavía:
- Para `projects` y `project_memory_entries`, evaluar retirar DELETE directo a authenticated cuando se haya verificado que ningún cliente legítimo lo usa. Como la API activa no ofrece esas rutas, no se observó una dependencia de esa API; falta descartar clientes externos/no versionados.
- Para `project_events`, el borrado directo permite alterar el historial; definir primero una política de retención. La opción preferible para eventos de auditoría es no exponer borrado al cliente y conservarlos mediante funciones controladas.
- Para archivo de proyectos y memorias de proyecto, diseñar operaciones explícitas, idempotentes y owner-scoped, con política clara de retención y restauración. No convertir borrado físico en archivo lógico automáticamente sin acordar su semántica.
- Las claves foráneas CASCADE hacen especialmente importante decidir si un proyecto puede eliminarse físicamente: tal operación también elimina tareas, memorias y eventos dependientes.

### 9.4 Estado de la comprobación

- Se inspeccionó el código activo de la Edge Function versión 43 y definiciones SQL de funciones con nombres relacionados a proyectos, memorias y tareas.
- No se ejecutaron llamadas REST de escritura, DELETE, DDL, migraciones ni cambios en producción.
- No se verificaron clientes externos/no versionados ni todas las versiones históricas de la API.
- No se modificaron grants, RLS, funciones, triggers, datos, cron, worker, APK ni pairing.

**Conclusión:** el API versionado observado ya centraliza las escrituras de proyecto en RPC y no expone borrado para proyectos/memorias de proyecto/eventos. El siguiente paso es comprobar todos los clientes reales y diseñar la política de archivo/retención antes de revocar DELETE o alterar funciones.

### 10. Cotejo de clientes versionados: web, API y Android (2026-12-23)

Se revisaron los archivos completos versionados y las ramas conocidas del repositorio:

**Interfaz web privada (`supabase/functions/ia-personal-web/index.ts`, rama main; incorporada por PR #1).**
- La interfaz crea el cliente Supabase para autenticación/sesión (`createClient`) y usa `authenticatedRequest()` para llamadas HTTP autenticadas.
- Las operaciones de proyectos, memoria de proyecto, eventos, tareas y memorias se envían a la Edge Function `ia-personal-api` mediante `api(path, method, body)`; no se encontró acceso directo del navegador a `/rest/v1`, `supabase.from(...)` ni DML directo sobre las tablas auditadas.
- Se encontró una operación `delete()` en IndexedDB para borrar un registro local de operaciones pendientes; no es una solicitud DELETE a Supabase ni elimina proyectos, memorias o eventos remotos.
- La interfaz consume rutas de lectura/escritura como `/projects`, `/projects/{id}/context`, `/projects/{id}/memory`, `/projects/{id}/events`, `/projects/{id}/tasks`, `/tasks`, `/memories` y decisiones/archivo de memorias. No se encontró una acción de borrar proyectos, entradas de memoria de proyecto o eventos.
- El archivo de la interfaz está concentrado en un único `index.ts` que contiene HTML/CSS/JavaScript embebido; no se identificó un segundo archivo frontend separado en los archivos modificados por PR #1.

**API (`supabase/functions/ia-personal-api/index.ts`, rama main).**
- Se inspeccionó el archivo completo; las operaciones de las familias auditadas se ejecutan mediante llamadas `supabase.rpc(...)`.
- No se encontró `supabase.from(...)`, `DELETE FROM` ni acceso REST directo a las tablas privadas en esta Edge Function.
- Las rutas de proyecto/memoria/eventos/tareas corresponden al inventario de la sección anterior. La API no expone rutas DELETE para proyectos, memorias de proyecto o eventos.
- Esto confirma el comportamiento del código versionado actual, pero no demuestra que no existan integraciones externas, clientes antiguos fuera del repositorio o instalaciones con versiones distintas.

**Aplicación Android complementaria.**
- La ruta versionada es `android/app/src/main/java/com/iapersonal/propia/MainActivity.kt` en las ramas `feat/integracion-app-android`, `android-companion-foundation`, `android-unattended-architecture` y `android-policy-command-gate`. En `main` no está presente esa ruta.
- La actividad Android usa HTTP firmado hacia los endpoints de autenticación/vínculo y órdenes del dispositivo (`/commands/next` y `/commands/{id}/state`); no contiene referencias a `projects`, `project_memory_entries`, `project_events`, Supabase REST ni operaciones de borrado de esas tablas.
- El HEAD de `android-policy-command-gate` incorpora la compuerta de política local; sigue siendo código de una rama/PR abierto, no prueba de que esa versión esté instalada en el Motorola.
- No se puede inspeccionar desde GitHub el APK que está físicamente instalado ni identificar con certeza qué versión usa el teléfono sin obtener su versión/hash desde el propio dispositivo. Por tanto, no se da por cerrada la compatibilidad de instalaciones anteriores.

**Conclusión provisional para permisos.**
- Para los clientes web y API versionados revisados, no aparece dependencia de DML directo sobre las tablas auditadas; las escrituras pasan por RPC.
- Para las ramas Android revisadas, la aplicación complementaria no consume esas tablas.
- Esta evidencia reduce el riesgo de romper los clientes versionados al restringir DML directo, pero todavía no autoriza retirar grants: quedan pendientes la comprobación de clientes externos/no versionados, la versión exacta del APK instalado y las pruebas de regresión con JWT real en staging.
- No se retiró ningún grant, no se creó ni ejecutó una migración, no se desplegó ninguna función y no se modificó producción.
### 11. Cotejo con las Edge Functions desplegadas (solo lectura, 2026-12-23)

Se recuperó el código activo de producción desde Supabase y se comparó con los archivos de la rama main:
- `ia-personal-web`: versión desplegada 37, `verify_jwt=false`. Su HTML/JavaScript coincide funcionalmente con la versión versionada; las diferencias observadas al final del archivo son encabezados HTTP de respuesta (`content-type`, `content-disposition` y `permissions-policy`). El `delete()` encontrado sigue limitado a IndexedDB/caché local; no se encontró DELETE remoto de las tablas auditadas.
- `ia-personal-api`: versión desplegada 43, `verify_jwt=false`. El conjunto de RPC llamadas y las rutas de proyectos, tareas, memorias y propuestas coincide con el código versionado en main. No se encontró acceso `supabase.from(...)`, `DELETE FROM` ni una ruta DELETE para proyectos, memorias de proyecto o eventos.
- Se detectó una diferencia de lógica entre API desplegada y main en la herramienta meteorológica y la selección de localidades (main incluye términos adicionales de clima/amanecer/atardecer y una selección de provincia más estricta). No afecta las rutas ni las RPC de proyectos/memorias/tareas revisadas, pero confirma que main y producción no son idénticos byte por byte.
- Ambas funciones desplegadas contienen las RPC relevantes identificadas en el código versionado; no apareció una RPC exclusiva de producción para borrar proyectos, memorias de proyecto o eventos.

**Conclusión actualizada:** para las operaciones de proyectos, memorias, tareas y eventos, el código web/API versionado y el desplegado muestran el mismo patrón de acceso mediado por RPC. La diferencia de clima debe mantenerse registrada como deriva de despliegue independiente. Este cotejo no valida clientes externos ni la versión instalada del APK Android.

Consulta de producción estrictamente de lectura: no se invocaron rutas mutantes, no se desplegaron funciones y no se modificaron datos, permisos ni configuración.
### 12. Inventario del árbol completo y prototipo estático (2026-12-23)

Se consultó el árbol Git recursivo completo de `main` (72 entradas, sin truncamiento) y los árboles de las ramas de interfaz, continuidad de memoria, integración Android, arquitectura de ejecución y FCM.

**Cliente web principal y prototipo.**
- El README identifica expresamente `https://nyoaaaapshdptqiwjtpv.supabase.co/functions/v1/ia-personal-web` como la PWA privada definitiva, y aclara que la versión GitHub Pages es un primer prototipo estático, no la aplicación privada definitiva.
- La PWA privada activa es `ia-personal-web` v37. La fuente se encuentra en `supabase/functions/ia-personal-web/index.ts`; entrega el shell HTML/JS y utiliza `ia-personal-api` para proyectos, tareas, memorias, propuestas y conversaciones.
- El archivo raíz `index.html` también contiene llamadas a las mismas rutas API (proyectos, contexto, memoria de proyecto, verificación, tareas, archivo de memorias y decisiones de propuestas). No contiene `supabase.from(...)`, URL literal `/rest/v1`, ni solicitudes HTTP DELETE. El README lo clasifica como prototipo estático; no se considera evidencia de que sea el cliente definitivo en uso, pero se conserva en la matriz como cliente versionado que podría seguir siendo accesible.
- `app.js` raíz no contiene llamadas a proyectos, memorias, eventos, tareas ni Supabase. `service-worker.js` y `sw.js` solo limpian cachés del navegador; sus llamadas `caches.delete(...)` no son borrados de datos remotos.
- En la PWA privada, el `.from(` localizado corresponde a `Array.from(...)`, no a `supabase.from(...)`. Las llamadas `.delete()` localizadas afectan IndexedDB y Cache Storage, no las tablas privadas. No se encontró método HTTP DELETE en las operaciones de datos.

**Cobertura de ramas.**
- Se inspeccionaron los árboles completos de `main`, `feat/interfaz-espacio-trabajo`, `feat/interfaz-espacio-trabajo-segura`, `ui/chat-principal-menu-compacto`, `feat/integracion-app-android`, `android-companion-foundation`, `android-unattended-architecture`, `android-local-policy-foundation`, `android-policy-command-gate`, `android-fcm-receiver-design`, `feat/continuidad-memoria-por-proyecto`, `fix/aislamiento-contexto-memorias`, `docs/arquitectura-alcances-memoria` y `docs/auditoria-historial-migraciones`.
- Las ramas de interfaz conservan la PWA y la API como archivos principales; no apareció un segundo cliente JavaScript/TypeScript con acceso directo a las tablas auditadas.
- Las ramas Android que contienen `MainActivity.kt` usan el protocolo de dispositivo firmado. No aparecen referencias a `projects`, `project_memory_entries`, `project_events` ni acceso REST a esas tablas.
- En `main` no está versionado el proyecto Android; el cliente complementario existe en ramas/PRs abiertos. No se puede deducir qué APK está instalado en el teléfono.

**Matriz de compatibilidad provisional tras inventario.**
| Cliente | Operaciones auditadas | Acceso observado | Dependencia de DML directo |
|---|---|---|---|
| PWA privada desplegada v37 | proyectos, memorias, propuestas, tareas, eventos indirectos | HTTP autenticado a `ia-personal-api` | No observada |
| `ia-personal-api` desplegada v43 | escrituras de las familias auditadas | RPC PostgreSQL | No observada en el código de la función |
| `index.html` raíz / prototipo estático | rutas API equivalentes | HTTP autenticado a `ia-personal-api` | No observada; uso real no confirmado |
| Android complementario en ramas | emparejamiento y órdenes de dispositivo | HTTP firmado a `ia-device-auth` y endpoints relacionados | No aplica a las tablas auditadas |
| APK instalado / integraciones externas | no inspeccionables desde el repositorio | desconocido | No se puede descartar |

**Decisión de seguridad:** el inventario de clientes versionados ya no muestra una dependencia conocida de DML directo en las tablas de proyectos, memorias, tareas o eventos. Esto no es todavía autorización para revocar grants: se mantienen como bloqueos la verificación del APK instalado y de clientes externos, más las pruebas de regresión con JWT real en un entorno aislado. La futura migración debe seguir preservando las rutas HTTP y RPC actuales y cerrar el acceso directo de forma compatible.

Solo se leyeron árboles y archivos del repositorio. No se llamó a endpoints mutantes, no se modificó Supabase, no se cambió ningún permiso, no se creó ni ejecutó SQL y no se desplegó ni instaló una aplicación.

### 13. Disponibilidad de staging y comprobación final de privilegios (2026-12-23)

**Entornos Supabase disponibles.**
- La cuenta conectada devuelve dos proyectos: `IA Personal Propia` (`nyoaaaapshdptqiwjtpv`, ACTIVE_HEALTHY) y `Vendedor IA` (`wiltfyjewoiavcyctwca`, INACTIVE).
- No aparece un proyecto separado de staging ni ramas de desarrollo de base de datos para IA Personal Propia (la consulta de ramas devolvió una lista vacía).
- El proyecto Vendedor IA no se considera entorno de pruebas: está inactivo, no se ha comprobado que su esquema coincida y no se lo debe activar ni modificar para usarlo como laboratorio.
- Por tanto, no se ejecutarán pruebas con datos ni JWT contra producción. Tampoco se crearán proyectos nuevos ni se generarán costes sin autorización expresa.

**Revalidación de privilegios efectivos de authenticated.**
Se repitió la consulta de solo lectura usando `has_table_privilege` y `has_column_privilege` para las siete tablas privadas auditadas. Los resultados confirmaron:
- `projects`: SELECT, INSERT, UPDATE y DELETE.
- `project_memory_entries`: SELECT, INSERT, UPDATE y DELETE.
- `project_events`: SELECT, INSERT y DELETE.
- `tasks`: SELECT, INSERT y UPDATE.
- `task_events`: SELECT, INSERT y UPDATE; no DELETE.
- `memories`: SELECT, INSERT y UPDATE.
- `memory_proposals`: SELECT, INSERT y UPDATE.
- El privilegio INSERT/UPDATE de authenticated alcanza numerosas columnas internas, no solo campos editables por la interfaz. En `tasks` incluye `autonomy_enabled`, `worker_attempts`, `worker_steps`, `worker_lock_token`, `worker_lock_until`, `next_run_at`, estados y marcas de ejecución. En `memory_proposals` incluye `status`, `decided_at` y `verification_status`. En `memories` incluye `owner_id`, `archived_at` y marcas de tiempo. En `project_events` se puede insertar libremente en las columnas del evento y borrarlo.
- La membresía de roles consultada muestra `authenticator` como miembro de `anon`, `authenticated` y `service_role`; no se identificó una membresía adicional concedida a authenticated en esa consulta. El acceso real sigue dependiendo del rol JWT asumido por PostgREST y de sus grants efectivos.
- `public` tiene USAGE para anon y authenticated. Esto no expone por sí solo las tablas del esquema privado, pero confirma que la exposición de funciones públicas debe revisarse por separado.
- Esta consulta confirma privilegios efectivos en el catálogo, no demuestra por sí sola qué rutas PostgREST están expuestas, ni sustituye las pruebas con JWT real.

**Matriz de pruebas obligatoria para un staging futuro.**
1. Autenticación: ejecutar con dos usuarios JWT reales y verificar que cada uno solo lee/modifica sus propios registros; probar JWT ausente, expirado y rol anon.
2. Contratos API: probar creación simple y de proyecto, actualización de plan, memoria de proyecto, verificación, eventos, tareas, cambio de estado, archivo de memoria y decisión de propuestas; cubrir variantes con y sin `request_id`.
3. Idempotencia: repetir cada request con misma clave y mismo payload; repetir clave con payload distinto y comprobar rechazo sin efectos parciales.
4. DML directo: intentar INSERT/UPDATE/DELETE vía PostgREST en cada tabla; verificar que las operaciones reservadas a RPC sean denegadas, incluidas modificaciones de campos internos, autonomía, estado de propuestas y eventos.
5. Atomicidad: forzar errores entre cambio de dominio y evento asociado; confirmar rollback completo y ausencia de eventos huérfanos.
6. Auditoría: comprobar que el cliente no pueda fabricar, modificar o borrar eventos protegidos ni crear una falsa constancia de consentimiento.
7. Autonomía: confirmar que toda tarea nueva nace deshabilitada; el cliente no puede activar ni alterar campos internos; consentimiento y revocación son operaciones explícitas, idempotentes y registradas por mecanismo protegido.
8. Worker: con worker deshabilitado, no reclama tareas; con consentimiento de prueba, solo reclama la tarea autorizada; pausa/revocación/expiración impiden el paso siguiente; leases expirados, reintentos y concurrencia no duplican efectos.
9. Regresión: ejecutar la suite Android/web/API, comparar conteos y relaciones antes/después, verificar permisos y revisar Security Advisor.

**Secuencia segura cuando exista staging.**
A. Clonar/restaurar esquema y funciones a un entorno aislado, sin copiar datos personales innecesarios; configurar secretos de prueba separados.  
B. Crear dos identidades de prueba y obtener JWT reales por Auth; nunca pegar tokens en documentación ni GitHub.  
C. Implementar primero RPC de dominio compatibles y probarlas sin retirar grants.  
D. Migrar los clientes/rutas a las RPC controladas y ejecutar regresión completa.  
E. En una migración separada, retirar DML directo y permisos sobre columnas internas, comprobar grants efectivos y repetir todas las pruebas.  
F. Solo después de revisión y aprobación explícita, planificar despliegue a producción con backup, rollback y ventana de mantenimiento.

**Bloqueo actual:** no hay staging disponible; por ello no se ejecutaron requests REST de prueba, no se crearon usuarios de prueba y no se cambió ningún permiso. No se ejecutó DDL/DML, no se desplegó, no se tocó el cron ni el worker. El default actual de autonomía permanece sin cambios y el cron sigue inactivo.

**Conclusión:** la auditoría de grants ya identifica con precisión la superficie de escritura directa y los campos internos expuestos a authenticated. El siguiente paso no es aplicar REVOKE sobre producción: es disponer de staging real y validar allí las RPC de compatibilidad con JWT real.

### 14. Inventario individual de RPC escritoras y dependencias de privilegios (2026-12-23)

Se recuperaron las definiciones activas completas desde `pg_get_functiondef` y se cotejaron `prosecdef`, `search_path` y EXECUTE efectivo para `authenticated` y `anon`. La clasificación siguiente describe funciones presentes en producción; no constituye una propuesta de ejecutar cambios sobre ellas.

**14.1 RPC de dominio SECURITY INVOKER ejecutables por authenticated**
Todas las funciones siguientes tienen `search_path = ''`, comprueban `auth.uid()` y/o el propietario de los registros según su operación. Al ser INVOKER, sus escrituras dependen de los grants efectivos del rol que realiza la llamada.

| Función / firma | Escrituras principales | Control relevante / dependencia |
|---|---|---|
| `ia_personal_create_project(text,text,text)` | INSERT projects | Asigna owner desde auth.uid; valida slug/nombre/descripción. |
| `ia_personal_update_project_plan(uuid,text,text)` | UPDATE projects; INSERT project_events | Owner-scoped; variante sin request_id no es idempotente. |
| `ia_personal_update_project_plan(uuid,text,text,uuid)` | UPDATE projects; INSERT project_events | Bloqueo de fila y validación de request_id/payload. |
| `ia_personal_add_project_memory(...)` | INSERT project_memory_entries; INSERT project_events | Owner/project check, límites y deduplicación; variante base. |
| `ia_personal_create_project_memory_proposals(uuid,jsonb)` | INSERT project_memory_entries; INSERT project_events | Deriva proyecto de conversación propia; limita y valida propuestas. |
| `ia_personal_set_project_memory_verification(uuid,text)` | UPDATE project_memory_entries; INSERT project_events | Owner-scoped y allowlist; variante sin request_id. |
| `ia_personal_set_project_memory_verification(uuid,text,uuid)` | UPDATE project_memory_entries; INSERT project_events | Bloquea fila y comprueba evento/request_id para idempotencia. |
| `ia_personal_log_project_event(...)` (dos sobrecargas) | INSERT project_events | Owner/proyecto y tipos permitidos; una variante acepta request_id. |
| `ia_personal_create_task(...)` | INSERT tasks; INSERT task_events | Asigna owner desde auth.uid; crea evento dentro de la misma transacción. |
| `ia_personal_create_project_task(...)` | INSERT tasks; INSERT task_events; INSERT project_events | Verifica proyecto activo del propietario. |
| `ia_personal_set_task_status(...)` (dos sobrecargas) | UPDATE tasks; INSERT task_events; INSERT project_events opcional | Owner-scoped, control de transición y bloqueo; variante con request_id es idempotente. |
| `ia_personal_archive_memory(uuid)` | UPDATE memories | Owner-scoped, FOR UPDATE e idempotente al archivar. |
| `ia_personal_create_memory_proposals(uuid,jsonb)` | INSERT memory_proposals | Comprueba conversación propia, limita a tres propuestas y deduplica. |
| `ia_personal_decide_memory_proposal(uuid,text)` | UPDATE memory_proposals; INSERT memories si aprueba | Owner-scoped, bloquea fila, limita decisión y es idempotente para misma decisión. |

La consulta de catálogo confirmó EXECUTE para authenticated y no para anon en estas funciones. Los cuerpos revisados no aceptan un owner_id como autoridad: obtienen la identidad mediante auth.uid() y validan pertenencia. Esto es positivo, pero no elimina el riesgo de DML directo descrito en secciones anteriores.

**14.2 Wrappers SECURITY DEFINER existentes**
Se recuperaron cuatro wrappers idempotentes de usuario:
- `ia_personal_create_conversation_idempotent(uuid,text,uuid)`
- `ia_personal_create_project_idempotent(uuid,text,text,text)`
- `ia_personal_create_project_task_idempotent(uuid,uuid,text,text,smallint,timestamp with time zone)`
- `ia_personal_create_task_idempotent(uuid,text,text,smallint,timestamp with time zone)`

Los cuatro tienen `search_path = ''`, EXECUTE para authenticated y no para anon; exigen auth.uid() y request_id, vinculan la clave al tipo de operación y payload, bloquean la fila de idempotencia y guardan la respuesta. Los wrappers de proyecto/tareas llaman a funciones base SECURITY INVOKER. En una llamada anidada, el contexto efectivo de privilegios sigue siendo el del SECURITY DEFINER externo, mientras auth.uid() continúa representando al usuario JWT; por eso estas rutas pueden funcionar sin conceder al cliente los mismos privilegios que necesita una llamada directa a la función base. Este comportamiento debe verificarse con JWT real en staging antes de apoyarse en él para retirar grants.

**14.3 Funciones internas del worker**
- `ia_personal_worker_claim_task()`: SECURITY DEFINER, search_path vacío, no ejecutable por authenticated/anon; reclama una tarea elegible y actualiza estado/lease.
- `ia_personal_worker_finish_step(...)`: SECURITY DEFINER, search_path vacío, no ejecutable por authenticated/anon; valida lock token/lease, actualiza tarea y agrega task_event.
- `ia_personal_worker_validate_secret(text)`: SECURITY DEFINER, search_path vacío, no ejecutable por authenticated/anon; compara candidato con secreto guardado en Vault.
Estas funciones deben permanecer separadas de la interfaz de usuario. La revisión de grants no autoriza habilitar el cron ni ampliar el worker.

**14.4 Dependencias que impiden un REVOKE inmediato**
- Las RPC INVOKER de dominio escriben en varias tablas en una sola transacción. Retirar INSERT/UPDATE de una tabla puede romper también el evento asociado, aunque el cambio principal esté permitido.
- Los wrappers idempotentes solo cubren algunas operaciones de creación. Varias rutas activas siguen usando sobrecargas base sin request_id; no se puede asumir que todos los flujos están protegidos por wrappers.
- Las operaciones de memoria/propuestas y memoria de proyecto carecen de wrapper idempotente general equivalente para todas sus variantes.
- Las operaciones de evento genérico no deben convertirse en un canal libre de inserción una vez que se proteja la tabla: deben conservar allowlists y comprobar el recurso propietario.
- Los permisos amplios actuales también permiten DML directo sobre columnas internas, de modo que proteger únicamente las RPC no elimina la superficie de acceso directo.

**14.5 Estrategia refinada por operación**
1. Mantener temporalmente las funciones base INVOKER y sus firmas actuales mientras se diseñan entradas RPC controladas y compatibilidad para cada ruta.
2. Para cada operación, decidir si la entrada pública debe ser INVOKER con grants de columna mínimos o una función privilegiada pequeña. No convertir todas las funciones a DEFINER en bloque.
3. Cuando se requiera DEFINER, exigir auth.uid() no nulo, owner checks por cada UUID, payload/estado estrictos, search_path vacío, objetos cualificados, EXECUTE revocado a PUBLIC/anon y pruebas negativas de llamadas cruzadas.
4. Evitar que una función privilegiada acepte owner_id del cliente o se convierta en un proxy SQL genérico.
5. Mantener lectura separada de escritura y no alterar funciones del worker en la misma migración que el endurecimiento de escrituras de usuario.
6. Retirar DML directo por familia de tablas solo después de demostrar que todas las rutas legítimas, incluidas las que no tienen request_id, funcionan a través de la interfaz controlada.

**14.6 Límites y estado**
- Se inspeccionaron definiciones y ACL desde catálogos en modo solo lectura; no se ejecutaron las RPC.
- No se probaron nested calls con JWT real porque no existe staging disponible.
- No se modificó ninguna función, grant, política, tabla, dato, migración, Edge Function ni cron.
- El cron del worker sigue inactivo; el default de autonomía no fue modificado.

**Conclusión:** queda identificado el inventario de funciones que realmente dependen de los grants amplios. La migración futura debe construirse operación por operación y mantener compatibilidad con las rutas HTTP existentes; no es seguro aplicar un REVOKE global ni convertir todas las funciones INVOKER a DEFINER.

### 15. Revisión específica de eventos genéricos y límites de su valor probatorio (2026-12-23)

Se recuperaron las dos sobrecargas activas de `ia_personal_log_project_event`:

- La variante sin `request_id` exige usuario autenticado, comprueba que el proyecto pertenezca a auth.uid(), valida el tipo contra una lista cerrada (`created`, `decision`, `change`, `milestone`, `test`, `deployment`, `error`, `pause`, `resume`, `note`), limita longitudes e inserta el evento con owner_id derivado del JWT.
- La variante con `request_id` agrega idempotencia por owner/proyecto/clave y compara tipo, título, detalle, memoria relacionada y referencia cuando la clave ya existe.
- Ambas son SECURITY INVOKER, `search_path = ''`, EXECUTE para authenticated y no para anon.

**Riesgo semántico, no una omisión del control de propietario:** el propietario puede registrar mediante la RPC un evento libre dentro de su propio proyecto, incluso con tipos cuyo nombre parece indicar una operación relevante (por ejemplo `deployment`, `decision` o `test`). La allowlist limita vocabulario, pero no demuestra que el despliegue, decisión o prueba haya ocurrido realmente. Un usuario también puede suministrar título, detalle y referencia elegidos por él. Sumado al INSERT/DELETE directo ya confirmado sobre `project_events`, estos registros no son evidencia inmutable ni prueba de autorización, ejecución o consentimiento.

**Decisión de diseño:** conservar esta RPC como bitácora narrativa/operativa si la interfaz la necesita, pero separar cualquier auditoría de seguridad o consentimiento en una estructura protegida, escrita solo por operaciones privilegiadas específicas y con campos estructurados (actor, acción, recurso, versión de política, resultado, fecha y clave de idempotencia). No reutilizar el evento genérico como registro de consentimiento. No bloquear ni cambiar la RPC actual hasta cubrir los clientes y probar compatibilidad en staging.

No se ejecutaron llamadas de escritura ni se modificaron funciones, grants o datos.



## 16. Diseño propuesto: consentimiento explícito y auditoría de seguridad (no implementado)

Fecha: 2026-12-23. Esta sección propone una futura estructura; no es una migración ni una descripción del estado ya desplegado. Se contrastó con el catálogo activo de Supabase, las migraciones registradas y las migraciones Android versionadas.

### 16.1 Estado existente confirmado

- El esquema `private` existe y contiene las tablas de workspace, tareas, memorias, conversaciones y canal Android.
- No se encontraron tablas existentes con nombres o función identificable de consentimientos/autorizaciones o auditoría de seguridad, ni RPCs públicas con nombres de consentimiento/auditoría.
- Las tablas `private.paired_devices`, `private.device_commands`, `private.device_pairing_sessions`, `private.device_request_nonces` y `private.device_enroll_rate_limits` tienen privilegios de tabla reservados a `service_role`; authenticated no tiene acceso directo a ellas.
- El esquema `private` concede actualmente USAGE a authenticated. Esto no concede por sí mismo acceso a tablas: los permisos efectivos se controlan por tabla y función.
- El canal de comandos Android ya aplica una separación útil: las funciones administrativas/cola se ejecutan solo desde Edge Functions con `service_role`; el servidor verifica dispositivo, firma, nonce, lease y transiciones. La política local Android del PR #10/#11 es una capa distinta y debe seguir siendo autoridad para permitir la ejecución en el teléfono.
- El historial de migraciones activo incluye la preparación del worker autónomo, pero no hay estructura específica de consentimiento por tarea. El cron/worker continúa sujeto a las observaciones anteriores; esta propuesta no lo habilita.

### 16.2 Separación de responsabilidades

Se recomienda no reutilizar `project_events` ni `task_events` como registro de consentimiento o evidencia de seguridad. Mantener tres capas distintas:

1. **Historial funcional:** notas y eventos ordinarios del proyecto/tarea, útiles para la interfaz pero no probatorios.
2. **Consentimiento vigente:** estado estructurado de la autorización, con alcance exacto, recurso, acciones permitidas, versión de política, vigencia y revocación.
3. **Auditoría de seguridad:** eventos estructurados de concesión, revocación, rechazo, expiración, ejecución y resultado. Se escriben en la misma transacción que el cambio protegido y no se ofrecen operaciones directas de edición/borrado al cliente.

La auditoría debe describirse como append-only frente a los roles de aplicación, no como inmutable frente a propietarios de base de datos o administradores privilegiados. Para evidencia más fuerte en el futuro se podría exportar periódicamente un digest firmado a un destino externo independiente; no forma parte de esta etapa.

### 16.3 Tablas propuestas

**A. `private.execution_consents` — una fila por concesión/versionado de autorización**

Campos propuestos:
- `id uuid primary key`.
- `owner_id uuid not null references auth.users(id)`, asignado siempre desde `auth.uid()` en la RPC, nunca aceptado como identidad confiable desde el cliente.
- `scope_type text not null`, inicialmente allowlist cerrada: `task_autonomy` y `device_remote_execution`; no usar un permiso global ambiguo.
- `resource_id uuid not null`, referido al ID de tarea o dispositivo según el scope. Validar existencia y propietario contra la tabla correspondiente.
- `allowed_actions text[] not null`, conjunto no vacío y validado contra allowlist distinta para cada scope. No aceptar comodines, SQL, nombres de paquetes arbitrarios ni acciones libres.
- `policy_version text not null`, versión explícita de las reglas aceptadas.
- `status text not null`, valores limitados a `active`, `revoked`, `expired`.
- `granted_at timestamptz not null`, `expires_at timestamptz`, `revoked_at timestamptz`.
- `request_id uuid not null` para idempotencia, `created_at timestamptz not null`.
- Restricciones: coherencia status/revoked_at; expiración posterior a concesión; longitud/tamaño de allowed_actions limitado; índices por (owner_id, scope_type, resource_id, status) y expiración.
- Índice único parcial para impedir más de una concesión activa por owner/scope/recurso. Una nueva concesión crea una nueva versión; no sobrescribe la historia de la anterior.

**B. `private.security_audit_events` — registro de sucesos protegidos**

Campos propuestos:
- `id uuid primary key`, `owner_id uuid not null`, `consent_id uuid null`, `actor_type text not null` (`owner`, `service`, `device`, `worker`), `actor_id uuid null`.
- `event_type text not null`: allowlist inicial `consent_granted`, `consent_revoked`, `consent_expired`, `action_authorized`, `action_denied`, `action_started`, `action_completed`, `action_failed`, `device_policy_blocked`.
- `resource_type text not null`, `resource_id uuid not null`, `policy_version text`, `action_name text`, `outcome text not null`, `reason_code text`, `idempotency_key uuid`, `occurred_at timestamptz not null`, `details jsonb not null default '{}'`.
- Validar tamaño y forma de details; no guardar tokens, firmas, secretos, contenido privado de mensajes ni payloads completos de comandos. Solo metadatos mínimos y códigos de resultado.
- Índices por (owner_id, occurred_at desc), (resource_type, resource_id, occurred_at desc) y clave idempotente cuando corresponda.
- Sin UPDATE/DELETE para authenticated, anon ni roles de aplicación ordinarios. Escritura solo por RPCs privilegiadas acotadas/service_role. Lectura del propietario mediante RPC owner-scoped que devuelve campos filtrados; no conceder SELECT directo a authenticated por defecto.

### 16.4 RPCs controladas propuestas

1. `ia_personal_grant_execution_consent(...)`: SECURITY DEFINER solo si es necesario para escribir tablas sin grants directos; `search_path = ''`, objetos cualificados, EXECUTE revocado a PUBLIC/anon, identidad desde `auth.uid()`, validación de propietario/recurso/scope/acciones/versión/expiración y request_id idempotente. Inserta concesión y evento `consent_granted` en una sola transacción.
2. `ia_personal_revoke_execution_consent(consent_id, request_id)`: bloquea la concesión, verifica propietario y estado, marca revocada una sola vez y agrega `consent_revoked` en la misma transacción. Debe cancelar o invalidar trabajo pendiente relacionado donde corresponda; no basta con cambiar una bandera.
3. `ia_personal_list_execution_consents(...)` y `ia_personal_list_security_audit(...)`: lectura owner-scoped, paginada y con campos mínimos. No revelar recursos de otro propietario.
4. Para el worker: validación de consentimiento vigente dentro del mismo flujo privilegiado que reclama cada tarea y justo antes de cada paso con efecto. No confiar en un booleano `autonomy_enabled` editable por el cliente como consentimiento. El consentimiento debe estar activo, no vencido, corresponder a esa tarea y cubrir la acción concreta. Revocar debe impedir nuevos claims y hacer que el siguiente chequeo de paso rechace la ejecución.
5. Para Android: el backend puede registrar autorización de cuenta/dispositivo y auditar órdenes, pero nunca emitir una autorización que amplíe la política local. La app Android comprueba localmente la política cifrada en Keystore, acción por acción y justo antes de ejecutar. Una política local pausada/revocada bloquea aunque el servidor diga que el comando está permitido. La revocación de emparejamiento del dispositivo sigue siendo independiente y conserva su flujo actual.

### 16.5 Reglas de seguridad y límites

- Consentimiento separado por finalidad: permitir control remoto del teléfono no concede autonomía del worker; autorizar una tarea no concede acceso al dispositivo.
- Acciones permitidas explícitas, versionadas y limitadas; no aceptar `*`, comodines o permisos implícitos.
- Por defecto sin consentimiento y sin ejecución autónoma. No inferir consentimiento del uso de la app, de un evento narrativo ni de `autonomy_enabled=true`.
- Toda concesión/revocación y todo resultado de ejecución protegido debe tener request_id/idempotencia y evento correlacionado.
- Las operaciones de concesión y revocación deben ser atómicas con su evento; las acciones externas deben registrar por separado autorización, inicio y resultado para no afirmar que se completó cuando solo se encoló o inició.
- RLS/ACL: tablas sin grants a anon/authenticated; no depender solo de RLS. Si se habilita RLS, políticas explícitas y coherentes con el acceso exclusivo por funciones privilegiadas. Funciones SECURITY DEFINER mínimas, sin SQL dinámico innecesario, con validación de owner y EXECUTE restringido.
- No guardar secretos, tokens de sesión, claves privadas, datos sensibles ni contenido de conversaciones en details.
- El propietario de la base de datos/administrador conserva capacidad técnica de alterar datos; por eso no prometer inmutabilidad absoluta.
- No introducir una dependencia de un proyecto Supabase adicional ni una rama con coste sin aprobación explícita. El entorno aislado debe resolverse primero con una alternativa sin coste o con autorización de coste antes de crear una rama/proyecto.

### 16.6 Matriz de pruebas obligatoria antes de migrar

- Dos usuarios reales con JWT: propietario válido y usuario ajeno; comprobar lectura/escritura cruzada denegada.
- Concesión: scope válido, recurso propio, allowlist válida, policy_version conocida, expiración válida; rechazar scope/acción desconocidos, comodines, resource_id ajeno y payload sobredimensionado.
- Idempotencia: misma request_id y mismo payload devuelve mismo resultado; mismo request_id con payload distinto falla.
- Revocación: solo propietario, idempotente, evento único; bloquea claim nuevo y siguiente paso del worker.
- Auditoría: authenticated/anon no pueden insertar, actualizar ni borrar directamente; solo RPC autorizada puede escribir; el propietario solo consulta su historial filtrado.
- Atomicidad: si falla el evento, no queda concedido/revocado el consentimiento; si falla el cambio de estado, no queda un evento que afirme éxito.
- Carrera: revocación concurrente con claim/ejecución; no se inicia un nuevo paso tras revocación confirmada.
- Android: política local desactivada, pausada, revocada, corrupta o sin acción seleccionada siempre bloquea; servidor no puede ampliar allowlist local.
- Worker: `autonomy_enabled` sin consentimiento vigente no ejecuta; consentimiento vigente sin flag/tarea elegible tampoco ejecuta; validar consentimiento en claim y antes de cada efecto.
- Regresión: pairing ECDSA, nonce/replay protection, lease, cola de comandos y estados actuales no se rompen.

### 16.7 Secuencia de implementación recomendada

1. Resolver un entorno aislado de pruebas sin coste adicional o conseguir aprobación explícita antes de generar coste.
2. Cerrar inventario de rutas/consumidores actuales y contratos JWT.
3. Preparar migración nueva y separada, primero para las tablas y constraints, sin tocar tablas existentes.
4. Implementar RPCs de grant/revoke/list con tests SQL y JWT real; revisar SECURITY DEFINER y privilegios efectivos.
5. Conectar primero consentimiento explícito por tarea y mantener worker/cron apagados hasta completar pruebas.
6. Integrar auditoría del canal Android sin cambiar el protocolo de pairing ni la verificación ECDSA; probar política local en Android antes de permitir autoejecución.
7. Reducir grants de columnas sensibles solo después de migrar y probar cada cliente.
8. Desplegar por etapas con rollback definido y verificación posterior.

**Estado:** propuesta documental solamente. No se ejecutó DDL/DML, no se creó migración, tabla, función ni política; no se modificaron grants/RLS, worker, cron, Edge Functions, APK, pairing o datos de producción. No se creó rama/proyecto Supabase ni se generó coste.


## 17. Estrategia de pruebas sin crear infraestructura ni generar gastos

Fecha: 2026-12-23. Revisión complementaria de los archivos versionados en la rama auditada. Esta sección define una vía de validación local/CI; no ejecuta pruebas contra Supabase ni crea infraestructura.

### 17.1 Hallazgo sobre el worker y el canal Android

- En el árbol versionado de `supabase/functions` de esta rama aparecen `ia-personal-api`, `ia-personal-web`, `ia-device-auth`, `ia-device-command-admin`, `ia-device-enroll` y `ia-device-pairing-admin`; no aparece una función `ia-personal-worker` versionada.
- El archivo versionado `supabase/functions/ia-device-auth/index.ts` declara capacidades `manual_command_polling` y `local_confirmation`; el endpoint `/commands/next` llama a `ia_personal_claim_device_command` y devuelve `requires_confirmation`. Por lo tanto, el código fuente auditado aquí todavía describe consulta manual y confirmación local; no implementa recepción FCM ni recepción de órdenes en segundo plano.
- La existencia del worker v2 activo en el proyecto Supabase se observó en la auditoría de despliegue anterior, pero su fuente desplegada no está presente en este árbol de GitHub. No debe afirmarse que la versión desplegada y el código versionado son idénticos. Antes de modificar el worker hay que recuperar y comparar su código desplegado con una fuente versionada revisable.
- Consecuencia: las pruebas de consentimiento de autonomía no pueden considerarse completas hasta que se disponga del código exacto del worker desplegado y de sus rutas/contratos. No se debe inferir el comportamiento del worker a partir de la API PWA ni de los RPC de tareas.

### 17.2 Vía gratuita preferida: pruebas aisladas en GitHub Actions existente

Aprovechar el flujo de validación PR existente y su runner efímero, sin conectar el job a Supabase ni a servicios externos:

1. Añadir un job separado que use PostgreSQL como servicio efímero dentro del propio runner de GitHub Actions. La base se crea para el job y se destruye al terminar; no es una rama ni proyecto Supabase.
2. Crear únicamente roles/esquemas/funciones mínimas de compatibilidad para el test (`auth.users`, `auth.uid()`, `private`, roles `anon`, `authenticated`, `service_role`) y datos sintéticos. El helper `auth.uid()` debe leer el claim JWT simulado de la sesión SQL; no se usarán tokens reales ni datos de producción.
3. Aplicar solo el esquema mínimo requerido por las pruebas de consentimiento y las funciones bajo prueba, no todas las migraciones históricas divergentes.
4. Ejecutar las pruebas con dos identidades sintéticas, cambiando el claim por transacción y usando `SET LOCAL ROLE authenticated`/roles de prueba cuando corresponda. Verificar acceso cruzado, idempotencia, revocación, permisos directos y atomicidad.
5. Ejecutar una segunda batería como `anon` y `service_role` para comprobar denegaciones y operaciones privilegiadas.
6. Destruir el servicio al finalizar; no persistir dumps, credenciales ni datos. No conectar secretos de Supabase a este job.

Límites de esta vía:
- Sirve para sintaxis SQL, constraints, lógica de RPC, aislamiento por owner y matriz de privilegios simulada.
- No sustituye pruebas con JWT real de Supabase, Auth real, RLS/roles efectivos del proyecto ni integración Edge Function. Esas pruebas quedan pendientes hasta que exista un entorno aislado sin coste adicional o una vía autorizada.
- Los minutos de GitHub Actions están sujetos a los límites y cuotas del plan/repositorio. No se habilitarán workflows repetitivos ni matrices costosas; se ejecutará bajo demanda o solo para cambios relevantes, y se detendrá si la plataforma informa que puede generar cargos.
- No usar un proyecto Supabase existente como staging: el proyecto activo es producción y el proyecto Vendedor IA inactivo no está certificado como entorno de pruebas.

### 17.3 Pruebas locales sin servicios externos

Como alternativa adicional, el desarrollador puede ejecutar el mismo conjunto en PostgreSQL local instalado, con Docker/Podman ya disponible o un contenedor local efímero. No se requiere instalar nada en el Motorola. No se solicitará al usuario abrir pantallas, crear proyectos ni pegar credenciales. Si el entorno de ejecución disponible no tiene PostgreSQL/Docker, no se afirmará que las pruebas se ejecutaron.

### 17.4 Criterios de aceptación para el primer job

- PostgreSQL arranca limpio y el test crea su propio esquema de fixtures.
- La migración candidata se aplica dos veces solo si está diseñada explícitamente para ser idempotente; de lo contrario, se prueba una aplicación y se valida el rechazo de una segunda.
- Propietario A no puede leer, conceder ni revocar autorizaciones de B.
- Cliente `authenticated` no puede insertar/editar/borrar directamente tablas privadas de consentimiento/auditoría.
- `anon` no puede ejecutar RPC de consentimiento.
- Repetir request_id con igual payload no duplica; cambiar payload con mismo request_id falla.
- Revocar consentimiento bloquea cualquier claim/paso posterior.
- Evento de auditoría y cambio de consentimiento son atómicos.
- `autonomy_enabled` sin consentimiento vigente no habilita ejecución.
- El test demuestra que no se llama a Supabase, no consume secretos ni modifica producción.

### 17.5 Estado

La estrategia de pruebas está documentada, no implementada. No se añadió workflow, script, fixture ni migración; no se ejecutó PostgreSQL local ni GitHub Actions en esta etapa; no se ejecutaron llamadas de escritura a Supabase, no se crearon ramas/proyectos/servicios y no se generaron cargos. El siguiente paso técnico seguro es preparar un test harness aislado y revisar su SQL/fixtures antes de conectarlo a CI. La verificación con JWT real queda explícitamente fuera del alcance del harness simulado.


## 18. Contrato de separación entre consentimiento de tareas y del dispositivo

Fecha: 2026-12-23. Contrato de integración derivado de la revisión del arnés aislado del PR #13. Es una especificación de autorización; no implica que el worker ni la recepción Android en segundo plano estén habilitados.

### 18.1 Identidad exacta del recurso

- Scope `task_autonomy`: `resource_id` debe ser el UUID de una tarea concreta, propiedad del usuario que concede el consentimiento. No representa todos los proyectos ni todas las tareas.
- Scope `device_remote_execution`: `resource_id` debe ser el UUID de un dispositivo emparejado concreto, propiedad del mismo usuario. No representa todos sus dispositivos ni una sesión genérica.
- En ambos casos, la acción debe pertenecer a la allowlist del scope correspondiente. No se admiten comodines ni permisos heredados entre recursos.

### 18.2 Regla de intersección de permisos

La autorización efectiva exige que todas las capas aplicables permitan la misma acción:

1. **Identidad y propiedad:** usuario autenticado, recurso existente y perteneciente al propietario; dispositivo emparejado activo cuando corresponda.
2. **Consentimiento remoto del servidor:** scope, resource_id y acción exactos, consentimiento activo y dentro de vigencia; orden válida, firmada, no repetida y con lease vigente.
3. **Política local Android:** para una acción en el teléfono, la política cifrada protegida por Android Keystore debe permitir esa acción en ese dispositivo en el momento de ejecución.
4. **Comprobación final:** volver a validar las condiciones sensibles inmediatamente antes del efecto; una pausa o revocación local debe bloquear la ejecución aunque el servidor todavía conserve un consentimiento activo.

El servidor nunca puede ampliar la allowlist local. La política local no concede por sí sola permiso para que el worker ejecute tareas. La autorización efectiva es la intersección de las capas, nunca la unión.

### 18.3 Prohibición de autorización cruzada

- Un consentimiento `task_autonomy` no autoriza `open_whatsapp`, `open_chrome`, `open_camera` ni `show_alarms`.
- Un consentimiento `device_remote_execution` no autoriza `plan_task` ni `update_task_status`.
- Un consentimiento de un dispositivo no habilita otro dispositivo del mismo propietario.
- Una acción incluida en el consentimiento no habilita otras acciones del mismo scope.
- `autonomy_enabled`, una orden encolada o un evento narrativo no sustituyen el consentimiento explícito.

### 18.4 Revocación y carreras

- La revocación del consentimiento de tarea debe impedir nuevos claims y pasos posteriores de esa tarea; el worker debe verificar el permiso tanto al reclamar como antes de cada paso con efecto.
- La revocación del consentimiento del dispositivo debe impedir que el servidor emita o mantenga autorizable una orden nueva para ese dispositivo. Android debe volver a comprobar su política local justo antes de ejecutar.
- La pausa o revocación local Android bloquea de inmediato la ejecución local, aunque el servidor no haya recibido todavía la actualización.
- Los estados deben distinguir orden encolada, recibida, bloqueada, iniciada y completada. No inferir finalización por el mero hecho de abrir una aplicación.
- La resolución de una carrera entre revocación y ejecución debe ser conservadora: si no puede demostrarse que el permiso seguía vigente en la comprobación final, no iniciar el efecto.

### 18.5 Cobertura añadida al arnés aislado

El PR #13 incorpora casos sintéticos para comprobar:
- El consentimiento de tarea no satisface una consulta de consentimiento de dispositivo.
- El consentimiento de dispositivo no satisface una consulta de autonomía de tarea.
- El consentimiento de dispositivo solo autoriza el UUID de dispositivo exacto.
- Una acción ausente de la lista concedida se rechaza.
- Se corrigió además el uso de una variable de `psql` dentro de un bloque `DO`: el valor se transfiere antes a una variable de sesión y el bloque PL/pgSQL lo lee mediante `current_setting`.
- Se corrigieron los delimitadores de los bloques PL/pgSQL a `DO $ ... $;` y se añadió una aserción para comprobar que el reintento idempotente no duplica el evento de auditoría de concesión.

Estas comprobaciones son revisión estática del archivo SQL hasta que el arnés se ejecute en PostgreSQL efímero. No prueban todavía JWT/Auth/RLS reales, el worker desplegado ni la integración Android.

### 18.6 Atomicidad de consentimiento y auditoría

La concesión y su evento de auditoría deben confirmar o revertirse juntos en una misma transacción. La revocación debe insertar el evento y actualizar el consentimiento dentro de la misma transacción. Un fallo en cualquiera de las dos escrituras debe dejar el estado previo intacto.

El arnés incorpora triggers de inyección de fallos, limitados al entorno sintético:
- Fuerza un error al insertar el evento de concesión y comprueba que no quede ni consentimiento ni auditoría parcial.
- Fuerza un error al actualizar el consentimiento durante la revocación y comprueba que el consentimiento siga activo y no quede evento de revocación parcial.
- Los bloques de prueba verifican el mensaje específico del fallo inyectado para evitar falsos positivos por una excepción provocada por la propia prueba.

Los reintentos también verifican invariantes:
- Un reintento de concesión solo devuelve el consentimiento existente si existe el evento `consent_granted` correspondiente, con actor, recurso y huella coincidentes.
- Un reintento de revocación solo se considera exitoso si el evento `consent_revoked` coincide y el consentimiento ya está efectivamente revocado.
- Si auditoría y estado divergen, se devuelve un error de integridad en vez de declarar éxito.

Todo lo anterior sigue siendo un arnés sintético sin ejecución real. La atomicidad de una llamada RPC se apoya en la transacción PostgreSQL que envuelve la función; la prueba de fallos debe ejecutarse en PostgreSQL antes de aprobar el diseño.

### 18.7 Revocaciones concurrentes e idempotencia bajo bloqueo

El arnés amplía la prueba a dos conexiones PostgreSQL independientes que intentan revocar simultáneamente el mismo consentimiento con el mismo request_id y la misma huella:
- La primera transacción obtiene el bloqueo de fila y se demora deliberadamente durante la actualización.
- La segunda conexión llega mientras la primera mantiene el bloqueo.
- Ambas llamadas deben terminar correctamente; el consentimiento debe quedar revocado y debe existir exactamente un evento de auditoría para esa clave.
- La ruta de conflicto posterior al bloqueo valida actor, resultado, consentimiento y estado revocado antes de aceptar el reintento.

La prueba se ejecuta en el servicio PostgreSQL efímero del workflow manual del PR #13. No se ejecutó todavía: el workflow permanece manual y no se inició para evitar consumo de minutos sin autorización.

**Límite importante:** esta prueba demuestra serialización de dos revocaciones idénticas en PostgreSQL; no demuestra aún que dos órdenes Android simultáneas, un claim del worker o un efecto externo queden cancelados en una carrera real. El worker sigue inactivo y la recepción Android en segundo plano no está implementada. Antes de habilitar cualquiera de ellos será necesario integrar y probar el gate de consentimiento en el claim y una comprobación final antes del efecto, con política local Android como autoridad independiente.




## 19. Integración del consentimiento con el canal real de órdenes Android

Fecha: 2026-12-23. Revisión de solo lectura de las definiciones desplegadas de `ia_personal_claim_device_command`, `ia_personal_set_device_command_state`, `ia_personal_enqueue_device_command` y Edge Function `ia-device-auth`.

### 19.1 Brecha verificada en producción

- `ia_personal_claim_device_command` verifica que el dispositivo esté activo, selecciona órdenes vigentes y reclama una orden mediante `FOR UPDATE SKIP LOCKED`. No consulta `execution_consents`, ni valida scope, recurso o acción.
- El claim actual cambia la orden a `awaiting_confirmation`, crea un lease de dos minutos y devuelve `requires_confirmation`. No distingue consentimiento de servidor de la confirmación manual.
- `ia_personal_set_device_command_state` valida dispositivo activo, lease, expiración y transiciones. Permite `approved → executing`, pero no vuelve a comprobar consentimiento remoto.
- `ia_personal_enqueue_device_command` valida propiedad del dispositivo, payload y allowlist de comandos; no comprueba consentimiento de ejecución.
- La Edge Function `ia-device-auth` invoca esas RPC después de validar firma ECDSA, nonce y dispositivo. Su ruta de verificación informa capacidades de sondeo manual y confirmación local. No aplica todavía un gate de consentimiento.
- La política local cifrada Android de PR #10/#11 sigue siendo independiente y todavía no habilita recepción background ni ejecución automática en el teléfono.

Conclusión: las RPC desplegadas no están conectadas al consentimiento propuesto. El consentimiento del PR #13 es todavía un prototipo aislado, no una protección activa del canal Android.

### 19.2 Mapeo cerrado requerido

El servidor debe derivar la acción desde el tipo y payload exactos de la orden, sin aceptar un nombre de acción enviado por el cliente:
- `open_app` con solo `{"package":"com.whatsapp"}` → `open_whatsapp`.
- `open_app` con solo `{"package":"com.android.chrome"}` → `open_chrome`.
- `open_camera` con payload vacío → `open_camera`.
- `open_alarms` con payload vacío → `show_alarms`.
- `open_settings`, paquetes no listados, claves adicionales, payload ausente o extra → no autorizable automáticamente.

El arnés del PR #13 añade un prototipo privado de este mapeo y una función de prueba que bloquea con `FOR SHARE` la fila de consentimiento activo exacta. La función se limita al rol interno `service_role`; no se expone a `anon` ni `authenticated`.

### 19.3 Orden de comprobaciones y bloqueos

Para la futura integración:
1. La identidad del propietario debe salir del registro del dispositivo emparejado, nunca de un owner_id enviado por el teléfono.
2. Derivar acción con el mapeo cerrado y buscar consentimiento activo del scope `device_remote_execution`, para el UUID exacto del dispositivo y la acción exacta.
3. Adquirir el bloqueo compartido de la fila de consentimiento (`FOR SHARE`) antes de bloquear la orden (`FOR UPDATE SKIP LOCKED`), y después revalidar estado, lease, expiración y propiedad de la orden.
4. Repetir la comprobación y el bloqueo al intentar `approved → executing`. Si falta el consentimiento, expira o fue revocado, no autorizar el inicio y devolver un estado/código inequívoco.
5. Mantener la política Android Keystore como segunda autoridad local; el backend nunca puede ampliar lo que permite el teléfono.

La revocación toma `FOR UPDATE` sobre la fila del consentimiento. Por eso espera a que termine una transacción que ya tomó `FOR SHARE`; después de confirmar la revocación, los siguientes gates ya no encuentran consentimiento activo. El arnés incorpora una prueba de dos sesiones para comprobar esa serialización, además de la prueba de revocaciones idénticas.

### 19.4 Límite distribuido que no se debe ocultar

El bloqueo PostgreSQL solo dura hasta el commit de la RPC. El efecto físico ocurre después, en Android, fuera de esa transacción. Por tanto, no existe una garantía absoluta de que una revocación del servidor pueda cancelar una acción que ya recibió autorización final y cuya ejecución remota todavía no comenzó. Una conexión caída tampoco puede recibir una revocación instantánea.

La semántica segura debe ser: la revocación impide nuevas autorizaciones y nuevos inicios que aún no hayan pasado el gate final; una acción cuyo gate final ya fue confirmado puede estar en curso. Android debe comprobar su política local inmediatamente antes del efecto y bloquear ante pausa/revocación local. No presentar la revocación como cancelación retroactiva de un efecto ya autorizado o iniciado.

Para acciones sensibles o de mayor impacto, el diseño deberá mantener confirmación manual y no incorporarlas a la allowlist automática por defecto.

### 19.5 Compatibilidad obligatoria con la confirmación Android

La revisión de `MainActivity.kt` en PR #11 detectó una segunda brecha que debe cerrarse antes de activar el consentimiento remoto:
- El cliente calcula `policyAction` y, si la política local permite la acción, entra en ejecución automática sin comprobar el campo `requires_confirmation` devuelto por el servidor.
- El backend desplegado devuelve actualmente `requires_confirmation=true` por defecto, pero el cliente puede ignorar esa señal cuando la política local está activa.
- Por eso, añadir sólo el gate SQL no basta: el cliente debe exigir simultáneamente `requires_confirmation=false`, una acción dentro de la lista cerrada y permiso local vigente. Si el campo falta, es nulo o vale true, debe conservar la confirmación manual.
- El servidor sólo podrá devolver `requires_confirmation=false` cuando haya comprobado el consentimiento remoto vigente para ese dispositivo y esa acción exacta. El teléfono vuelve a comprobar su política Keystore justo antes del efecto.
- Los comandos manuales (`requires_confirmation=true`) conservan el flujo actual de aprobación en el teléfono; el consentimiento remoto no debe reemplazar esa confirmación individual.

Para no disparar el workflow instrumentado de PR #11 ni consumir minutos sin autorización, no se modificó ese PR. Se creó la rama aislada `android-server-confirmation-gate` desde su HEAD actual. Allí se implementó:
- el camino automático exige `requires_confirmation=false` del servidor, acción mapeada y permiso local Keystore;
- si el campo falta, es true, la acción no está mapeada o la política local no la permite, se conserva la confirmación manual;
- se añadieron dos pruebas instrumentadas: conjunción de autorización servidor/local y valor por defecto manual cuando falta el campo.

La rama no tiene PR abierto y no se ejecutó CI. La corrección queda separada hasta que se pueda revisar e integrar con las pruebas instrumentadas autorizadas.

### 19.6 Estados de órdenes y cancelación segura

La tabla desplegada `private.device_commands` ya contempla los estados `queued`, `awaiting_confirmation`, `approved`, `rejected`, `executing`, `completed`, `failed`, `cancelled` y `expired`. Por tanto, el gate futuro puede cancelar en servidor una orden automática aún no iniciada si ya no hay consentimiento, usando `cancelled` y un código de resultado específico, sin inventar un nuevo estado. Esa cancelación debe limpiar lease/token y no permitir transiciones posteriores del cliente.

La transición `executing` debe volver a comprobar el consentimiento sólo para órdenes que el servidor clasificó como automáticas (`requires_confirmation=false`). Las órdenes manuales conservan el consentimiento puntual expresado en el diálogo del teléfono. Una orden que ya está en `executing` no debe describirse como cancelada retroactivamente: el servidor puede impedir nuevas órdenes y reportar la revocación, pero no garantiza interrumpir un efecto Android que ya empezó.

### 19.7 Estado de implementación y pruebas

El PR #13 ahora contiene:
- mapeo exacto de comandos Android a acciones de consentimiento;
- función interna de gate con bloqueo compartido de la autorización;
- prueba de rechazo de comandos no mapeados y payloads con claves adicionales;
- script de dos sesiones que comprueba que la revocación espera a una comprobación final en curso;
- workflow manual PostgreSQL efímero que ejecutaría el arnés y ambas pruebas de concurrencia.

Todo sigue sin ejecución real: no se inició el workflow ni se ejecutó PostgreSQL. Las RPC y Edge Function desplegadas no se modificaron. Antes de tocar producción habrá que preparar migración separada, adaptar claim y transición a `executing`, probar los cambios en un PostgreSQL aislado y revisar compatibilidad con el protocolo Android existente.


**Estado:** contrato documentado y pruebas sintéticas añadidas al PR #13. No se creó ni modificó ninguna tabla, RPC, migración, política, grant, Edge Function, worker, cron, APK, emparejamiento o dato de producción. No se inició GitHub Actions ni se generó gasto.
