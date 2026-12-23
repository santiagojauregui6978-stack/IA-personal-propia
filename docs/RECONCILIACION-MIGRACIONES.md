# Auditoría de divergencia del historial de migraciones

**Fecha de consulta:** 2026-12-18  
**Proyecto Supabase:** `nyoaaaapshdptqiwjtpv`  
**Alcance:** solo lectura. No se ejecutaron migraciones ni se modificó la base.

## Método de comparación

Se compararon los registros remotos de `supabase_migrations.schema_migrations` con los archivos `supabase/migrations/*.sql` de la rama `docs/auditoria-historial-migraciones`.

Para comparar nombres canónicos, se quitó el prefijo de versión de 14 dígitos del archivo local y, cuando el nombre remoto contenía otro prefijo de 14 dígitos al comienzo del propio campo `name`, también se quitó ese prefijo interno. Esto evita contar como nombres distintos los registros remotos que almacenan el timestamp dentro del nombre.

## Resultado corregido

| Grupo | Cantidad |
|---|---:|
| Registros remotos | 49 |
| Archivos locales | 36 |
| Nombres canónicos presentes en ambos | 33 |
| Solo en el historial remoto | 16 |
| Solo en archivos locales | 3 |
| Coincidencias con versión exacta | 11 |
| Coincidencias con versión distinta | 22 |

La comparación inicial por texto literal del campo remoto `name` subcontaba las coincidencias: tres registros remotos contienen un timestamp adicional al comienzo del nombre. Con la normalización explícita, los totales cierran: 33 + 16 = 49 registros remotos y 33 + 3 = 36 archivos locales.

## Registros remotos sin archivo local con el mismo nombre canónico

| Versión remota | Nombre |
|---|---|
| 20261214000132 | initial_private_workspace_schema |
| 20261215143016 | memory_proposals |
| 20261215150122 | ia_personal_authenticated_api_v1 |
| 20261216212124 | add_personal_task_and_memory_workflows |
| 20261216212246 | harden_personal_rpc_security |
| 20261216212412 | prepare_autonomous_worker_queue |
| 20261216212454 | refine_autonomous_worker_retry_control |
| 20261216212517 | enable_autonomous_worker_scheduling_prerequisites |
| 20261216212525 | create_paused_personal_worker_schedule |
| 20261216233051 | fix_ambiguous_id_in_personal_functions |
| 20261217000633 | add_owner_scoped_chat_context_rpc |
| 20261217015029 | project_scoped_memory_foundation |
| 20261217015125 | project_memory_api_and_chat_link |
| 20261217015255 | automatic_project_memory_proposals |
| 20261217015305 | project_memory_verification |
| 20261217164905 | avoid_duplicate_events_for_existing_project_memory |

## Archivos locales sin registro remoto con el mismo nombre canónico

| Versión local | Nombre |
|---|---|
| 20261217000000 | project_planning |
| 20261217165500 | avoid_duplicate_project_memory_events |
| 20261217230000 | restrict_private_trigger_function_execute |

## Nombres coincidentes con versiones distintas

| Nombre canónico | Versión remota | Versión local |
|---|---:|---:|
| cancel_pending_device_commands_on_revoke | 20261217113251 | 20261217110000 |
| serialize_device_pairing_sessions_per_owner | 20261217115904 | 20261217113000 |
| add_device_enrollment_rate_limit | 20261217121444 | 20261217150000 |
| index_device_owner_foreign_keys | 20261217121614 | 20261217153000 |
| add_owner_scoped_device_command_status | 20261217124240 | 20261217170000 |
| link_phone_commands_to_conversations | 20261217125741 | 20261217180000 |
| index_private_fk_columns | 20261217132733 | 20261217190000 |
| optimize_private_rls_and_fk | 20261217132752 | 20261217200000 |
| add_owner_scoped_chat_rate_limit | 20261217133620 | 20261217210000 |
| add_idempotent_create_requests | 20261217164301 | 20261217165000 |
| allow_project_task_event_types | 20261217164330 | 20261217165100 |
| allow_project_plan_update_event | 20261217164621 | 20261217165200 |
| protect_memory_creation_from_concurrent_duplicates | 20261217164731 | 20261217165300 |
| fix_project_memory_idempotent_conflict_handling | 20261217164803 | 20261217165400 |
| idempotent_conversation_message_insert | 20261217170007 | 20261217231500 |
| idempotent_project_plan_updates | 20261217170626 | 20261217234000 |
| idempotent_project_memory_verification | 20261217170736 | 20261217235500 |
| idempotent_task_status_transitions | 20261217172435 | 20261218001500 |
| idempotent_assistant_replies | 20261217175254 | 20261218003000 |
| idempotent_memory_decisions | 20261217175342 | 20261218004500 |
| idempotent_project_event_logging | 20261217181228 | 20261218010000 |
| harden_project_memory_verification_idempotency | 20261217181612 | 20261218020000 |

## Recuperación desde el historial del repositorio

Se consultó el historial de commits del repositorio para cada una de las 16 rutas SQL remotas sin archivo local canónico. La API de GitHub no devolvió commits para esas rutas. Esto significa que no se pudieron recuperar desde el historial de archivos de este repositorio; no demuestra que los SQL no existan en otra copia, rama, backup o fuente autorizada. También se revisaron las seis ramas existentes del repositorio; ninguna contiene esos archivos de migración faltantes.

## Verificación de efectos de los 22 archivos con versión distinta

Se inspeccionaron los 22 archivos locales cuyos nombres canónicos existen también en el historial remoto, pero con otra versión. Se identificaron sus principales tablas, funciones, índices y restricciones, y se comprobó en catálogos de PostgreSQL que esos objetos principales están presentes en el proyecto remoto.

También se cotejó la restricción `private.project_events.project_events_event_type_check`: la definición remota incluye `task_created`, `task_status_changed` y `plan_updated`, que son los valores añadidos por los dos archivos locales correspondientes.

**Límite:** la presencia de objetos no demuestra que todo el SQL de cada archivo sea idéntico al SQL aplicado ni que no haya diferencias en cuerpos de funciones, permisos, triggers o efectos secundarios. Por eso los 22 archivos siguen clasificados como versiones distintas y no se propone renombrarlos ni marcarlos como equivalentes.

## Interpretación y límites

- Los 16 registros remotos sin archivo local podrían corresponder a migraciones aplicadas desde otra fuente, a archivos de una copia anterior o a archivos que nunca se incorporaron a esta rama. Sus contenidos no pueden inferirse a partir del nombre.
- Los tres archivos locales sin registro remoto no deben ejecutarse de nuevo sin comprobar primero sus efectos en el esquema y su contenido exacto.
- Los 22 nombres coincidentes con versiones distintas necesitan cotejo de contenido y efectos; no se deben renombrar ni registrar como aplicados por conjetura.
- La comparación de historial no demuestra por sí sola que el esquema remoto esté correcto o incorrecto.

## Procedimiento seguro antes de cualquier reconciliación

1. Obtener una copia de seguridad/exportación verificable y confirmar el entorno y proyecto.
2. Recuperar los SQL originales faltantes desde una fuente autorizada (backup, equipo local o historial externo); no reconstruirlos a ciegas.
3. Inspeccionar de solo lectura las definiciones actuales de tablas, funciones, triggers, políticas, índices y permisos para cotejarlas con los archivos locales.
4. Comparar el SQL exacto y sus efectos con el esquema remoto y el historial de migraciones.
5. Preparar un plan de reconciliación revisable, indicando por cada versión si corresponde restaurar un archivo, corregir historial o aplicar una migración nueva.
6. No ejecutar `db push`, migraciones, cambios de historial ni SQL correctivo hasta contar con revisión y autorización explícita.

**Estado:** auditoría corregida y ampliada; recuperación de los SQL faltantes y reconciliación pendientes. No se hicieron cambios en Supabase.

## Auditoría de solo lectura de la capa de órdenes del teléfono (2026-12-23)

Se amplió la inspección de catálogos PostgreSQL para las tablas privadas de emparejamiento y ejecución de órdenes, y se recuperaron desde main los SQL locales correspondientes a ocho migraciones de la capa de dispositivos. No se ejecutó ningún SQL de escritura.

### Controles observados en el esquema remoto

- `private.paired_devices`, `private.device_commands`, `private.device_request_nonces`, `private.device_pairing_sessions` y `private.device_enroll_rate_limits` tienen RLS habilitado.
- En esas cinco tablas, el ACL observado concede privilegios de tabla a `postgres` y `service_role`; no aparecen concesiones a `anon` ni `authenticated`.
- La consulta a `pg_policies` no devolvió políticas para esas cinco tablas. Esto es consistente con el acceso mediante el rol de servicio y no con acceso directo de usuarios finales a esas tablas.
- Las funciones RPC de dispositivos inspeccionadas tienen `search_path` vacío, no están marcadas como `SECURITY DEFINER` y el chequeo efectivo de privilegios mostró `EXECUTE` para `service_role`, pero no para `anon` ni `authenticated`.
- Se observaron las restricciones de integridad para propietario/dispositivo, formato de claves ECDSA P-256, hashes, expiración, estados de órdenes, payload JSON, leases e idempotencia.
- Los índices de propietario/dispositivo, cola de órdenes, nonce único, expiración, conversación e idempotencia están presentes.
- No se encontraron triggers de usuario asociados a las cinco tablas de dispositivos consultadas.

### Funciones comparadas con SQL local

Se cotejaron las definiciones remotas con los archivos locales recuperados para las funciones de revocación, creación serializada de sesión de emparejamiento, limitación de altas, consulta de estado de orden y alta de órdenes vinculadas a conversación. Las definiciones actuales observadas corresponden funcionalmente a las implementaciones locales inspeccionadas, incluyendo la cancelación de órdenes pendientes al revocar y la validación estricta de payload/expiración.

La función actual `ia_personal_create_device_pairing_session` elimina las sesiones anteriores del propietario antes de insertar una nueva. Esa implementación coincide con la variante incluida en `20261217150000_add_device_enrollment_rate_limit.sql`; no obstante, el historial remoto registra `serialize_device_pairing_sessions_per_owner` con otra versión (`20261217115904` frente a la local `20261217113000`). La similitud funcional de la definición actual no resuelve por sí sola la divergencia histórica ni demuestra qué SQL exacto se ejecutó en cada versión.

### Límites que permanecen

- Esta inspección no demuestra equivalencia exacta de los 22 archivos con versión distinta.
- No se recuperaron los 16 SQL remotos faltantes.
- La consulta de catálogos describe el estado actual, no el orden histórico ni todos los efectos transitorios de las migraciones.
- No se inspeccionaron aquí las 22 migraciones completas ni todas las funciones, políticas y permisos de memoria/proyectos.
- No se puede concluir que el historial esté reconciliado ni que sea seguro ejecutar `db push`, `migration repair` o SQL correctivo.

**Resultado de esta etapa:** la capa de órdenes del teléfono presenta controles de aislamiento y permisos coherentes con el diseño de servicio firmado; se identificó evidencia funcional útil para varias migraciones locales, pero la reconciliación histórica global continúa bloqueada. No se modificó Supabase, no se cambió el historial y no se tocó el emparejamiento existente.
## Auditoría de solo lectura de memorias, conversaciones, proyectos y tareas (2026-12-23)

Se inspeccionaron catálogos PostgreSQL para tablas, políticas RLS, permisos de funciones, funciones SECURITY DEFINER, índices, restricciones, trigger de actualización y programación del worker. No se ejecutaron operaciones de escritura.

### Aislamiento por propietario

- Las tablas privadas `memories`, `memory_proposals`, `conversations`, `conversation_messages`, `projects`, `project_memory_entries`, `project_events`, `tasks` y `task_events` tienen RLS habilitado.
- Las políticas para el rol `authenticated` comparan `owner_id` con `auth.uid()` en lectura, modificación y eliminación; en inserciones usan `WITH CHECK` con la misma condición.
- Los índices únicos y de consulta incluyen `owner_id` en las rutas principales de memorias, propuestas, proyectos, conversaciones y tareas; se observaron también índices de idempotencia y de cola del worker.
- Se observó un trigger de `tasks` que actualiza `updated_at` mediante `private.set_updated_at()`.

### Funciones privilegiadas

Se encontraron cinco funciones `SECURITY DEFINER` relacionadas con estas áreas. Las cuatro funciones idempotentes de creación de conversación, proyecto y tareas exigen `auth.uid()` no nulo, fijan `search_path` vacío, guardan la solicitud bajo el propietario autenticado y rechazan reutilizar la misma clave con otro payload. La función `ia_personal_worker_claim_task()` también tiene `search_path` vacío, pero su ejecución está limitada a `service_role`; no está concedida a `anon` ni a `authenticated`.

### Hallazgo importante: autonomía de tareas

El catálogo remoto indica que `private.tasks.autonomy_enabled` tiene valor predeterminado `true`. La función `ia_personal_worker_claim_task()` reclama tareas con `autonomy_enabled=true`, estado `pending` o `in_progress`, fecha de ejecución vencida y límites de intentos/pasos. Por lo tanto, una tarea nueva podría quedar habilitada para el worker por defecto si el worker estuviera activo.

Se consultó `cron.job`: el trabajo `ia-personal-worker` existe, pero su campo `active` está en `false`. En la consulta realizada no aparece activo el disparador programado que invoca la Edge Function del worker. Esto reduce el riesgo operativo actual, pero no elimina el riesgo de configuración futura: si se activa ese cron, las tareas que tengan `autonomy_enabled=true` podrán ser reclamadas sin una habilitación individual explícita posterior.

**Recomendación de seguridad para una etapa futura (no aplicada):** cambiar el diseño para que la autonomía sea explícita por tarea y esté desactivada por defecto, con activación separada y registro de consentimiento. Antes de habilitar el worker, revisar además la Edge Function `ia-personal-worker`, sus límites de acciones y las operaciones que puede realizar. No se modificó el default ni se activó/desactivó el cron.

### Límites de esta etapa

- La inspección confirma políticas y definiciones actuales, pero no demuestra equivalencia SQL exacta para las 22 migraciones con versión distinta.
- No se recuperaron los 16 archivos SQL remotos ausentes.
- No se inspeccionó todavía el código completo de la Edge Function `ia-personal-worker` ni todas las funciones de memoria y conversación.
- No se realizaron pruebas de aislamiento con usuarios reales ni cambios en Supabase.

**Resultado:** el aislamiento RLS por propietario está presente en las tablas inspeccionadas y las funciones privilegiadas revisadas tienen restricciones relevantes. Se identificó un punto que debe resolverse antes de activar cualquier worker: `autonomy_enabled` está en `true` por defecto aunque el cron observado está actualmente inactivo. No se hicieron cambios en producción.
### Inspección adicional de la Edge Function del worker

Se recuperó el código activo de `ia-personal-worker` (versión 2, `verify_jwt=false`) sin modificarlo. La función exige un secreto propio validado mediante `ia_personal_worker_validate_secret()` antes de reclamar una tarea; esa RPC y `ia_personal_worker_finish_step()` solo conceden EXECUTE a `service_role`, no a `anon` ni a `authenticated`.

El código del worker usa Groq para producir un paso de planificación y su instrucción de sistema prohíbe explícitamente acciones externas (mensajes, compras, publicaciones o modificaciones de sistemas externos); limita el resultado a `continue`, `completed` o `needs_owner`. El cierre del paso requiere el `worker_lock_token` y un lease vigente, y pausa la tarea cuando necesita al propietario. Esto reduce el alcance del worker actual a trabajo interno de análisis/planificación, no a ejecución de acciones externas.

El worker no obstante reclama tareas automáticamente si `autonomy_enabled=true`; la instrucción del modelo no sustituye el consentimiento ni garantiza por sí sola una política de autorización. El cron sigue observado como inactivo. Por eso permanece la recomendación de cambiar el valor predeterminado a falso y habilitar cada tarea explícitamente antes de activar el cron. También debe revisarse cualquier cambio futuro que agregue herramientas o acciones externas al worker.

## Trazabilidad específica de la autonomía del worker (2026-12-23)

Se recuperó directamente del historial remoto el registro `20261216212412` (`prepare_autonomous_worker_queue`). La migración remota:

- agrega `private.tasks.autonomy_enabled boolean not null default true`;
- agrega campos de planificación y bloqueo del worker;
- crea el índice parcial de tareas elegibles;
- define `ia_personal_worker_claim_task()`, que selecciona tareas solo cuando `autonomy_enabled = true`;
- define las funciones de cierre de paso y validación del secreto del worker, con ejecución restringida a `service_role`.

No se encontró un archivo local con ese nombre canónico entre los 36 SQL de `main`. Por eso este caso no es solo una diferencia de timestamp: es uno de los registros remotos sin archivo local ya enumerados en esta auditoría. El esquema remoto actual confirma que `private.tasks.autonomy_enabled` sigue siendo boolean con default `true`.

También se comprobó que las funciones actuales `ia_personal_create_task` y `ia_personal_create_project_task` insertan tareas sin especificar `autonomy_enabled`; ambas heredan el default de la tabla. La función de reclamación filtra correctamente por `autonomy_enabled = true`, pero eso no corrige el consentimiento implícito que produce el valor predeterminado.

**Riesgo y tratamiento propuesto, no aplicado:** antes de activar el cron o ampliar el worker, preparar una migración nueva y revisable que establezca default `false` para tareas futuras, sin modificar masivamente tareas existentes. La habilitación de autonomía deberá ser una operación separada, autenticada y limitada al propietario, con evento de auditoría y pruebas de que el worker no reclama tareas deshabilitadas. No se debe reconstruir ni volver a ejecutar la migración remota faltante; se debe conservar como evidencia histórica y reconciliarla por separado.

**Estado de esta verificación:** solo lectura. No se ejecutó SQL, no se cambió el default, no se modificaron tareas existentes, no se activó el cron y no se desplegó el worker.


### Control de escritura directa sobre tareas

Se comprobó además que el rol `authenticated` tiene privilegio de tabla `UPDATE` sobre `private.tasks` y que la política RLS `tasks_owner_update` permite actualizar filas cuyo `owner_id = auth.uid()`. Ese permiso es a nivel de tabla, no limitado a una lista de columnas, por lo que el propietario puede actualizar directamente `autonomy_enabled` sin pasar por una RPC específica de consentimiento ni generar necesariamente un evento de auditoría.

Esto no permite modificar tareas de otro propietario, pero sí significa que una futura RPC de habilitación auditada no sería el único camino de escritura mientras se mantenga el permiso amplio. Antes de exigir activación mediante una operación registrada, habrá que revisar todos los usos legítimos de UPDATE en la aplicación y las RPC `SECURITY INVOKER`; después se podrá restringir el permiso a columnas necesarias y reservar `autonomy_enabled` a una RPC owner-scoped, con evento idempotente y validación de consentimiento. No revocar permisos ahora: hacerlo sin completar el inventario podría romper actualizaciones existentes.

**Resultado:** se añade este punto como requisito de diseño para la migración futura. Solo lectura; no se modificaron ACL, políticas RLS ni funciones.


### Rutas de aplicación y consentimiento de autonomía

Se inspeccionó el código activo de la Edge Function `ia-personal-api` (versión 43) y la interfaz activa `ia-personal-web` (versión 37), sin ejecutar solicitudes que alteren datos:

- `POST /tasks` crea tareas mediante `ia_personal_create_task` o su variante idempotente; el cuerpo aceptado contiene título, descripción, prioridad, vencimiento y request_id, no un consentimiento de autonomía.
- `POST /projects/{id}/tasks` hace lo mismo mediante `ia_personal_create_project_task` o su variante idempotente; tampoco recibe autonomía.
- La ruta de tarea existente `POST /tasks/{id}/status` solo permite cambiar estado, nota y control de concurrencia; no cambia autonomía.
- Las herramientas de tareas disponibles al modelo permiten crear tareas y actualizar estados; no existe una herramienta de habilitación de autonomía.
- La interfaz web muestra creación, pausa, reanudación y finalización de tareas, pero no presenta un control de autonomía ni solicita consentimiento para habilitarla.

Por tanto, hoy no hay un flujo de producto explícito para conceder autonomía por tarea. La actualización directa mediante REST/PostgREST sigue siendo posible para el propietario según el permiso UPDATE y la política RLS descritos arriba, aunque no esté expuesta en la interfaz de IA Personal.

**Requisito para la corrección:** además de cambiar el default para tareas nuevas, no basta con agregar un botón. Debe existir una ruta/RPC autenticada con verificación de propietario, transición explícita false→true, confirmación clara en la interfaz, evento de auditoría idempotente y controles de permisos que impidan saltarse esa ruta. Las operaciones de estado existentes deben seguir funcionando. Antes de restringir UPDATE a nivel de columnas hay que inventariar y probar todas las escrituras actuales de tareas para no romper el producto.

La inspección fue de solo lectura; no se alteraron Edge Functions, interfaz activa, permisos ni datos.


### Reconstrucción adicional del tramo histórico de tareas

Se consultaron los registros de `supabase_migrations.schema_migrations` que contienen las definiciones de creación de tareas, seguridad y autonomía. El historial remoto permite reconstruir esta secuencia:

1. `20261216212124` — `add_personal_task_and_memory_workflows`: creó `ia_personal_create_task`, `ia_personal_list_tasks` y la primera versión de `ia_personal_set_task_status`. La creación inserta en `private.tasks` sin especificar `autonomy_enabled`.
2. `20261216212246` — `harden_personal_rpc_security`: cambió funciones de tareas a `SECURITY INVOKER` y concedió `authenticated` UPDATE sobre la tabla privada `tasks` junto con otras tablas.
3. `20261216212412` — `prepare_autonomous_worker_queue`: agregó `autonomy_enabled NOT NULL DEFAULT true` y la cola/funciones del worker.
4. `20261217164301` — `add_idempotent_create_requests`: agregó envoltorios idempotentes para crear tareas y proyectos; el wrapper de tarea llama a `ia_personal_create_task` y hereda su comportamiento.

Los tres primeros registros no tienen archivos SQL locales con esos nombres canónicos en `main`. El archivo local `20261217165000_add_idempotent_create_requests.sql` contiene el wrapper idempotente que llama a la función de creación, pero no incluye la definición base de `ia_personal_create_task`. El archivo local de planificación de proyectos crea `ia_personal_create_project_task`, también omitiendo autonomía. Por ello la divergencia afecta al origen y seguridad de las funciones base, no solamente a la configuración del worker.

**Implicación:** no preparar todavía una migración funcional ni una revocación de permisos basándose únicamente en los archivos locales disponibles. Primero debe recuperarse y cotejarse el SQL histórico remoto completo, incluyendo grants, cambios SECURITY INVOKER/DEFINER, políticas RLS y dependencias. No reejecutar esos registros históricos; cualquier corrección futura debe ser una migración nueva y compatible con el estado remoto actual.


## Revisión detallada del SQL histórico y de la integridad de eventos de tareas (2026-12-23)

Se recuperaron directamente de `supabase_migrations.schema_migrations` los arreglos completos `statements` de los registros remotos `20261216212124`, `20261216212246` y `20261216212412`. Esto permite documentar el contenido aplicado sin reconstruirlo por nombres ni volver a ejecutarlo.

### Cambios históricos confirmados

- `20261216212124 add_personal_task_and_memory_workflows` creó `ia_personal_list_tasks()`, `ia_personal_create_task(...)` e `ia_personal_set_task_status(...)` como `SECURITY DEFINER`, con `search_path = ''`, comprobación de `auth.uid()` y filtros por propietario. También revocó EXECUTE a `public` y `anon`, y concedió EXECUTE a `authenticated`.
- `20261216212246 harden_personal_rpc_security` cambió esas tres funciones de tareas a `SECURITY INVOKER`. En el mismo cambio concedió `USAGE` sobre el esquema `private` y `SELECT, INSERT, UPDATE` sobre `private.tasks` y `private.task_events` (además de tablas de conversación y memoria) a `authenticated`. Las funciones conservan `search_path = ''`.
- `20261216212412 prepare_autonomous_worker_queue` agregó `autonomy_enabled NOT NULL DEFAULT true`, los campos de cola/lease/reintentos y el índice parcial del worker; definió las RPC del worker como `SECURITY DEFINER` con `search_path = ''` y limitó EXECUTE a `service_role`.

### Estado actual de funciones de tareas

La inspección actual confirma que `ia_personal_create_task`, `ia_personal_list_tasks`, `ia_personal_set_task_status` y `ia_personal_create_project_task` son `SECURITY INVOKER`, con `search_path = ''`; las variantes idempotentes de creación son `SECURITY DEFINER`, también con `search_path = ''`, verifican `auth.uid()` y vinculan la solicitud al propietario. EXECUTE está concedido a `authenticated` y no a `anon` para las funciones consultadas. Las funciones actuales de cambio de estado validan propietario y estado esperado, y la variante idempotente comprueba la clave de solicitud antes de registrar el evento.

### Hallazgo adicional: los eventos de tareas no son un registro inmutable

La tabla `private.task_events` tiene RLS habilitado, pero el estado actual requiere distinguir privilegios de tabla y políticas por operación:

- `authenticated` conserva privilegios de tabla `SELECT, INSERT, UPDATE` por la concesión histórica.
- Hay políticas RLS owner-scoped para SELECT, INSERT y DELETE; no se encontró una política UPDATE para `task_events`. Por tanto, el UPDATE directo queda bloqueado por RLS pese al privilegio de tabla. Aunque existe la política `task_events_owner_delete`, el rol `authenticated` no tiene privilegio SQL `DELETE` sobre la tabla; por eso no puede borrar eventos directamente con ese rol. La política por sí sola no concede el privilegio.
- La política de INSERT solo comprueba que `owner_id = auth.uid()`; no restringe `event_type` ni obliga a que el evento corresponda a una transición realizada por una RPC. Un cliente autenticado sí puede insertar eventos propios con tipos/notas arbitrarios.
- La tabla tiene índices de consulta e idempotencia y claves foráneas compuestas que vinculan evento, tarea y propietario; estas restricciones no hacen inmutable el historial.

**Conclusión:** `task_events` no puede considerarse evidencia de consentimiento ni auditoría inviolable en su estado actual. Antes de usarla para probar una habilitación explícita de autonomía, una futura migración debe revisar y restringir INSERT directo, reservar la escritura de eventos a RPCs controladas, y probar las rutas existentes que registran creación y cambios de estado. No se debe retirar permisos sin completar esa compatibilidad.

### Tratamiento recomendado, no aplicado

1. Mantener el worker y el cron sin activar.
2. Preparar una migración nueva (no reejecutar los tres registros históricos) que establezca `autonomy_enabled DEFAULT false` para tareas futuras, sin cambiar masivamente tareas existentes.
3. Diseñar una RPC de consentimiento explícito, owner-scoped e idempotente, que registre la decisión en un mecanismo de auditoría protegido.
4. Revisar todos los usos de escritura de `tasks` y `task_events` antes de estrechar privilegios; conservar las operaciones de creación, pausa, reanudación y finalización.
5. Añadir pruebas que demuestren que el usuario no puede activar autonomía por REST directo, falsificar eventos de consentimiento, ni afectar tareas de otro propietario; verificar que el worker no reclama tareas deshabilitadas.

**Alcance:** inspección de solo lectura. No se modificaron tablas, funciones, permisos, políticas, tareas, cron ni Edge Functions de Supabase.


### Permiso adicional: inserción directa de tareas

La consulta de privilegios y políticas también confirma que `authenticated` tiene `INSERT` sobre `private.tasks` y que existe `tasks_owner_insert`, cuyo `WITH CHECK` solo exige `owner_id = auth.uid()`. La tabla conserva `autonomy_enabled DEFAULT true`.

Esto significa que, a nivel PostgreSQL, un usuario autenticado con acceso de escritura a esa tabla puede insertar una tarea propia directamente, sin pasar por `ia_personal_create_task` ni por la ruta de aplicación. Esa inserción puede heredar `autonomy_enabled=true` y no genera automáticamente el evento `created` que sí agrega la función de creación. La exposición efectiva por REST depende de la configuración de esquemas de PostgREST y no se da por confirmada en esta auditoría; el permiso SQL y la política RLS sí están confirmados.

**Implicación:** cambiar únicamente el default y añadir una RPC de consentimiento no alcanza mientras sigan existiendo caminos de escritura directa. La futura migración debe revisar INSERT/UPDATE/DELETE de `tasks`, además de INSERT de `task_events`, y conservar las operaciones legítimas mediante funciones controladas y pruebas de compatibilidad. No se modificaron estos permisos.


## Matriz verificada de privilegios efectivos (2026-12-23)

Consulta directa a `has_table_privilege` para los roles `anon`, `authenticated` y `service_role`:

| Tabla | Rol | SELECT | INSERT | UPDATE | DELETE |
|---|---|---:|---:|---:|---:|
| `private.tasks` | anon | no | no | no | no |
| `private.tasks` | authenticated | sí | sí | sí | no |
| `private.tasks` | service_role | sí | sí | sí | sí |
| `private.task_events` | anon | no | no | no | no |
| `private.task_events` | authenticated | sí | sí | sí | no |
| `private.task_events` | service_role | sí | sí | sí | sí |

En `tasks`, RLS owner-scoped permite SELECT, INSERT y UPDATE de filas propias; la política UPDATE contiene tanto `USING` como `WITH CHECK` para mantener el propietario. Existe una política DELETE, pero authenticated carece del privilegio de tabla DELETE. En `task_events`, RLS permite SELECT e INSERT de eventos propios; la política UPDATE no existe, por lo que UPDATE queda bloqueado, y aunque hay política DELETE, authenticated carece del privilegio de tabla DELETE.

### Corrección explícita de la auditoría

La frase anterior que afirmaba que el propietario podía borrar eventos propios era incorrecta: confundía la existencia de una política RLS con el privilegio SQL efectivo. Se corrige aquí. El riesgo confirmado para `task_events` es la inserción directa de eventos propios arbitrarios; no el borrado directo. El privilegio UPDATE existe a nivel de tabla, pero RLS lo bloquea al no haber política UPDATE.

## Diseño de corrección por etapas (propuesta, no aplicada)

Para preservar la API actual y no alterar producción de forma abrupta, la corrección futura debe desplegarse en etapas verificables:

1. **Inventario y pruebas de compatibilidad:** identificar cada RPC, Edge Function y ruta que escribe `tasks` o `task_events`; registrar qué columnas actualiza cada una y qué eventos legítimos genera. Incluir creación simple, creación en proyecto, cambios de estado, idempotencia y worker.
2. **Cierre de escritura directa:** retirar a `authenticated` INSERT/UPDATE directos sobre `tasks` y INSERT sobre `task_events` solo después de que todas las escrituras legítimas pasen por funciones controladas. No retirar SELECT necesario para la interfaz. Mantener service_role para procesos de servidor con secreto y alcance mínimo.
3. **Funciones controladas:** mantener las funciones actuales de creación/cambio de estado como interfaz pública compatible; sus escrituras internas deben operar con privilegios deliberados. Preferir SECURITY INVOKER donde sea viable. Si una función necesita SECURITY DEFINER, ubicarla en esquema no expuesto cuando sea posible, fijar `search_path = ''`, comprobar `auth.uid()`, validar propietario explícitamente y revocar EXECUTE a PUBLIC/anon.
4. **Autonomía segura:** cambiar el default para tareas nuevas a `false`; bloquear que el cliente establezca `autonomy_enabled` directamente. Crear una operación específica de consentimiento, con propietario, tarea, decisión, versión de política, fecha y clave idempotente; el servidor valida la identidad y el estado de la tarea. La revocación debe tener efecto inmediato sobre futuras reclamaciones y ser comprobada justo antes de cada paso del worker.
5. **Auditoría protegida:** permitir la inserción de eventos únicamente a las funciones autorizadas. No tratar una nota o un evento libre como consentimiento. El registro de consentimiento debe tener tipo y payload validados, vínculo con la tarea/propietario y protección contra modificación directa.
6. **Pruebas antes de desplegar:** demostrar que REST directo no puede insertar tareas, cambiar autonomía ni falsificar eventos; las RPC legítimas siguen funcionando; el usuario no accede a tareas ajenas; las claves idempotentes no se reutilizan con otro contenido; tareas nuevas quedan deshabilitadas; worker no reclama tareas deshabilitadas; pausa/revocación impiden pasos posteriores.

No se propone aún SQL de migración: primero se deben terminar de cotejar todas las rutas y los privilegios de cada función. Esta secuencia es un diseño de implementación, no una autorización para modificar producción.


## Inventario de funciones que escriben tareas/eventos (2026-12-23)

La inspección de definiciones activas encontró estos caminos relevantes:

- `public.ia_personal_create_task(...)`: `SECURITY INVOKER`, EXECUTE para authenticated, inserta en `private.tasks` y `private.task_events`.
- `public.ia_personal_create_project_task(...)`: `SECURITY INVOKER`, EXECUTE para authenticated, inserta tarea, evento de tarea y evento de proyecto.
- `public.ia_personal_set_task_status(..., p_expected_status)`: `SECURITY INVOKER`, EXECUTE para authenticated, actualiza tarea e inserta evento de estado.
- La sobrecarga idempotente `ia_personal_set_task_status(..., p_request_id)` también es `SECURITY INVOKER`; comprueba el evento previo y escribe tarea/evento.
- `ia_personal_create_task_idempotent(...)` y `ia_personal_create_project_task_idempotent(...)` son `SECURITY DEFINER`, con `search_path = ''`, comprobación de `auth.uid()` y control de clave/payload. Llaman a las funciones base.
- `ia_personal_worker_claim_task()` y `ia_personal_worker_finish_step(...)` son `SECURITY DEFINER`, con `search_path = ''`, y EXECUTE solo para service_role; el finalizador inserta eventos del worker.

Las funciones públicas de creación/cambio de estado consultadas permiten EXECUTE a authenticated y no a anon. Las dos funciones del worker no permiten EXECUTE a authenticated ni anon.

### Consecuencia para cerrar permisos sin romper la app

No se puede simplemente revocar INSERT/UPDATE de las tablas: las funciones SECURITY INVOKER actuales dependen de esos privilegios y dejarían de funcionar. Tampoco alcanza con cambiar las funciones idempotentes de creación: las rutas de creación simple/proyecto y ambas sobrecargas de cambio de estado necesitan una ruta de escritura compatible.

La implementación futura debe elegir y probar una estrategia completa:
- convertir las operaciones de escritura de usuario en funciones controladas con privilegios mínimos, verificaciones explícitas de propietario y `auth.uid()`; o
- encapsular las operaciones existentes en wrappers privilegiados cuidadosamente restringidos, retirar EXECUTE directo a las funciones internas y mantener solo las entradas públicas validadas.

En ambos casos, las funciones privilegiadas deben tener `search_path = ''`, revocar EXECUTE a PUBLIC/anon, comprobar identidad y propietario, validar transiciones y payload, y conservar idempotencia. La API/Edge Function debe seguir llamando a una interfaz estable. El worker debe continuar siendo la única ruta de servidor para sus operaciones y seguir limitado a service_role.

No se aplicaron cambios de permisos ni definiciones. La estrategia exacta se decidirá después de cotejar las rutas de llamada en la API activa y añadir pruebas de regresión.


## Verificación de rutas reales de la Edge Function activa (ia-personal-api v43)

Se revisó el código activo, no solo la documentación:
- `GET /tasks` llama a `ia_personal_list_tasks`.
- `POST /tasks` llama a `ia_personal_create_task_idempotent` cuando recibe `request_id`; si no, llama a `ia_personal_create_task`.
- `POST /tasks/{id}/status` llama a la sobrecarga de `ia_personal_set_task_status` con `p_request_id` opcional.
- `GET /projects/{id}/tasks` llama a `ia_personal_list_project_tasks`.
- `POST /projects/{id}/tasks` llama a `ia_personal_create_project_task_idempotent` con `request_id`; si no, llama a `ia_personal_create_project_task`.
- Las herramientas internas del chat de proyecto llaman a `ia_personal_create_project_task_idempotent` y a la sobrecarga idempotente de `ia_personal_set_task_status`.

Ninguna de esas rutas incluye un parámetro de autonomía ni una operación de consentimiento. La interfaz de la API ya prefiere claves idempotentes cuando el cliente las envía, pero conserva llamadas no idempotentes cuando no hay `request_id`; cualquier endurecimiento debe preservar compatibilidad o actualizar conjuntamente todos los clientes.

## Resultado de Security Advisor de Supabase (2026-12-23)

El asesor de seguridad devolvió cuatro advertencias para funciones `SECURITY DEFINER` ejecutables por authenticated:
- `ia_personal_create_conversation_idempotent`
- `ia_personal_create_project_idempotent`
- `ia_personal_create_project_task_idempotent`
- `ia_personal_create_task_idempotent`

Las dos funciones de creación de tareas ya inspeccionadas comprueban `auth.uid()`, fijan `search_path = ''`, vinculan la clave idempotente al propietario y rechazan la reutilización con payload distinto. La advertencia del asesor es de exposición/privilegio: no demuestra por sí sola una vulnerabilidad explotable, pero obliga a revisar el uso deliberado de SECURITY DEFINER y los grants. No se revocó EXECUTE porque las rutas activas dependen de esos wrappers.

El asesor también señaló siete tablas privadas con RLS habilitado y sin políticas, coherentes con el patrón de acceso restringido a service_role observado para tablas de idempotencia, rate limit y dispositivos; y una advertencia separada por la extensión pg_net en public. Además señaló que la protección de contraseñas filtradas está desactivada. Estos hallazgos no se modificaron y quedan fuera de la corrección acotada de tareas.

La verificación del asesor fue de solo lectura; no se aplicó ninguna recomendación ni se alteró configuración de Auth.


## Estado de datos y worker en la comprobación (2026-12-23)

Consulta agregada de solo lectura:
- `private.tasks`: 0 filas.
- `private.task_events`: 0 filas.
- `private.projects`: 2 filas.
- El default actual de `autonomy_enabled` es `true`.
- El cron `ia-personal-worker` está registrado cada 15 minutos, pero `active = false`.

Esto reduce el riesgo de transición de datos para el cambio futuro: al momento de la consulta no hay tareas ni eventos existentes que deban conservar su configuración de autonomía. La migración aún debe cambiar el default a `false` y cerrar las rutas de escritura directa antes de habilitar cualquier worker. La ausencia actual de filas no sustituye las pruebas ni autoriza activar el cron.


## Decisión técnica preliminar para cerrar las escrituras de tareas (2026-12-23)

Se recuperaron las definiciones completas de las funciones activas de creación, cambio de estado e idempotencia desde PostgreSQL. Esto permite elegir una estrategia compatible con las rutas existentes, sin reconstruir las funciones a partir de nombres de migración.

### Estrategia preferida para una migración futura

La opción más compatible es convertir las cuatro funciones base de escritura de usuario en puntos de entrada controlados `SECURITY DEFINER`, conservando sus firmas y resultados actuales:

- `ia_personal_create_task(...)`
- `ia_personal_create_project_task(...)`
- ambas sobrecargas de `ia_personal_set_task_status(...)`

Las definiciones inspeccionadas ya validan `auth.uid()`, verifican el propietario de la tarea/proyecto, validan título, prioridad y estados, y limitan las actualizaciones a las columnas operativas previstas. La migración deberá mantener esas comprobaciones y agregar/confirmar explícitamente en cada función privilegiada:

1. `SET search_path = ''`.
2. Rechazo de `auth.uid() IS NULL`.
3. Comprobación explícita de propietario antes de leer o modificar una fila.
4. Validación estricta de argumentos y transiciones.
5. Uso de nombres de esquema calificados en todas las referencias.
6. EXECUTE concedido únicamente a los roles que realmente usan la API; revocar explícitamente de PUBLIC y anon.
7. Revisión de propietario de función y de cualquier dependencia invocada.

Las dos funciones idempotentes existentes ya son `SECURITY DEFINER`, comprueban `auth.uid()`, fijan `search_path` vacío y validan que una clave no se reutilice con otro payload. Llaman a las funciones base. En PostgreSQL, una función invocada dentro de una función SECURITY DEFINER que es SECURITY INVOKER se ejecuta con el contexto de privilegios vigente del invocador; por ello, al entrar por el wrapper privilegiado, las escrituras internas pueden operar con los privilegios del propietario de la función. Esto debe quedar cubierto por pruebas en un entorno de staging, no darse por demostrado solo por inspección.

Con las cuatro funciones base funcionando como entradas privilegiadas y validadas, se podrá retirar a authenticated INSERT/UPDATE directos sobre `private.tasks` e INSERT directo sobre `private.task_events`, manteniendo SELECT y los permisos estrictamente necesarios para otras rutas. El worker seguirá usando sus RPC service_role existentes; no se ampliará su acceso.

### Compatibilidad que debe preservarse

La Edge Function activa mantiene rutas que llaman tanto a funciones idempotentes como a las funciones base cuando no reciben `request_id`. Por eso no se debe revocar EXECUTE de las funciones base ni cambiar sus firmas en esta etapa. La conversión propuesta conserva ambos caminos y permite endurecer permisos de tabla sin forzar una actualización simultánea de todos los clientes.

La función de creación dentro de un proyecto también inserta en `private.project_events`; cualquier cambio de privilegios debe contemplar esa escritura y las demás dependencias reales. No se deben revocar permisos de tablas completas de forma genérica.

### Consentimiento de autonomía: separación de la operación normal

No se habilitará autonomía al crear una tarea. La migración futura debe establecer `autonomy_enabled DEFAULT false` y bloquear su modificación por los caminos ordinarios de creación/estado.

Se prefiere una tabla privada dedicada para el consentimiento, vinculada a tarea y propietario, con versión de política, decisión, fecha, revocación y clave idempotente. Solo una RPC específica podrá conceder o revocar; no se aceptará un evento libre de `task_events` como prueba de consentimiento. La reclamación del worker deberá comprobar que la tarea sigue habilitada y que no existe revocación antes de cada paso, además del lease actual.

### Pruebas obligatorias antes de producción

En un proyecto de staging aislado se deben ejecutar pruebas con roles/JWT separados:

- Las cuatro funciones base y los wrappers idempotentes siguen funcionando para el propietario autenticado.
- La creación simple y la creación dentro de proyecto siguen produciendo los eventos esperados.
- Los dos caminos de cambio de estado, con y sin `request_id`, conservan sus resultados y controles de concurrencia.
- authenticated no puede insertar/actualizar directamente `tasks`, ni insertar eventos arbitrarios en `task_events`.
- anon no puede ejecutar las RPC de escritura.
- Un propietario no puede leer, alterar, habilitar ni revocar tareas de otro propietario.
- Las claves idempotentes no admiten payload distinto.
- Las tareas nuevas nacen con autonomía desactivada.
- El consentimiento es explícito, idempotente, revocable y no puede falsificarse mediante INSERT directo.
- El worker no reclama tareas deshabilitadas y una revocación impide el paso siguiente.
- Las rutas API actuales siguen funcionando con y sin `request_id`.

### Condiciones de despliegue

Esta decisión es una arquitectura preliminar para preparar una migración nueva; no es SQL listo para ejecutar. Antes de escribirla se debe revisar el cuerpo completo de las funciones base y sus dependencias, probar el comportamiento SECURITY DEFINER en staging y comprobar grants efectivos por firma. El cron del worker debe permanecer inactivo. Antes del despliegue se volverán a consultar conteos y configuración remota; no se asumirá que los conteos de esta auditoría siguen vigentes.

**Estado:** solo lectura y documentación. No se ejecutó DDL/DML, no se modificaron permisos ni funciones, no se alteró el default de autonomía, no se cambió el cron y no se desplegó nada en Supabase.


### Verificación adicional de EXECUTE y permisos de eventos de proyecto (2026-12-23)

Se consultó `has_function_privilege` para las seis firmas activas de creación/cambio de estado y wrappers idempotentes:
- Las cuatro funciones base tienen EXECUTE para authenticated, no para anon ni PUBLIC; son propiedad de postgres y actualmente SECURITY INVOKER.
- Los dos wrappers idempotentes tienen EXECUTE para authenticated, no para anon ni PUBLIC; son propiedad de postgres y actualmente SECURITY DEFINER.
- Las funciones base y wrappers mantienen firmas distintas y deben preservarse para no romper los clientes actuales.

También se comprobó la matriz de tabla para authenticated:
- `private.tasks`: SELECT, INSERT y UPDATE; sin DELETE.
- `private.task_events`: SELECT, INSERT y UPDATE a nivel tabla; sin DELETE. La ausencia de política UPDATE bloquea ese camino por RLS.
- `private.project_events`: SELECT, INSERT y DELETE a nivel tabla. RLS incluye política owner-scoped DELETE, por lo que authenticated puede borrar eventos propios de proyecto.

Este último punto amplía el riesgo de integridad del historial de proyecto: aunque los eventos de tareas no se pueden borrar directamente con authenticated, los eventos de proyecto sí pueden borrarse para el propietario. Antes de usar `project_events` como evidencia de auditoría o consentimiento, habrá que reservar sus operaciones de escritura/borrado a funciones controladas y verificar qué funciones legítimas dependen de esos permisos. No se modificó ningún privilegio ni política.

## Auditoría ampliada de integridad de eventos de proyecto (2026-12-23)

Se revisaron las definiciones activas de funciones PostgreSQL que contienen escrituras o lecturas de `private.project_events`, junto con privilegios efectivos y políticas RLS. La consulta fue de solo lectura.

### Privilegios efectivos confirmados

| Rol | SELECT | INSERT | UPDATE | DELETE |
|---|---:|---:|---:|---:|
| anon | no | no | no | no |
| authenticated | sí | sí | no | sí |
| service_role | no | no | no | no |

Para `authenticated`, las políticas RLS observadas son owner-scoped para SELECT, INSERT y DELETE. No hay política UPDATE. Por tanto, el propietario autenticado puede insertar eventos propios y borrar eventos de sus proyectos; no puede actualizarlos directamente. El rol anon no tiene privilegios de tabla. La matriz es de privilegios efectivos PostgreSQL y no presupone que el esquema private esté expuesto por PostgREST.

### Funciones que dependen de project_events

La inspección de definiciones activas identificó, entre otras, estas funciones SECURITY INVOKER ejecutables por authenticated:

- `ia_personal_create_project_task`: crea tarea, evento de tarea y evento `task_created` en el proyecto.
- Ambas sobrecargas de `ia_personal_set_task_status`: generan eventos de cambio de estado en el proyecto cuando la tarea pertenece a uno.
- `ia_personal_add_project_memory` y `ia_personal_create_project_memory_proposals`: registran eventos tipo `note` al agregar memorias.
- Ambas sobrecargas de `ia_personal_set_project_memory_verification`: registran eventos tipo `decision`.
- Ambas sobrecargas de `ia_personal_update_project_plan`: registran `plan_updated`.
- Ambas sobrecargas de `ia_personal_log_project_event`: permiten registrar eventos genéricos dentro de un conjunto de tipos admitidos; la variante con request_id comprueba idempotencia y coincidencia del payload.

Estas funciones también pueden depender de permisos sobre otras tablas (por ejemplo tasks, task_events, project_memory_entries y projects). No se deben cambiar sus modos de seguridad o grants de manera aislada.

### Implicaciones

1. Revocar INSERT o DELETE directo sobre `project_events` sin una estrategia compatible puede romper varias operaciones legítimas actuales.
2. Mantener las RPC genéricas sin revisar sus reglas tampoco convierte el historial en evidencia de auditoría inmutable: el usuario puede registrar eventos tipo note/decision/change y borrar eventos propios directamente.
3. Un evento libre no debe conceder autonomía ni representar consentimiento. El consentimiento de una tarea debe residir en un registro separado y protegido, escrito por una operación específica que valide propietario, tarea, decisión, versión de política y clave idempotente.
4. Antes de restringir `project_events`, se debe inventariar qué rutas de Edge Functions, herramientas del chat y clientes llaman a cada sobrecarga, y decidir qué operaciones históricas deben conservarse como funciones controladas.
5. No se debe conceder acceso directo a service_role ni inferir que carece de acceso operativo a través de funciones privilegiadas; los permisos deben verificarse por cada función y contexto de ejecución.

### Estado

Solo inspección y documentación. No se modificaron grants, políticas, funciones, tablas, eventos ni datos de Supabase. El cron del worker sigue inactivo. Esta ampliación no autoriza aplicar migraciones ni habilitar autonomía.

## Trazabilidad de escrituras desde Edge Function activa (ia-personal-api v43)

Se recuperó el código activo de solo lectura (versión 43; no se desplegó ni modificó) y se cotejaron los puntos de llamada RPC con las funciones PostgreSQL auditadas.

| Operación HTTP / flujo | RPC llamada |
|---|---|
| POST `/projects/{id}/tasks` sin request_id | `ia_personal_create_project_task` |
| POST `/projects/{id}/tasks` con request_id | `ia_personal_create_project_task_idempotent` |
| POST `/projects/{id}/plan` | `ia_personal_update_project_plan` (request_id opcional en API; la variante con request_id se usa cuando se envía) |
| POST `/projects/{id}/memory` | `ia_personal_add_project_memory` |
| POST `/projects/{id}/events` | `ia_personal_log_project_event` (request_id opcional en API; la variante con request_id se usa cuando se envía) |
| POST verificación de memoria de proyecto | `ia_personal_set_project_memory_verification` (request_id opcional en API) |
| POST cambio de estado de tarea | `ia_personal_set_task_status` (request_id opcional en API) |
| Extracción automática de propuestas de memoria | `ia_personal_create_project_memory_proposals` junto con la RPC de memorias globales |
| Herramientas del chat de proyecto: crear tarea / actualizar plan / cambiar estado | wrappers idempotentes o variantes con request_id |

### Consecuencias para el plan de migración

- Hay rutas activas que aún permiten omitir request_id y caer en sobrecargas no idempotentes. No retirar esas sobrecargas ni cambiar su firma hasta actualizar y probar los clientes o conservar una ruta de compatibilidad segura.
- La ruta de alta de memoria no envía request_id y la función registra un evento internamente; su migración debe conservar el comportamiento y añadir idempotencia de manera compatible, no simplemente bloquear el INSERT.
- La API acepta eventos de proyecto genéricos; estos eventos deben seguir siendo notas operativas y nunca equivaler a consentimiento.
- El código de la función se consultó como versión activa, pero la inspección no demuestra que todos los clientes externos usen exclusivamente esta Edge Function. Antes de cambiar grants hay que buscar también clientes web/Android y otros RPC callers.
- No se realizaron llamadas HTTP mutantes ni cambios en Supabase. Esta trazabilidad describe código recuperado y funciones existentes, no una prueba end-to-end.



## Revisión ampliada del contexto de ejecución de las funciones escritoras (2026-12-23)

Se volvió a consultar `pg_proc` y las definiciones activas de todas las funciones públicas que referencian las tablas de tareas, eventos y memorias de proyecto. La consulta fue de solo lectura.

### Propiedad y modo de seguridad observados

Las funciones escritoras de usuario identificadas son propiedad de `postgres`, tienen `search_path = ''` y actualmente están marcadas como `SECURITY INVOKER`. El inventario incluye:

- `ia_personal_create_task` y `ia_personal_create_project_task`.
- Ambas sobrecargas de `ia_personal_set_task_status`.
- `ia_personal_add_project_memory` y `ia_personal_create_project_memory_proposals`.
- Ambas sobrecargas de `ia_personal_log_project_event`.
- Ambas sobrecargas de `ia_personal_set_project_memory_verification`.
- Ambas sobrecargas de `ia_personal_update_project_plan`.

También se confirmaron los wrappers idempotentes de creación como `SECURITY DEFINER`, propiedad de `postgres`, con `search_path = ''`. Las funciones del worker `ia_personal_worker_claim_task` y `ia_personal_worker_finish_step` son igualmente `SECURITY DEFINER`, pero sus permisos EXECUTE están limitados a `service_role`.

### Consecuencia para llamadas encadenadas

Cuando una función `SECURITY DEFINER` invoca una función `SECURITY INVOKER`, la función invocada utiliza el contexto de privilegios vigente del invocador. Por eso, una llamada a la función base desde un wrapper privilegiado no equivale a una llamada directa de authenticated a esa misma función base. Este comportamiento explica cómo los wrappers idempotentes existentes pueden llamar a funciones base invoker que escriben tablas, pero debe probarse con JWT y roles reales en staging antes de usarlo como fundamento de una migración.

Las funciones base también se ejecutan directamente desde rutas activas cuando la API omite `request_id`; en esos casos siguen dependiendo de los privilegios de tabla concedidos a authenticated. No se puede revocar permisos de tabla y asumir que los wrappers existentes cubren todas las operaciones.

### Corrección del alcance de la estrategia preliminar

La propuesta anterior de convertir solo las cuatro funciones de tareas no cubre todos los escritores que dependen de `project_events` y `project_memory_entries`. El inventario ampliado demuestra que cualquier endurecimiento de INSERT/UPDATE/DELETE debe considerar también creación de propuestas, memoria de proyecto, verificación, registro genérico de eventos y actualización de planes.

No se decide todavía convertir todas esas funciones a `SECURITY DEFINER` en bloque. La siguiente migración deberá separar las operaciones por tabla y finalidad, revisar los grants efectivos de cada columna, y elegir para cada ruta entre:

1. mantener una operación invoker con privilegios de columna mínimos cuando eso impida alterar campos sensibles como `autonomy_enabled` sin romper su función; o
2. encapsular la escritura en una función privilegiada con `search_path = ''`, validación explícita de `auth.uid()` y propietario, argumentos estrictos y EXECUTE mínimo, cuando se necesite impedir DML directo o proteger la integridad del historial.

En particular, el consentimiento de autonomía no debe depender de una columna modificable por los permisos generales de UPDATE ni de eventos genéricos. Debe tener su propio registro y RPC. Las operaciones de escritura de eventos deben seguir siendo compatibles con la API activa, pero no deben convertirse en evidencia de consentimiento.

### Próximas pruebas necesarias

- Probar en staging la diferencia entre llamada directa authenticated a cada función invoker y llamada a través de su wrapper definer.
- Verificar el valor de `current_user`, `session_user` y `auth.uid()` dentro de la cadena, sin exponer datos de producción.
- Probar grants de tabla y columna para INSERT/UPDATE, y que los campos protegidos no puedan cambiarse por DML directo.
- Probar todos los escritores enumerados, incluidas las rutas sin `request_id`, antes y después de restringir privilegios.
- Confirmar que los eventos de proyecto no se pueden borrar o falsificar por DML directo una vez que las funciones controladas cubran los casos legítimos.

**Estado:** inventario y análisis de solo lectura. No se ejecutó SQL de escritura, no se cambiaron funciones, permisos, tablas ni políticas; el cron del worker permanece inactivo.


## Matriz de privilegios por columna (2026-12-23)

Se consultó `has_column_privilege` para todas las columnas de `private.tasks`, `task_events`, `project_events`, `project_memory_entries` y `projects`. La consulta fue de solo lectura.

El resultado muestra que authenticated tiene SELECT e INSERT en todas las columnas de las cinco tablas consultadas; también tiene UPDATE en todas las columnas de `tasks`, `task_events`, `project_memory_entries` y `projects`. En `project_events` no tiene UPDATE. Esto confirma que los permisos actuales son amplios a nivel de tabla y no una lista reducida de columnas.

### Consecuencias concretas

- En `tasks`, authenticated puede insertar y actualizar directamente `autonomy_enabled`, además de campos internos del worker como `worker_lock_token`, `worker_lock_until`, `worker_attempts`, `worker_steps`, `next_run_at` y `last_error`. La política RLS limita filas al propietario, pero no restringe columnas. Esto permite alterar la elegibilidad y el estado interno de ejecución sin pasar por una RPC de consentimiento.
- En `task_events`, authenticated puede insertar y actualizar todas las columnas a nivel de privilegio; RLS sin política UPDATE bloquea la actualización directa actual, pero INSERT owner-scoped sigue permitiendo eventos arbitrarios.
- En `project_memory_entries` y `projects`, authenticated tiene INSERT/UPDATE para todas las columnas, sujeto a sus políticas RLS. No debe asumirse que la validación de las RPC es el único camino de escritura.
- En `project_events`, authenticated puede insertar todas las columnas y tiene DELETE de filas propias según la política observada; el historial no es inmutable.

### Requisito para la futura migración

No basta con conceder permisos de columna adicionales mientras permanezca el grant de tabla: los privilegios de tabla siguen habilitando todas las columnas. Si se elige una estrategia de privilegios por columna, primero habrá que revocar el grant amplio correspondiente y después conceder únicamente las columnas imprescindibles para cada operación, verificando que las funciones invoker activas sigan funcionando. Para las tablas cuyo historial o campos internos deban protegerse, será necesario mover las escrituras legítimas a RPC controladas antes de retirar INSERT/UPDATE/DELETE directos.

En particular, la futura migración deberá impedir que authenticated inserte o actualice `autonomy_enabled` y los campos internos del worker directamente; impedir DML arbitrario sobre eventos; y conservar las operaciones de proyecto/memoria a través de entradas controladas con validación owner-scoped. No se aplicó ningún cambio de grants.

**Estado:** solo lectura y documentación. No se modificaron permisos, políticas, funciones, datos ni configuración del worker.


## Ampliación del inventario: escritores de proyectos y memorias globales (2026-12-23)

Una búsqueda adicional de definiciones activas que escriben `private.projects`, `project_memory_entries`, `tasks`, `task_events`, `project_events`, `memories` y `memory_proposals` encontró otras funciones que deben entrar en el análisis de compatibilidad:

- `ia_personal_create_project`: inserta proyectos; actualmente SECURITY INVOKER.
- `ia_personal_archive_memory`: actualiza memorias globales; SECURITY INVOKER.
- `ia_personal_create_memory_proposals`: inserta propuestas de memoria global; SECURITY INVOKER.
- `ia_personal_decide_memory_proposal`: escribe una decisión de propuesta y su memoria/evento asociado; SECURITY INVOKER.

Las funciones ya listadas para tareas, memorias de proyecto, planes y eventos también aparecieron en esta consulta. Todas las funciones de usuario devueltas son propiedad de postgres y SECURITY INVOKER; las dos funciones del worker son SECURITY DEFINER y limitadas a service_role.

Este resultado amplía el alcance de cualquier futura revocación de INSERT/UPDATE: también deben mantenerse la creación de proyectos, el archivo de memorias globales, las propuestas y la decisión sobre propuestas. No se debe asumir que el inventario anterior de tareas y eventos cubría todas las escrituras legítimas de la aplicación. La próxima etapa debe cotejar estas funciones con las rutas de ia-personal-api y las herramientas del chat, y revisar por separado las tablas memories y memory_proposals antes de proponer grants.

**Estado:** inspección de solo lectura. No se modificaron funciones, permisos, políticas, tablas ni datos.


## Rutas activas de memoria y proyectos: cotejo con la API (2026-12-23)

Se recuperó nuevamente el código activo de la Edge Function `ia-personal-api` y se cotejaron las rutas de escritura con las funciones PostgreSQL. La función usa el JWT del usuario y un cliente Supabase con la clave anon; las llamadas RPC se ejecutan con el contexto authenticated del JWT, no con service_role.

### Mapeo de rutas de escritura

| Ruta | RPC utilizada | Observación |
|---|---|---|
| `POST /projects` | `ia_personal_create_project` o wrapper idempotente | Si falta request_id, usa la función base invoker. |
| `POST /projects/{id}/tasks` | `ia_personal_create_project_task` o wrapper idempotente | La ruta conserva compatibilidad sin request_id. |
| `POST /projects/{id}/plan` | `ia_personal_update_project_plan` | request_id opcional; ambas variantes son invoker. |
| `POST /projects/{id}/memory` | `ia_personal_add_project_memory` | Sin request_id en la ruta actual. |
| `POST /projects/{id}/events` | `ia_personal_log_project_event` | request_id opcional. |
| `POST /projects/{id}/memory/{memory_id}/verify` | `ia_personal_set_project_memory_verification` | request_id opcional. |
| `POST /tasks` | `ia_personal_create_task` o wrapper idempotente | Si falta request_id, usa la función base invoker. |
| `POST /tasks/{id}/status` | `ia_personal_set_task_status` | request_id opcional; ambas variantes son invoker. |
| `POST /memories/{id}/archive` | `ia_personal_archive_memory` | Actualiza archived_at; owner check dentro de la RPC. |
| `POST /memory-proposals/{id}/decision` | `ia_personal_decide_memory_proposal` | Solo acepta approved/rejected; owner check y bloqueo de fila. |

La extracción automática de propuestas, cuando está explícitamente habilitada por configuración, llama a `ia_personal_create_memory_proposals` y `ia_personal_create_project_memory_proposals`. La API no ofrece un endpoint de escritura directa de memorias globales: la aprobación de una propuesta crea la memoria mediante la RPC de decisión. Sin embargo, los grants de tabla permiten saltarse esas rutas mediante DML directo autenticado.

### Observaciones de las funciones de memoria global

- `ia_personal_archive_memory` comprueba `auth.uid()`, verifica propietario, bloquea la fila con `FOR UPDATE` y archiva de forma idempotente. Es SECURITY INVOKER.
- `ia_personal_create_memory_proposals` verifica que la conversación pertenezca al usuario, limita cantidad y longitud, valida categoría y evita duplicados pendientes o memorias activas. Es SECURITY INVOKER.
- `ia_personal_decide_memory_proposal` valida decisión, comprueba propietario, bloquea la propuesta, impide decisiones incompatibles repetidas y crea la memoria si se aprueba. Es SECURITY INVOKER.
- `ia_personal_create_project` valida autenticación, slug, nombre y descripción, e inserta con owner_id derivado de auth.uid(). Es SECURITY INVOKER.

Estas validaciones son buenas dentro de la RPC, pero no protegen frente a INSERT/UPDATE directo si authenticated conserva grants de tabla y políticas RLS owner-scoped.

### Riesgo adicional confirmado en tablas de memoria

Las tablas `private.memories` y `private.memory_proposals` tienen RLS owner-scoped, pero authenticated conserva SELECT, INSERT y UPDATE a nivel de tabla. Por tanto, una sesión puede crear o alterar directamente sus memorias y propuestas, incluido el estado de una propuesta, sin ejecutar `ia_personal_decide_memory_proposal`. RLS impide afectar filas de otros propietarios, pero no obliga a seguir el flujo de validación/aprobación de la RPC.

Las tablas `projects` y `project_memory_entries` también permiten INSERT/UPDATE/DELETE directos para filas propias. Por consiguiente, cualquier endurecimiento debe abarcar las cuatro familias (memories, memory_proposals, projects y project_memory_entries), además de tasks y eventos, y mantener todas las rutas legítimas mediante RPC compatibles.

### Consecuencia para el diseño de la migración

El objetivo no es bloquear al propietario para que no pueda administrar sus datos, sino hacer que las mutaciones con significado de estado pasen por operaciones verificadas. Lecturas owner-scoped pueden conservarse. Las escrituras deben moverse a RPC controladas con validación de propietario, transición de estado, idempotencia cuando corresponda y auditoría protegida; después se retiran grants DML directos. No se deben crear RPC SECURITY DEFINER genéricas que acepten tabla/columna arbitraria. Cada operación debe tener una función específica, argumentos estrictos, `search_path = ''`, nombres cualificados y EXECUTE mínimo.

Antes de revocar grants, hay que actualizar o confirmar todas las rutas que hoy llaman funciones invoker y comprobar el comportamiento de llamadas anidadas desde wrappers definer. No se puede cambiar solamente el endpoint: hay clientes existentes y rutas sin request_id que deben seguir funcionando durante la transición.

**Estado:** cotejo de código activo y SQL de solo lectura. No se ejecutó DML ni se modificaron funciones, grants, RLS, Edge Functions o datos de producción.


## Diseño propuesto para encapsular escrituras sin romper compatibilidad (2026-12-23)

A partir de los grants efectivos, las definiciones de RPC y las rutas activas de `ia-personal-api`, se establece el siguiente diseño como propuesta técnica para una futura migración. No se ejecutó ni se creó SQL de producción.

### Patrón recomendado

1. Mantener las funciones base actuales como implementación interna inicialmente, con validación de `auth.uid()`, propietario y reglas de negocio.
2. Crear una RPC de entrada específica por operación que conserve los argumentos y el formato de retorno que necesita la API. La entrada será `SECURITY DEFINER`, propiedad de un rol confiable, con `SET search_path = ''`, nombres de esquema cualificados, validación explícita de `auth.uid()` y de propiedad, y límites estrictos de argumentos.
3. La RPC controlada llamará a la función base `SECURITY INVOKER`. Al ejecutarse desde el contexto del definidor, la función invoker heredará los privilegios de ese invocador. El JWT y su claim siguen disponibles para `auth.uid()`; aun así, esta cadena debe probarse con sesiones JWT reales en un entorno de pruebas antes de depender de ella.
4. Actualizar la Edge Function para llamar a las RPC controladas. Mantener las variantes sin `request_id` durante la transición y las rutas idempotentes existentes; no introducir una idempotencia ficticia generando un UUID nuevo por reintento.
5. Solo después de que todas las rutas legítimas usen esas entradas, retirar los grants directos DML de `authenticated` sobre las tablas privadas. Conservar SELECT owner-scoped donde sea necesario.
6. Revocar EXECUTE de las funciones internas a `authenticated` únicamente cuando todas las llamadas legítimas hayan migrado a las entradas controladas. Las RPC públicas de entrada conservarán EXECUTE solo para los roles que deban usarlas; nunca para anon.

Este patrón aprovecha la lógica de validación ya existente y evita reescribir todas las operaciones en una única migración. No se deben convertir indiscriminadamente todas las funciones base a SECURITY DEFINER: el límite privilegiado debe estar en entradas pequeñas y específicas, no en funciones genéricas.

### Inventario de entradas controladas necesarias

Como mínimo, deben cubrirse las rutas actuales siguientes:

- Crear proyecto; crear tarea personal; crear tarea de proyecto.
- Actualizar estado de tarea; actualizar plan de proyecto.
- Agregar memoria de proyecto; verificar memoria de proyecto; registrar evento de proyecto.
- Archivar memoria global; crear propuestas globales y de proyecto; decidir propuesta.
- Cualquier flujo adicional de conversación/memoria que inserte o actualice estas tablas desde el chat o procesos de fondo.

Los wrappers idempotentes de creación de proyecto y tareas ya existen como SECURITY DEFINER y pueden conservarse, tras pruebas. Las rutas sin request_id requieren entradas controladas equivalentes que mantengan su semántica actual o una actualización coordinada del cliente que introduzca request_id estable. No se revocarán permisos hasta resolver este punto.

### Separación de permisos por tabla

- `tasks`: retirar INSERT/UPDATE directo; en especial proteger `autonomy_enabled` y todos los campos internos del worker. La lectura puede continuar por RPC o SELECT owner-scoped.
- `task_events`: retirar INSERT/UPDATE directo y generar eventos únicamente desde operaciones controladas; no aceptar eventos arbitrarios como consentimiento.
- `project_events`: retirar INSERT/DELETE directo después de cubrir el registro legítimo por RPC; no tratar estos eventos como un registro inmutable de autorización.
- `memories` y `memory_proposals`: retirar INSERT/UPDATE directo para que las propuestas solo cambien de estado mediante la RPC de decisión y el archivo mediante la RPC de archivo.
- `projects` y `project_memory_entries`: retirar DML directo después de cubrir todas las operaciones de proyecto, plan y memoria con RPC controladas.

Los permisos deben revocarse explícitamente de `anon` y `authenticated` según corresponda, comprobando ACL de tabla y columna y políticas RLS. RLS seguirá siendo defensa adicional de aislamiento por propietario; no sustituye los grants SQL.

### Consentimiento de autonomía separado

La autonomía se manejará en una tabla privada dedicada, no en `tasks.autonomy_enabled` modificable por el cliente ni en eventos genéricos. Propuesta de campos: propietario, tarea, versión de política, decisión, fecha de concesión, fecha de revocación, identificador de solicitud y metadatos mínimos de auditoría. Debe tener FK compuesta o validación equivalente que garantice que la tarea pertenece al propietario, unicidad por tarea/versión o solicitud según la semántica elegida, y transiciones idempotentes.

La RPC de concesión requiere autenticación y consentimiento explícito del propietario; la RPC de revocación debe detener pasos futuros del worker. El worker solo reclama tareas con consentimiento vigente, versión aceptada y sin revocación. El campo heredado `autonomy_enabled` se mantendrá temporalmente como compatibilidad interna, pero su valor no será autoridad de consentimiento. El default debe cambiar a false en la misma etapa en que el nuevo gate esté listo y probado, antes de cualquier activación del cron.

### Secuencia de entrega y pruebas bloqueantes

A. Completar inventario de accesos directos desde todos los clientes y funciones, no solo `ia-personal-api`.
B. Crear migración aditiva con tabla/RPC de consentimiento y entradas controladas, sin retirar grants todavía.
C. Actualizar la Edge Function y clientes para usar las entradas controladas; ejecutar pruebas de contrato para argumentos, retornos, errores e idempotencia.
D. En staging, probar JWT de dos propietarios y anon: lectura/escritura cruzada bloqueada; DML directo bloqueado; RPC válida owner-scoped; llamada directa a función interna bloqueada; wrapper válido; reintento idempotente; eventos no pueden falsificar consentimiento.
E. Probar consentimiento ausente, concedido, pausado y revocado; el worker no reclama tareas sin permiso y no inicia pasos nuevos después de revocación. Probar expiración/lease y reintentos.
F. Solo con todas las pruebas verdes, añadir revocaciones de grants y cambiar default a false. Mantener cron inactivo hasta una aprobación separada y una revisión de seguridad final.

### Límites y decisiones pendientes

- Falta revisar exhaustivamente si algún cliente Android/web consulta o modifica estas tablas directamente fuera de la Edge Function; el cambio de grants no debe prepararse hasta cerrar ese inventario.
- Hay que comprobar si funciones existentes anidadas y triggers dependen de DML de authenticated; las pruebas staging deben cubrirlos.
- La política local del teléfono y el consentimiento de autonomía del worker son controles separados: ninguno puede ampliar los permisos del otro.
- No se implementará ninguna acción externa del worker como parte de esta migración. El worker actual sigue limitado a planificación interna.

**Estado:** diseño documentado, no aplicado. No se modificaron permisos, políticas, funciones, datos, Edge Functions ni cron de producción.


## Segunda pasada: privilegios por columna, triggers y clientes (2026-12-23)

### Matriz efectiva de privilegios de authenticated

Se comprobó `has_table_privilege` y `has_column_privilege` para todas las columnas de las siete tablas. Los grants son amplios y se aplican a todas las columnas existentes:

| Tabla | SELECT | INSERT | UPDATE | DELETE |
|---|---:|---:|---:|---:|
| `memories` | Sí | Sí | Sí | No |
| `memory_proposals` | Sí | Sí | Sí | No |
| `projects` | Sí | Sí | Sí | Sí |
| `project_memory_entries` | Sí | Sí | Sí | Sí |
| `project_events` | Sí | Sí | No | Sí |
| `tasks` | Sí | Sí | Sí | No |
| `task_events` | Sí | Sí | Sí | No |

La concesión incluye columnas sensibles. En `tasks`, authenticated puede insertar/actualizar `autonomy_enabled`, `next_run_at`, `worker_lock_token`, `worker_lock_until`, `worker_attempts`, `worker_steps` y `last_error`. En `memory_proposals`, puede cambiar directamente `status`, `decided_at` y `verification_status`. En `memories`, puede editar `owner_id`, contenido y `archived_at` sujeto a las políticas RLS actuales. En proyectos y memoria de proyecto puede modificar directamente todos los campos, siempre sujeto al alcance de filas permitido por RLS.

Esto confirma que el futuro cierre no debe limitarse a revocar INSERT/UPDATE de tasks: debe cubrir también las tablas de memoria y proyecto. Para evitar una interrupción, se recomienda migrar por familias funcionales y conservar SELECT mientras las pantallas lo necesiten.

### Triggers y constraints

En las siete tablas se observaron solo dos triggers de usuario:
- `memories_set_updated_at` en `private.memories` → `private.set_updated_at()`.
- `tasks_set_updated_at` en `private.tasks` → `private.set_updated_at()`.

Ambos ejecutan una función `SECURITY INVOKER`. No se encontraron triggers de usuario en `memory_proposals`, `projects`, `project_memory_entries`, `project_events` ni `task_events`.

Las claves foráneas compuestas de tareas/proyectos/eventos vinculan `(id, owner_id)`, lo que ayuda a evitar referencias cruzadas entre propietarios. `project_events` también referencia proyectos por `(project_id, owner_id)`; `task_events` referencia tareas por `(task_id, owner_id)`. Las constraints CHECK restringen estados, prioridades, categorías y tipos de memoria/evento, pero no sustituyen las reglas de transición de las RPC ni constituyen consentimiento.

### Revisión de clientes y rutas activas

Se recuperó el código activo de la Edge Function desplegada `ia-personal-api`. Las operaciones de escritura de proyectos, tareas, planes, memorias de proyecto, eventos, verificación/archivo de memoria y decisiones de propuestas se hacen mediante RPC; no se detectó uso de `.from(...)` directo en esa función. Se confirmaron rutas con y sin `request_id`:

- Crear proyecto: wrapper idempotente si hay request_id; función base si no.
- Crear tarea personal y tarea de proyecto: wrapper idempotente si hay request_id; función base si no.
- Cambiar estado de tarea, plan, verificación de memoria y registro de eventos: overload con request_id opcional.
- Agregar memoria de proyecto, archivar memoria y decidir propuesta: función base sin request_id en el endpoint REST.
- El flujo interno de propuestas usa RPC específicas para memoria global y memoria de proyecto.
- Las herramientas de chat de proyecto usan wrapper idempotente para crear tareas y overload idempotente para plan/estado.

El archivo `ia-personal-web` es una página HTML servida por Edge Function; el archivo `app.js` del repositorio no mostró llamadas directas a tablas ni RPC. El repositorio contiene Android nativo y no se encontró otro cliente JS/TS evidente en el árbol revisado. Esto no demuestra que no existan clientes externos o builds no versionados: antes de revocar grants debe confirmarse el inventario de consumidores y las llamadas desde la aplicación Android instalada.

### Consecuencia para el plan

La API desplegada ya centraliza sus escrituras en RPC, por lo que se puede migrar el backend sin cambiar el contrato HTTP de las rutas existentes si se conservan los nombres/retornos de la capa API. La siguiente tarea concreta es clasificar las RPC existentes como entradas públicas de usuario o implementación interna, mover las segundas a un esquema no expuesto o retirarles EXECUTE a authenticated solo después de adaptar las llamadas. No se deben revocar permisos de tabla todavía: las funciones actuales son mayormente SECURITY INVOKER y dependen de los grants actuales.

**Estado:** inspección de solo lectura. Sin cambios de esquema, grants, RLS, funciones, datos, Edge Functions ni cron.


## Clasificación de RPC de escritura y decisión de encapsulación (2026-12-23)

Se volvió a consultar el catálogo PostgreSQL para las RPC que usa `ia-personal-api`. Todas las funciones de escritura de usuario enumeradas abajo tienen `search_path=''`, propietario `postgres`, `SECURITY INVOKER` y EXECUTE para `authenticated`, excepto los tres wrappers idempotentes de creación que ya son `SECURITY DEFINER`. Todas las funciones de escritura examinadas usan `auth.uid()` y referencias a `owner_id`; las funciones con idempotencia bloquean filas de solicitud o entidad según su implementación.

### Clasificación observada

| Operación | RPC actual | Seguridad actual | Uso desde API |
|---|---|---|---|
| Crear proyecto | `ia_personal_create_project` | INVOKER | Base si falta request_id; wrapper idempotente si está presente |
| Crear tarea | `ia_personal_create_task` | INVOKER | Base si falta request_id; wrapper idempotente si está presente |
| Crear tarea de proyecto | `ia_personal_create_project_task` | INVOKER | Base si falta request_id; wrapper idempotente si está presente |
| Cambiar estado de tarea | `ia_personal_set_task_status` | INVOKER, dos overloads | request_id opcional |
| Actualizar plan | `ia_personal_update_project_plan` | INVOKER, dos overloads | request_id opcional |
| Registrar evento | `ia_personal_log_project_event` | INVOKER, dos overloads | request_id opcional |
| Verificar memoria de proyecto | `ia_personal_set_project_memory_verification` | INVOKER, dos overloads | request_id opcional |
| Agregar memoria de proyecto | `ia_personal_add_project_memory` | INVOKER | Sin request_id en ruta REST |
| Crear propuestas globales/de proyecto | `ia_personal_create_memory_proposals`, `ia_personal_create_project_memory_proposals` | INVOKER | Flujo interno de la API |
| Archivar memoria | `ia_personal_archive_memory` | INVOKER | Sin request_id en ruta REST |
| Decidir propuesta | `ia_personal_decide_memory_proposal` | INVOKER | Sin request_id en ruta REST |

Los tres wrappers `ia_personal_create_project_idempotent`, `ia_personal_create_task_idempotent` y `ia_personal_create_project_task_idempotent` son `SECURITY DEFINER`, comprueban `auth.uid()`, exigen request_id, registran el payload y bloquean la fila de idempotencia. Llaman a la función base correspondiente. El patrón de wrapper privilegiado + base invoker es ya usado en producción para esas tres operaciones.

### Recomendación refinada: conservar nombres y contratos RPC

La alternativa con menos cambios de contrato es convertir, en una migración futura y tras revisar cada cuerpo completo, las RPC de escritura de usuario que hoy son INVOKER en funciones de entrada `SECURITY DEFINER` con `search_path=''`, manteniendo nombres, argumentos, retornos y validaciones explícitas de `auth.uid()`/propietario. Las tres funciones idempotentes existentes sirven como precedente técnico, pero no como prueba suficiente para convertir todas automáticamente.

Con este enfoque, la Edge Function puede seguir llamando los mismos nombres, incluidos overloads sin request_id, mientras el DML directo se revoca de forma coordinada. Las funciones de lectura pueden permanecer INVOKER con SELECT owner-scoped. Las funciones internas que solo deben invocar workers deben permanecer inaccesibles a authenticated y anon.

Antes de adoptar el patrón en cada función hay que confirmar:
- Cada camino de escritura obtiene el propietario exclusivamente de `auth.uid()`, nunca de un argumento confiado.
- Cada ID de proyecto, tarea, memoria, conversación y propuesta se resuelve con filtro owner_id antes de leer/modificar.
- Los nested calls y triggers funcionan bajo el contexto privilegiado esperado y no exponen operaciones adicionales.
- Los argumentos JSON/texto tienen límites de tamaño, campos permitidos, enumeraciones y validación de valores; los errores no filtran datos de otros propietarios.
- La función no acepta que el cliente establezca owner_id, estados internos, fechas de decisión, campos del worker o consentimiento.
- EXECUTE se revoca de PUBLIC y anon; solo authenticated recibe acceso a las entradas de usuario. Las funciones internas se dejan sin EXECUTE para authenticated.

### No revocar todavía

Aunque la Edge Function ya centraliza sus escrituras en RPC, las funciones base actuales necesitan privilegios DML por ser INVOKER. Por eso no se deben revocar ahora los grants de tablas ni EXECUTE de las funciones base. Primero se implementará una migración aditiva en una rama aislada, se probarán todas las funciones con JWT real, y solo en una fase posterior se aplicará el cierre de DML. No se tocará la API ni el APK hasta disponer de pruebas de contrato y de compatibilidad.

### Pruebas específicas para el cambio de contexto

- Invocar cada RPC con JWT de usuario A y comprobar que solo opera sobre filas de A.
- Invocar con JWT de usuario B usando IDs de A; debe devolver not-found/conflict sin revelar contenido.
- Invocar sin JWT y como anon; debe fallar antes de cualquier escritura.
- Invocar RPC desde Edge Function con JWT de usuario y verificar que `auth.uid()` conserva el usuario real aunque la función sea SECURITY DEFINER.
- Verificar que un usuario no puede ejecutar las funciones internas de worker ni modificar tablas directamente después del cierre.
- Probar todos los overloads, rutas con request_id y rutas sin request_id, incluyendo reintentos concurrentes.
- Probar eventos, memoria, propuesta aprobada/rechazada y transiciones de estado sin permitir que el usuario altere columnas de auditoría o del worker.

**Conclusión:** hay un patrón técnico viable que puede mantener los contratos actuales de la API. Todavía no hay migración SQL de aplicación ni prueba de staging; este documento no autoriza cambios en producción.


## Revisión de estrategia de privilegios para tareas (2026-12-23)

La revisión de privilegios por columna añade una precisión importante a la propuesta anterior: **no se debe convertir en bloque todas las RPC `SECURITY INVOKER` a `SECURITY DEFINER`**. Supabase advierte que `SECURITY DEFINER` ejecuta con los privilegios del propietario y puede eludir RLS; solo debe usarse cuando sea estrictamente necesario y con controles demostrables. La estrategia debe priorizar permisos mínimos por columna y mantener `SECURITY INVOKER` cuando sea viable.

### Evidencia adicional del catálogo

- `authenticated` tiene actualmente privilegios `INSERT` y `UPDATE` por columna sobre todas las columnas de `private.tasks`, incluida `autonomy_enabled` y los campos internos del worker (`worker_attempts`, `worker_lock_token`, `worker_lock_until`, `worker_steps`, `last_error`, `next_run_at`). Esto confirma que el problema no es solo el permiso amplio de tabla: el rol dispone de acceso efectivo a esas columnas.
- `authenticated` también tiene `INSERT` y `UPDATE` por columna sobre `private.task_events`. La política RLS de UPDATE sigue sin permitir actualizaciones, por lo que ese privilegio no basta para modificar filas actualmente; aun así, el permiso sobrante debe revisarse.
- La consulta se limitó a los grants de `authenticated` y `anon`; no demuestra por sí sola qué permisos heredados o concedidos a otros roles podrían existir. La revisión final debe incluir `has_table_privilege` y `has_column_privilege` para los roles efectivos y revisar grants a `PUBLIC`.

### Corrección de la estrategia

1. No aplicar un cambio masivo de `SECURITY INVOKER` a `SECURITY DEFINER`.
2. Para `tasks`, diseñar una matriz de columnas mínimas por operación y por RPC, incluyendo las escrituras que hacen las funciones actuales. Antes de revocar permisos de tabla, verificar el efecto de sustituirlos por grants de columna: PostgreSQL combina permisos de tabla y columna, por lo que un grant de tabla existente debe retirarse para que la lista por columna sea realmente restrictiva.
3. No conceder a `authenticated` columnas de autonomía ni campos internos del worker solo para que una RPC invoker pueda escribirlas. Si una operación legítima necesita modificar esos campos, separar esa operación en una función privilegiada muy acotada, con `search_path` vacío, comprobación de `auth.uid()` y propietario, argumentos estrictos, `EXECUTE` revocado a `PUBLIC`/`anon` y pruebas específicas. No convertir otras funciones ni ampliar privilegios por comodidad.
4. Revisar especialmente `ia_personal_set_task_status`: su variante actual actualiza estado y fechas, pero también limpia `worker_lock_token` y `worker_lock_until`. No retirar esos campos de los permisos ni cambiar la función hasta demostrar con pruebas que la revocación/lease del worker sigue siendo segura. La variante sin `request_id` también debe conservar su contrato mientras haya rutas que la invoquen.
5. `task_events` debe tratarse como historial: mantener inserción solo a través de caminos owner-scoped validados; eliminar UPDATE directo si se confirma que ningún cliente ni función invoker depende de él. No asumir que RLS por sí sola hace inmutable el historial.
6. Mantener `autonomy_enabled` con default actual sin modificar por ahora; el cron sigue inactivo. La corrección futura de default a `false` y el consentimiento explícito son una migración separada, revisable y probada, no parte de una revocación improvisada de grants.
7. Antes de cualquier migración, verificar funciones anidadas, triggers, permisos efectivos, rutas de API y pruebas de regresión con JWT real de al menos dos propietarios. No se ejecutó DDL ni se cambió producción en esta etapa.

**Conclusión revisada:** el camino más seguro es reducir privilegios de forma granular y preservar `SECURITY INVOKER` siempre que sea posible. `SECURITY DEFINER` queda reservado a operaciones internas estrictamente necesarias y aisladas; no es una solución general para evitar errores de permisos.


## Matriz de escrituras de las RPC de tareas (2026-12-23)

Se recuperaron las definiciones completas activas de las RPC de creación y cambio de estado, y se cotejaron con los puntos de llamada de `supabase/functions/ia-personal-api/index.ts` en `main`. La inspección fue de solo lectura.

### Operaciones y columnas que escriben

| Operación | RPC de entrada | Escrituras observadas |
|---|---|---|
| Crear tarea independiente | `ia_personal_create_task` | `tasks(owner_id,title,description,priority,due_at)`; `task_events(task_id,owner_id,event_type,note)` |
| Crear tarea de proyecto | `ia_personal_create_project_task` | Las columnas anteriores, más `tasks.project_id`; también `project_events(owner_id,project_id,event_type,title,details,source_ref)` |
| Cambiar estado (con request_id) | `ia_personal_set_task_status(uuid,text,text,text,uuid)` | `tasks.status, started_at, completed_at, next_run_at, worker_lock_token, worker_lock_until, updated_at`; inserta `task_events(task_id,owner_id,event_type,note,metadata,client_request_id)`; si pertenece a un proyecto inserta `project_events(owner_id,project_id,event_type,title,details,source_ref,client_request_id)` |
| Cambiar estado (sin request_id) | `ia_personal_set_task_status(uuid,text,text,text)` | Actualiza las mismas columnas de `tasks`; inserta `task_events(task_id,owner_id,event_type,note)`; si pertenece a un proyecto inserta `project_events(owner_id,project_id,event_type,title,details,source_ref)` |

Las dos funciones de creación validan que exista `auth.uid()`; la de proyecto además comprueba que el proyecto pertenezca al usuario y esté activo. Las dos variantes de cambio de estado buscan la tarea por `id` y `owner_id=auth.uid()`, bloquean la fila con `FOR UPDATE`, validan los estados permitidos y el estado esperado. La variante idempotente comprueba también el `request_id` y que el contenido coincida con el evento previo.

### Llamadas reales de la API

- `POST /tasks` llama a `ia_personal_create_task_idempotent` cuando recibe `request_id`; si no, llama directamente a `ia_personal_create_task`.
- `POST /projects/{id}/tasks` sigue el mismo patrón con `ia_personal_create_project_task_idempotent` o la función base.
- `POST /tasks/{id}/status` llama directamente a la variante de `ia_personal_set_task_status` con o sin `request_id`.
- Las herramientas del chat de proyecto llaman a la variante con `request_id` para cambiar estados.
- Los wrappers idempotentes de creación son `SECURITY DEFINER`, fijan `search_path` vacío, validan `auth.uid()` y propietario de la clave de idempotencia, y luego llaman a las funciones base. Las funciones base permanecen `SECURITY INVOKER`.

### Trigger y efecto sobre permisos

La tabla `private.tasks` tiene un trigger `BEFORE UPDATE` llamado `tasks_set_updated_at`, que ejecuta `private.set_updated_at()`. Esa función es `SECURITY INVOKER`, fija `search_path` vacío y solo asigna `NEW.updated_at := now()`. No hay trigger de usuario observado en `task_events`.

### Consecuencias para la futura migración

1. Los permisos de `tasks` no deben reducirse a una lista que omita `project_id` (creación de tareas dentro de proyectos) ni los campos de transición que actualmente modifica `ia_personal_set_task_status`.
2. La función de cambio de estado también limpia `worker_lock_token` y `worker_lock_until`. Esos dos campos no deben quedar editables directamente por el cliente. Para preservar la función invoker sin concederlos al usuario, habrá que separar esa limpieza en una operación interna acotada, o rediseñar y probar la transición/lease en una migración posterior. No se debe quitar la limpieza sin una prueba de concurrencia con el worker.
3. Las funciones base sin `request_id` siguen siendo caminos reales de la API; no se pueden retirar sus permisos subyacentes mientras esos caminos continúen activos. Una futura migración puede exigir claves idempotentes solo después de actualizar y probar todos los clientes.
4. Para `task_events`, el objetivo es que el cliente no pueda insertar eventos arbitrarios ni actualizar eventos directamente. Sin embargo, las RPC invoker actuales insertan eventos, por lo que primero hay que encapsular esas inserciones de forma segura o conservar temporalmente los permisos mínimos necesarios. La política RLS owner-scoped no convierte por sí sola el historial en inmutable.
5. Esta matriz enumera las columnas que aparecen en las escrituras de estas RPC; no constituye todavía una lista de GRANT/REVOKE ejecutable. Faltan pruebas con JWT real, comprobación de permisos efectivos de roles heredados/PUBLIC, y verificación de todas las rutas de cliente antes de preparar SQL de cambio.

**Estado:** análisis de código y catálogos únicamente. No se modificaron grants, funciones, triggers, RLS, datos ni cron en Supabase.
