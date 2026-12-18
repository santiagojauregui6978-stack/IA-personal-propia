# Arquitectura de alcances de memoria

## Objetivo

Permitir que IA Personal Propia recuerde preferencias personales útiles en cualquier conversación sin trasladar decisiones, datos ni avances de un proyecto a otro.

La memoria personal general y la memoria de cada proyecto son ámbitos distintos. Compartir una memoria entre ámbitos debe ser una decisión explícita, no una inferencia del modelo.

## Estado comprobado (18-12-2026)

- `private.memories` contiene recuerdos generales del propietario y no tiene una columna de proyecto ni de alcance.
- `private.memory_proposals` almacena propuestas generales para aprobación del propietario.
- `private.project_memory_entries` guarda recuerdos con `owner_id` y `project_id`, y un estado de verificación.
- `ia_personal_get_chat_context` devuelve a la API recuerdos generales, conversaciones recientes y tareas generales, además del contexto del proyecto actual.
- La API de chat filtra ese resultado antes de construir el contexto del modelo: en una conversación de proyecto envía el contexto de ese proyecto y no envía recuerdos generales; tampoco envía las conversaciones o tareas globales.
- La API recupera continuidad solo de conversaciones cuyo `project_id` coincide exactamente con el proyecto activo.
La RPC `ia_personal_get_conversation_summary_input(uuid)` valida propietario, pero no recibe alcance. La defensa preparada la limita a conversaciones generales (`project_id IS NULL`). Para conversaciones de proyecto, la API y la interfaz usan `ia_personal_get_project_conversation_summary_input(uuid,uuid)`, que exige que el `project_id` esperado coincida exactamente con el de la conversación. Esto evita errores de alcance en las llamadas de continuidad y de resumen; el propietario sigue pudiendo consultar sus propios proyectos indicando el identificador correspondiente, pero una llamada no puede disfrazar una conversación de otro proyecto como perteneciente al proyecto activo.
- Las propuestas automáticas de conversaciones de proyecto se dirigen a `ia_personal_create_project_memory_proposals`; las conversaciones generales usan `ia_personal_create_memory_proposals`.
- La extracción automática y la actualización automática de resúmenes permanecen desactivadas salvo habilitación explícita.

- Hallazgo adicional: `ia_personal_get_chat_context(uuid)` validaba propietario, pero su definición remota devolvía memoria general, conversaciones recientes y tareas de todos los proyectos del mismo propietario. La API filtraba ese resultado antes de enviarlo al modelo, pero la RPC era invocable directamente por `authenticated`. Se preparó `supabase/patches/20261218-guard-chat-context-scope.sql`: en chats generales limita conversaciones y tareas a `project_id IS NULL`; en chats de proyecto devuelve listas vacías para memoria/conversaciones/tareas globales y solo agrega `ia_personal_get_project_context` del proyecto asociado al chat. El parche no se ejecutó y requiere pruebas aisladas; previene mezcla accidental de contexto, no impide que el propietario consulte voluntariamente sus propios proyectos mediante sus IDs.

- La función remota `public.ia_personal_create_memory_proposals(uuid,jsonb)` está como `SECURITY INVOKER`, con `search_path` vacío, propietaria `postgres` y ACL observada `{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}`.
- La definición remota actual valida que la conversación pertenezca al propietario, pero no comprueba que `project_id IS NULL`. Por eso una llamada directa a esa RPC podría proponer como general una memoria nacida en una conversación de proyecto, aunque la API hoy elija la RPC correcta.
- El parche de revisión agrega la lectura de `project_id` y rechaza conversaciones de proyecto con `conversation_scope_mismatch`. Se comparó su cuerpo con la función remota: fuera de la declaración auxiliar y del nuevo control de alcance, el cuerpo restante coincide tras normalizar espacios y comentarios. No contiene sentencias `GRANT` ni `REVOKE`; la ACL actual quedó documentada para verificar su conservación.
- El parche sigue sin ejecutarse. Esta inspección no altera la base ni confirma comportamiento de runtime bajo sesiones reales.

Esta descripción refleja el código de la rama auditada y las definiciones SQL consultadas en modo de solo lectura. No implica que las PR estén fusionadas ni desplegadas.

## Regla funcional deseada

### 1. Memoria personal general

Puede estar disponible en cualquier proyecto únicamente cuando el propietario haya aprobado expresamente que el dato sea transversal.

Ejemplos de categorías potencialmente transversales:
- Idioma y estilo de comunicación.
- Preferencias de interfaz y accesibilidad.
- Preferencias de interacción con el asistente.
- Restricciones generales que el propietario quiera aplicar a todos sus proyectos.

No debe contener por defecto:
- Decisiones de arquitectura o producto de Lobow, Marketing IA u otro proyecto.
- Presupuestos, precios, claves, credenciales o datos de clientes.
- Tareas, hitos, bloqueos o planes de un proyecto.
- Datos privados que no sean necesarios para la tarea actual.

### 2. Memoria de proyecto

Cada entrada pertenece a un único `project_id`. Incluye decisiones, requisitos, avances, bloqueos, referencias y próximos pasos de ese proyecto.

Una conversación de un proyecto solo puede recuperar:
- Memoria personal general marcada como transversal y aprobada.
- Memoria, tareas, plan, eventos y resúmenes del proyecto activo.

Nunca debe recuperar memoria ni resúmenes de otro proyecto.

### 3. Conversaciones generales

Pueden usar memoria personal general y contexto general. No deben incorporar automáticamente contenido de proyectos. Para trasladar una decisión de proyecto a la memoria general, el propietario debe pedirlo de forma explícita y aprobar el alcance.

## Reglas de escritura y aprobación

1. Una propuesta nacida dentro de un proyecto se guarda primero en ese proyecto.
2. Una propuesta nacida en una conversación general se guarda como propuesta personal general.
3. El modelo no puede convertir por sí solo una decisión de proyecto en memoria transversal.
4. La promoción de una memoria de proyecto a memoria personal general requiere una acción explícita del propietario, con vista previa del texto y confirmación.
5. Rechazar o archivar una memoria no debe eliminar el historial del proyecto ni alterar otros ámbitos.
6. Si no se puede determinar el alcance con certeza, no se comparte: se conserva en el proyecto de origen o se pide confirmación.

## Controles técnicos pendientes

- Añadir una defensa en la base de datos para que la función de propuestas generales rechace conversaciones con `project_id` no nulo. Actualmente la API elige la función adecuada, pero la función general inspeccionada valida propiedad de la conversación y no exige que sea general.
- Mantener la defensa equivalente en la función de propuestas de proyecto: exigir una conversación asociada a un proyecto válido y guardar usando ese proyecto, nunca uno recibido libremente del cliente.
- Definir un mecanismo explícito y auditable para marcar recuerdos personales como transversales. No inferirlo únicamente por categoría, etiquetas o palabras del contenido.
- Actualizar el constructor de contexto para incluir en chats de proyecto solo recuerdos transversales aprobados y el proyecto exacto.
- Limitar `ia_personal_get_chat_context` para que las RPC directas respeten el alcance del chat: conversaciones generales solo ven chats/tareas generales; chats de proyecto no reciben colecciones globales y solo reciben su proyecto actual.
- Limitar `ia_personal_get_conversation_summary_input` a conversaciones generales y usar `ia_personal_get_project_conversation_summary_input` para conversaciones de proyecto, validando el identificador esperado en cada llamada.
- Añadir pruebas con dos proyectos independientes y una memoria transversal: A no recibe B; B no recibe A; ambos reciben solo la memoria transversal aprobada.
- Probar también intentos de invocar directamente las RPC de propuestas con una conversación del alcance equivocado.

## Parche de revisión adicional (18-12-2026)

- `supabase/patches/20261218-guard-project-summary-scope.sql` redefine la RPC general para rechazar conversaciones con proyecto y agrega una RPC de proyecto que valida propietario y coincidencia exacta del proyecto esperado.
- La API, la continuidad entre conversaciones y la interfaz solicitan resúmenes con el alcance correspondiente.
- El filtro de conversaciones anteriores se extrajo a `project-scope.mjs` y tiene pruebas automatizadas que comprueban que A no recibe B, B no recibe A, se excluye el chat actual y se limita a tres resúmenes. Estas pruebas ejercitan el filtro real usado por la API, no una copia simulada.
- El parche conserva la ACL de la función general mediante `CREATE OR REPLACE`; la nueva RPC revoca ejecución a `PUBLIC` y la concede a `authenticated`.
- Es un parche de revisión, no una migración formal. No se ejecutó ni se desplegó. Requiere recuperar/reconciliar el historial de migraciones, revisión de grants y pruebas en entorno aislado antes de cualquier aplicación autorizada.

## Plan seguro de implementación

1. Reconciliar el historial de migraciones y recuperar los SQL originales antes de preparar cambios de esquema o funciones.
2. Diseñar la representación del alcance sin modificar datos existentes.
3. Preparar migración revisable y pruebas de aislamiento en una rama; no aplicarla a producción.
4. Clasificar los recuerdos existentes solo mediante revisión explícita del propietario. No convertir automáticamente recuerdos antiguos en transversales.
5. Validar con pruebas y revisión de seguridad.
6. Solicitar autorización específica antes de aplicar migraciones o desplegar.

## Costos y proveedores

La extracción automática de recuerdos y la generación automática de resúmenes deben permanecer desactivadas hasta verificar que el proveedor no pueda generar cargos variables y obtener autorización explícita. Las pruebas de alcance deben poder ejecutarse con datos simulados y sin llamadas reales a modelos.


## Parche de revisión de contexto de chat (18-12-2026)

- `supabase/patches/20261218-guard-chat-context-scope.sql` redefine la RPC de contexto para evitar que una invocación directa desde `authenticated` devuelva conversaciones o tareas de otros proyectos del propietario.
- En chats de proyecto, la función deja vacías las colecciones de memoria personal general, conversaciones recientes y tareas generales. El contexto adicional se limita al `project_id` obtenido desde la conversación y validado por la RPC específica de proyecto.
- En chats generales, conversaciones recientes y tareas se limitan a registros sin proyecto asociado.
- El parche conserva la ACL mediante `CREATE OR REPLACE`, no contiene `GRANT` ni `REVOKE` y no fue ejecutado.
- La prueba automatizada verifica la presencia de las barreras en el SQL, pero no sustituye una prueba de integración con PostgreSQL y sesiones `authenticated`.

## Verificación de RLS y RPC (18-12-2026)

- En consulta de solo lectura se confirmó que las tablas privadas revisadas (`conversations`, `conversation_messages`, `tasks`, `memories`, `projects`, `project_memory_entries`, `project_events` y `memory_proposals`) tienen RLS habilitado.
- Las políticas observadas para `authenticated` restringen las filas por `owner_id = auth.uid()`. Los permisos de tabla observados permiten las operaciones según ACL; RLS añade el filtro por propietario.
- RLS no está configurado como FORCE en esas tablas. Las RPC auditadas relevantes son `SECURITY INVOKER`, con `search_path` vacío y propietaria `postgres`; sus ACL incluyen `authenticated` y `service_role`.
- `ia_personal_get_project_context(uuid)` filtra explícitamente el proyecto por `p.id = p_project_id AND p.owner_id = auth.uid()`, y limita memoria, tareas y eventos por el mismo proyecto y propietario.
- `ia_personal_list_conversations()` devuelve hasta 100 conversaciones propias sin filtrar por proyecto. La API necesita filtrar por `project_id` antes de enviar continuidad al modelo; la función no debe interpretarse como una frontera de aislamiento entre proyectos para el propio usuario.
- La comprobación de RLS y ACL fue solo lectura. No se cambió ningún permiso ni política. La prueba de integración real con sesiones autenticadas sigue pendiente.
