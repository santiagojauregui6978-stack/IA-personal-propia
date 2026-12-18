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
- La RPC `ia_personal_get_conversation_summary_input(uuid)` valida que la conversación pertenezca al propietario, pero no recibe ni valida un `project_id`. La API la invoca solo después de filtrar conversaciones por el proyecto activo, por lo que el flujo actual del asistente mantiene el aislamiento. Sin embargo, una llamada directa de un usuario autenticado a esa RPC puede consultar el resumen de cualquiera de sus propias conversaciones, incluso de otro proyecto. Es una limitación de aislamiento a nivel RPC que debe corregirse en una migración futura (por ejemplo, incorporando y validando el `project_id` esperado) antes de considerar completo el aislamiento de extremo a extremo.
- Las propuestas automáticas de conversaciones de proyecto se dirigen a `ia_personal_create_project_memory_proposals`; las conversaciones generales usan `ia_personal_create_memory_proposals`.
- La extracción automática y la actualización automática de resúmenes permanecen desactivadas salvo habilitación explícita.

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
- Reforzar `ia_personal_get_conversation_summary_input` para que valide el `project_id` esperado, sin dejar una vía RPC autenticada que permita leer resúmenes propios de otros proyectos.
- Añadir pruebas con dos proyectos independientes y una memoria transversal: A no recibe B; B no recibe A; ambos reciben solo la memoria transversal aprobada.
- Probar también intentos de invocar directamente las RPC de propuestas con una conversación del alcance equivocado.

## Plan seguro de implementación

1. Reconciliar el historial de migraciones y recuperar los SQL originales antes de preparar cambios de esquema o funciones.
2. Diseñar la representación del alcance sin modificar datos existentes.
3. Preparar migración revisable y pruebas de aislamiento en una rama; no aplicarla a producción.
4. Clasificar los recuerdos existentes solo mediante revisión explícita del propietario. No convertir automáticamente recuerdos antiguos en transversales.
5. Validar con pruebas y revisión de seguridad.
6. Solicitar autorización específica antes de aplicar migraciones o desplegar.

## Costos y proveedores

La extracción automática de recuerdos y la generación automática de resúmenes deben permanecer desactivadas hasta verificar que el proveedor no pueda generar cargos variables y obtener autorización explícita. Las pruebas de alcance deben poder ejecutarse con datos simulados y sin llamadas reales a modelos.
