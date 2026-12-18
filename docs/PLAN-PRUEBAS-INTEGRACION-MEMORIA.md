# Plan de pruebas de integración: memoria y proyectos

Estado: plan preparado; **no ejecutado**. Requiere una instancia Supabase local o un entorno de pruebas aislado y descartable. No usar producción ni crear una rama remota sin cotizar previamente su costo.

## Objetivo

Comprobar con PostgreSQL real y sesiones `authenticated` que las RPC respetan el alcance de cada conversación, además del aislamiento entre propietarios que aportan RLS y las políticas de `owner_id`.

## Datos sintéticos

Crear mediante el mecanismo local de Auth dos usuarios de prueba distintos (U1 y U2). Para U1 crear:
- Proyecto A y proyecto B.
- Conversación actual A1 y conversación anterior A0 asociadas a A.
- Conversación B0 asociada a B.
- Dos conversaciones generales sin `project_id`.
- Una tarea de A, una de B y una general.
- Una memoria general y una entrada de memoria de A y otra de B.

Para U2 crear un proyecto y una conversación propios. No reutilizar usuarios, proyectos ni contenido real.

## Sesión y preparación

Ejecutar cada bloque bajo el rol `authenticated`, estableciendo los claims JWT de la sesión de prueba mediante los mecanismos documentados de Supabase local. No usar `service_role` para validar políticas RLS: ese rol puede omitirlas. Guardar los IDs de los fixtures en variables de la sesión de prueba.

## Casos de aceptación

1. `ia_personal_get_chat_context(A1)`: el contexto de proyecto contiene A y solo memoria, tareas y eventos de A. Las colecciones globales `approved_memories`, `recent_conversations` y `active_tasks` deben estar vacías.
2. `ia_personal_get_chat_context(B0)`: contiene B y no contiene contenido de A.
3. `ia_personal_get_chat_context(general)`: solo incorpora conversaciones y tareas sin proyecto; no incorpora A ni B.
4. `ia_personal_get_conversation_summary_input(A1)`: rechaza la conversación porque pertenece a un proyecto.
5. `ia_personal_get_project_conversation_summary_input(A1,A)`: devuelve el resumen de A1. La misma llamada con B como proyecto esperado debe rechazarse.
6. `ia_personal_create_memory_proposals(A1,...)`: rechaza propuestas generales originadas en una conversación de proyecto.
7. `ia_personal_create_project_memory_proposals(A1,...)`: solo puede insertar propuestas asociadas a A.
8. U2 no puede leer las conversaciones, proyectos, tareas ni memorias de U1, incluso si conoce sus UUID.
9. Una conversación general de U1 no debe devolver información de proyectos A o B.

## Evidencia a guardar

- Versión de PostgreSQL/Supabase local y commit probado.
- Salida de cada caso con IDs sintéticos anonimizados.
- Confirmación de que todas las pruebas corrieron como `authenticated`, no como `service_role`.
- Resultado de rollback o destrucción completa del entorno descartable.
- Comparación de ACL antes y después de aplicar los parches en ese entorno.

## Condiciones para empezar

- Disponer de Docker y Supabase CLI local, o de un entorno aislado cuyo costo mensual y límite máximo estén confirmados en cero o aprobados previamente.
- Restaurar una copia de esquema autorizada y verificable. No reconstruir las 16 migraciones ausentes por conjetura.
- Aplicar los parches solo en el entorno descartable, nunca en producción.
- No convertir los parches en migraciones formales hasta revisar los resultados, el historial de migraciones y las ACL.
