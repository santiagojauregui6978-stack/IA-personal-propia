# Auditoría de divergencia del historial de migraciones

**Fecha de consulta:** 2026-12-18  
**Proyecto Supabase:** `nyoaaaapshdptqiwjtpv`  
**Alcance:** solo lectura. No se ejecutaron migraciones ni se modificó la base.

## Resultado

Se compararon los nombres de los archivos `supabase/migrations/*.sql` de la rama auditada con los registros de `supabase_migrations.schema_migrations` del proyecto remoto.

| Grupo | Cantidad |
|---|---:|
| Registros remotos | 49 |
| Archivos locales | 36 |
| Nombres presentes en ambos | 30 |
| Solo en el historial remoto | 19 |
| Solo en archivos locales | 6 |

De los 30 nombres coincidentes, solo 11 tienen también el mismo prefijo de versión. En los otros 19, el nombre coincide pero el timestamp/version difiere. Por lo tanto, no alcanza con comparar únicamente los timestamps ni con asumir que los nombres iguales demuestran que el contenido aplicado es idéntico.

## Registros remotos sin archivo local con el mismo nombre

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
| 20261217113251 | 20261217110000_cancel_pending_device_commands_on_revoke |
| 20261217115904 | 20261217113000_serialize_device_pairing_sessions_per_owner |
| 20261217125741 | 20261217180000_link_phone_commands_to_conversations |
| 20261217164905 | avoid_duplicate_events_for_existing_project_memory |

## Archivos locales sin registro remoto con el mismo nombre

| Versión local | Nombre |
|---|---|
| 20261217000000 | project_planning |
| 20261217110000 | cancel_pending_device_commands_on_revoke |
| 20261217113000 | serialize_device_pairing_sessions_per_owner |
| 20261217165500 | avoid_duplicate_project_memory_events |
| 20261217180000 | link_phone_commands_to_conversations |
| 20261217230000 | restrict_private_trigger_function_execute |

## Interpretación y límites

- Los 19 registros remotos sin archivo local podrían corresponder a migraciones cuyos archivos no están en esta rama o a cambios aplicados desde otra fuente. La comparación de nombres no permite determinar su contenido.
- Los seis archivos locales sin registro remoto no deben ejecutarse de nuevo sin comprobar primero sus efectos en el esquema y su contenido exacto.
- Los nombres coincidentes con timestamps distintos necesitan cotejo de contenido y de efectos; no se deben renombrar ni registrar como aplicados por conjetura.
- Esta auditoría no demuestra por sí sola que el esquema remoto esté correcto o incorrecto. Solo documenta divergencias del historial.

## Procedimiento seguro antes de cualquier reconciliación

1. Obtener una copia de seguridad/exportación verificable y confirmar el entorno y proyecto.
2. Recuperar los archivos SQL originales faltantes desde sus commits o fuente autorizada, sin reconstruirlos a ciegas.
3. Comparar el SQL exacto y sus efectos con el esquema remoto y el historial de migraciones.
4. Preparar un plan de reconciliación revisable, indicando por cada versión si corresponde restaurar un archivo, corregir historial o aplicar una migración nueva.
5. No ejecutar `db push`, migraciones, cambios de historial ni SQL correctivo hasta contar con revisión y autorización explícita.

**Estado:** auditoría documentada; reconciliación pendiente. No se hicieron cambios en Supabase.
