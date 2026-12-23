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
