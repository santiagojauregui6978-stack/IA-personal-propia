# Autonomía y trabajo continuo — IA Personal Propia

## Objetivo del producto
IA Personal Propia debe funcionar como asistente privado del propietario, no como un chat que espera una instrucción nueva para cada paso. Debe conservar contexto, planificar, ejecutar tareas autorizadas, registrar avances y retomar trabajos interrumpidos.

## Estado técnico verificado — 2026-12-16
- Proyecto Supabase existente: `IA Personal Propia`, región `sa-east-1`, estado `ACTIVE_HEALTHY`, organización en plan Free.
- Base de datos aproximada: 11 MB; seis tablas privadas; sin buckets de Storage.
- Ya existen tablas privadas para `memories`, `memory_proposals`, `tasks`, `task_events`, `conversations` y `conversation_messages`.
- Las funciones RPC de conversación, tareas y memoria quedaron en modo `SECURITY INVOKER`, con privilegios mínimos y RLS por propietario; se verificó que desaparecieron los avisos de funciones `SECURITY DEFINER` ejecutables por usuarios autenticados.
- Se añadieron funciones RPC autenticadas para listar/crear tareas, cambiar su estado y aprobar/rechazar propuestas de memoria.
- La API autenticada `ia-personal-api` está desplegada y preparada para Groq. Se corrigió el enrutamiento de endpoints y se añadieron operaciones autenticadas para tareas y revisión de propuestas de memoria.
- La interfaz `ia-personal-web` está desplegada en versión 9. Se corrigió un error de sintaxis JavaScript, se añadió el alta de cuenta por correo y una pantalla básica para crear/terminar tareas y revisar propuestas de memoria.
- Hay una cuenta registrada en Supabase; se debe probar el acceso con esa cuenta existente, sin crear otra innecesariamente.
- La clave privada `GROQ_API_KEY` todavía debe cargarse en Supabase. Sin ella no hay respuestas reales del modelo.
- El trabajador `ia-personal-worker` está desplegado (versión 1). Solo procesa una tarea por ciclo, guarda el avance y puede continuar cada 15 minutos; no realiza acciones externas sin herramientas.
- Las extensiones `pg_cron` y `pg_net` están instaladas. El trabajo programado `ia-personal-worker` existe pero permanece pausado (`active=false`) hasta que el propietario configure Groq y se complete la prueba.
- La URL del proyecto, la clave publicable y un token interno aleatorio del trabajador están guardados en Supabase Vault; el token no se expone en el cliente ni en GitHub.
- No se ha habilitado facturación ni un proveedor pago.

## Diseño de autonomía
1. **Memoria persistente:** separar declaraciones del usuario, inferencias de IA, fuentes externas y decisiones del sistema. Mantener estado de verificación y evidencia. Las propuestas de memoria se guardan como propuestas y se consolidan según las reglas de confianza configuradas.
2. **Planificador:** convertir objetivos en tareas pequeñas, con prioridad, dependencias, fechas, estado y resultado esperado. Guardar cada transición en `task_events`.
3. **Trabajador en la nube:** un proceso programado consulta tareas pendientes, recupera contexto pertinente, ejecuta un paso acotado, guarda el resultado y agenda el siguiente paso. Debe poder reanudar después de errores o interrupciones.
4. **Supervisión:** mostrar qué está haciendo, qué terminó, qué está bloqueado, qué necesita del propietario y cuánto consumo aproximado genera.
5. **Trabajo proactivo:** cuando haya tareas autorizadas, puede continuar sin que el propietario tenga que escribir «continuá». Si no hay trabajo pendiente, espera al próximo ciclo y no consume tokens innecesariamente.
6. **Voz y texto:** ambas interfaces usan la misma identidad, memoria, conversaciones y tareas. La voz usa el micrófono y la salida de audio activa de Android o Bluetooth cuando el navegador lo permita.

## Modo propietario
- El propietario puede autorizar un nivel amplio de autonomía sobre sus propios datos, proyectos y tareas.
- Puede permitir que la IA investigue, organice, redacte, prepare archivos, programe tareas y ejecute cambios reversibles dentro de los servicios conectados.
- Mantener confirmación antes de compras, pagos, compromisos económicos, envíos externos, publicación pública, borrado irreversible, cambios de seguridad o acciones que afecten a terceros.
- No eludir autenticación, permisos de proveedores, leyes ni salvaguardas de seguridad. «Menos restricciones» significa menos confirmaciones innecesarias, no acceso ilimitado ni acciones ocultas.

## Qué significa «trabajar todo el tiempo»
El teléfono no necesita permanecer encendido. El trabajo periódico puede ejecutarse en la nube mediante Supabase Cron + pg_net + Edge Functions. No es un proceso literalmente ininterrumpido: se ejecuta en ciclos, sujeto a cuotas, disponibilidad y límites del plan gratuito. Se propone empezar con ciclos moderados y ajustar según consumo real.

## Próximas etapas
1. Cargar una clave gratuita de Groq directamente como secreto `GROQ_API_KEY` en Supabase; nunca compartirla por chat ni guardarla en GitHub.
2. Iniciar sesión con la cuenta ya registrada y probar el chat, la creación de tareas y el historial.
3. Ejecutar una tarea pequeña con el trabajador y revisar el resultado.
4. Activar el trabajo programado de 15 minutos cuando el chat y el trabajador hayan pasado la prueba.
5. Ampliar las herramientas conectadas para que la IA pueda investigar y ejecutar tareas externas autorizadas, manteniendo límites de gasto y confirmaciones críticas.
6. Añadir controles de actividad, permisos del propietario y presupuesto de consumo.


## Restricción de costos
Mantener Supabase en el plan gratuito y Groq en su nivel gratuito mientras sea viable. No habilitar pagos, facturación ni servicios de pago sin decisión expresa del propietario. Las cuotas gratuitas pueden cambiar y no garantizan disponibilidad ilimitada.
