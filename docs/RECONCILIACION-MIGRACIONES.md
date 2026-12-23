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