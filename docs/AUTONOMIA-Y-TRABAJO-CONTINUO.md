# Autonomía y trabajo continuo — IA Personal Propia

## Objetivo
IA Personal Propia es el asistente privado y cerebro operativo de la empresa del propietario. Debe conversar por voz o texto, conservar contexto entre sesiones, planificar objetivos, crear archivos, usar herramientas autorizadas, registrar avances y retomar trabajos interrumpidos.

No debe limitarse a responder preguntas ni afirmar que ejecutó acciones que no realizó.

## Estado técnico verificado — 2026-12-16

### Infraestructura
- Proyecto Supabase: `IA Personal Propia`, región `sa-east-1`, estado `ACTIVE_HEALTHY`, plan de organización Free.
- Repositorio GitHub Pages: `santiagojauregui6978-stack/IA-personal-propia`.
- Aplicación web: `https://santiagojauregui6978-stack.github.io/IA-personal-propia/`.
- Último despliegue frontend verificado: GitHub Actions run 20, resultado `success`, commit `403267b55dc8cf01105dc338508758cb31afa34d`.
- La interfaz tiene pantallas separadas para Chat, Historial, Tareas y Memorias.
- El selector de respuesta de IA ofrece Escribir, Hablar y Automático. En Automático responde con voz cuando el mensaje se dictó por micrófono y con texto cuando se escribió.

### Motor y contexto
- Edge Function `ia-personal-api`: activa, versión 10, exige JWT.
- Proveedor de lenguaje: Groq; modelo predeterminado `openai/gpt-oss-20b`. La clave privada se guarda como secreto de Supabase, nunca en frontend ni GitHub.
- El chat conserva el historial de la conversación actual.
- Nueva RPC `ia_personal_get_chat_context`, `SECURITY INVOKER`, con control por propietario y ejecución concedida a `authenticated`. Recupera hasta 12 memorias aprobadas, hasta 4 conversaciones anteriores con sus 2 mensajes más recientes y hasta 8 tareas activas o pausadas.
- La API v10 recupera ese contexto antes de generar cada respuesta. Si falla la recuperación, devuelve un error explícito en lugar de fingir que recuerda.
- La RPC fue probada con el rol `authenticated` y el propietario de una conversación real. En esa prueba recuperó mensajes de conversaciones anteriores.
- La memoria aprobada todavía no tiene registros; la recuperación entre conversaciones ya está preparada, pero falta desarrollar la extracción y propuesta automática de recuerdos estables.

### Datos y seguridad
- Tablas privadas con RLS por propietario: `memories`, `memory_proposals`, `tasks`, `task_events`, `conversations` y `conversation_messages`.
- Las RPC de usuario para conversaciones, mensajes, tareas y decisiones de memoria operan como `SECURITY INVOKER`. Las tres RPC internas del trabajador siguen siendo `SECURITY DEFINER` y deben mantenerse limitadas a la validación del secreto, toma de tareas y registro del paso.
- No hay que exponer claves de servicio, claves de Groq ni el secreto del trabajador en el cliente o en el repositorio.
- Advertencias pendientes de Supabase: protección contra contraseñas filtradas desactivada; tres políticas de `memory_proposals` pueden optimizarse con `(select auth.uid())`; extensión `pg_net` instalada en `public`. Revisar y corregir con cuidado, sin cambios destructivos.

### Trabajador autónomo
- Edge Function `ia-personal-worker`: activa, versión 2.
- Puede tomar una tarea, consultar memorias aprobadas, ejecutar un paso de análisis o planificación, guardar progreso y reprogramar el siguiente paso.
- No dispone todavía de herramientas para navegar sitios, enviar mensajes, publicar, comprar ni modificar servicios externos.
- El cron `ia-personal-worker` está configurado cada 15 minutos, pero permanece pausado (`active=false`). No activarlo hasta completar pruebas de extremo a extremo, controles de consumo y recuperación de errores.

## Diseño de autonomía
1. **Memoria fiable:** separar hechos expresados por el propietario, inferencias, fuentes externas y decisiones del sistema. Guardar evidencia, fecha, confianza y estado de verificación. Proponer recuerdos; no convertir inferencias sensibles en hechos.
2. **Contexto inteligente:** recuperar solo información pertinente y reciente, además de preferencias estables y tareas activas. Respetar límites de longitud y aislamiento por propietario.
3. **Planificador:** convertir objetivos en tareas pequeñas con prioridad, dependencias, fechas, estado y resultado esperado. Registrar transiciones en `task_events`.
4. **Herramientas:** incorporar capacidades explícitas y verificables para investigar, calcular, generar imágenes, crear XLSX/PDF/DOCX/CSV y gestionar datos comerciales.
5. **Trabajador:** procesar tareas en ciclos acotados, guardar cada avance y continuar tras interrupciones. No consumir tokens cuando no haya trabajo pendiente.
6. **Panel de control:** mostrar actividad, resultados, bloqueos, permisos, uso estimado y errores.
7. **Voz y texto:** una sola identidad, memoria, conversaciones y tareas compartidas. El usuario elige si la IA responde escribiendo, hablando o automáticamente.

## Hoja de ruta de construcción

### Fase 1 — Fiabilidad del cerebro
- [x] Crear propuestas automáticas de memoria desde mensajes explícitos del usuario (API v11).
- [x] Guardar propuestas mediante RPC autenticada, limitada al propietario y con deduplicación básica.
- [x] Mantener aprobación/rechazo manual; mostrar categoría, confianza y evidencia literal en la pantalla Memorias.
- [x] Mostrar las memorias aprobadas y permitir archivarlas desde la aplicación.
- [ ] Probar de punta a punta desde la aplicación que una conversación nueva recupera la anterior y que una propuesta real aparece en Memorias.
- [x] Generar resúmenes compactos cada 8 mensajes nuevos, con límites para excluir secretos y datos sensibles.
- [x] Guardar resúmenes con control de propietario y recuperarlos al abrir conversaciones y como contexto para nuevas sesiones.
- [ ] Mejorar instrucciones del modelo y manejo de errores, límites y reintentos.

**Límites de memoria automática:** máximo 2 propuestas por mensaje; solo afirmaciones explícitas del usuario; las preguntas y las inferencias no se guardan como hechos; la extracción excluye secretos y categorías sensibles; cualquier propuesta queda pendiente de aprobación. Si falla la extracción, la respuesta normal del chat no se bloquea.

### Fase 2 — Producción de trabajo
- [x] Incorporar una primera pantalla de Taller de archivos con descarga local de CSV, Markdown y TXT; no transmite el contenido a terceros.
- [x] Añadir creación de libros Excel XLSX en el navegador con SheetJS; procesa el contenido localmente y descarga el archivo al dispositivo.
- [ ] Incorporar generación de PDF con paginado automático y soporte completo de caracteres españoles mediante fuente incrustada.
- [ ] Ampliar a Excel (XLSX), PDF y documentos DOCX con pruebas de apertura y compatibilidad móvil.
- [ ] Integrar el chat con el generador para que la IA prepare archivos a partir de presupuestos, catálogos, informes y listas de cortes.
- [ ] Guardar archivos en Supabase Storage con permisos privados y enlaces temporales.
- Generar y descargar planillas Excel, CSV, PDF y documentos.
- Generar imágenes mediante un proveedor de imágenes separado del modelo conversacional.
- Guardar archivos en Supabase Storage con permisos privados y enlaces temporales.
- Incorporar plantillas reutilizables: presupuestos, listas de precios, inventarios e informes.

### Fase 3 — Vendedor IA
- CRM multi-rubro: empresas, contactos, productos/servicios, precios, consultas, oportunidades y ventas.
- Catálogo y reglas comerciales configurables por negocio.
- Preparación de presupuestos, respuestas, seguimientos y material promocional.
- Integración con WhatsApp y otros canales solo después de configurar y autorizar cada proveedor.
- Separar datos de cada negocio y usuario con controles de acceso.

### Fase 4 — Autonomía supervisada
- Herramientas con permisos explícitos, límites de gasto y registros auditables.
- Ejecución automática de tareas internas y reversibles.
- Confirmación obligatoria antes de compras, pagos, compromisos económicos, mensajes externos, publicaciones públicas, borrado irreversible o acciones que afecten a terceros.
- Reintentos limitados, pausas seguras y alertas cuando falte información.

## Costos y límites
- Mantener Supabase Free y proveedores gratuitos mientras alcancen; no habilitar facturación ni suscripciones pagas sin autorización expresa.
- Los niveles gratuitos tienen cuotas y límites que pueden cambiar. La generación de imágenes, archivos y automatizaciones puede requerir servicios adicionales; evaluar alternativas gratuitas antes de contratar.
- La ejecución en la nube funciona por ciclos y depende de cuotas y disponibilidad. No equivale a un proceso ilimitado o literalmente ininterrumpido.

## Regla de honestidad operativa
La IA debe distinguir claramente entre: información que recuerda, información que acaba de consultar, archivos que realmente creó, tareas que ejecutó y acciones que requieren autorización. Nunca debe afirmar que hizo algo si no hay resultado verificable.

## Memoria permanente por proyecto — base de datos creada 2026-12-16

Se creó y verificó la primera capa de memoria separada por proyecto en el esquema privado de Supabase:

- `private.projects`: identidad del proyecto, propietario, estado, descripción, situación actual y próximo paso.
- `private.project_memory_entries`: recuerdos tipados por proyecto: hechos, decisiones, requisitos, avances, bloqueos, próximos pasos, correcciones y referencias. Cada registro conserva evidencia, fuente, confianza, estado de verificación, fecha y relación opcional con el recuerdo que reemplaza.
- `private.project_events`: bitácora cronológica de creación, decisiones, cambios, hitos, pruebas, publicaciones, errores, pausas y reanudaciones.

Las tres tablas tienen RLS habilitado, políticas de aislamiento por propietario con `(select auth.uid())`, claves foráneas compuestas que impiden asociar recuerdos o eventos al proyecto de otro propietario, índices para recuperar el contexto por proyecto y permisos limitados al rol autenticado. La migración `project_scoped_memory_foundation` se aplicó correctamente y se verificó la existencia de las tres tablas y sus políticas.

**Estado de esta etapa:** la estructura persistente ya existe en la base de datos; todavía falta conectar la API de IA para recuperar y actualizar esta memoria automáticamente, crear la pantalla de Proyectos y cargar los proyectos iniciales con sus decisiones confirmadas. No declarar la memoria por proyecto operativa en la conversación hasta completar esa integración y probarla.

**Regla de calidad de memoria:** las decisiones confirmadas no se sobrescriben silenciosamente; los cambios se registran como nuevos eventos/entradas y pueden marcar el recuerdo anterior como reemplazado. Las inferencias deben quedar diferenciadas de hechos confirmados. La IA debe recuperar primero el resumen vigente, las decisiones activas, requisitos, bloqueos y último próximo paso del proyecto antes de trabajar.

**Verificación de seguridad:** los avisos actuales de Supabase siguen incluyendo la protección de contraseñas filtradas desactivada, tres políticas antiguas de `private.memory_proposals` que pueden optimizarse y `pg_net` en el esquema `public`. Las tablas nuevas no agregaron avisos de RLS de inicialización; los avisos existentes no se consideran resueltos.

## Integración inicial de memoria por proyecto — 2026-12-16

- Se añadió `project_id` a las conversaciones, con una clave foránea compuesta que impide vincular una conversación al proyecto de otra cuenta.
- Se añadieron RPC autenticadas para listar y crear proyectos, recuperar su contexto, guardar recuerdos tipados y registrar eventos.
- La recuperación de contexto del chat ahora incluye el proyecto asociado a la conversación: identidad, memoria reciente y bitácora. El prompt indica que debe priorizar las decisiones y requisitos del proyecto activo y no mezclar recuerdos de otros proyectos.
- La Edge Function `ia-personal-api` está activa en versión 15, mantiene `verify_jwt=true` y expone rutas para proyectos, contexto, recuerdos y eventos.
- La interfaz web ahora incorpora la sección **Proyectos**, prepara dos proyectos iniciales al primer ingreso si la cuenta todavía no tiene ninguno (IA Personal Propia y Vendedor IA), permite crear otros, consultar su memoria/bitácora y abrir conversaciones vinculadas.
- El service worker pasó a caché de shell v8 para actualizar la interfaz instalada.

**Verificación pendiente antes de considerar esta integración terminada:** la base de datos y la función Edge están activas, pero todavía falta una prueba de extremo a extremo desde una sesión autenticada en el teléfono: crear/listar proyectos, abrir uno, iniciar una conversación vinculada y confirmar que el chat recibe el contexto correcto. No se dispone de una sesión autenticada de prueba desde las herramientas; no se solicitaron credenciales al propietario.

### Captura automática de recuerdos por proyecto

- Se añadió la RPC autenticada `ia_personal_create_project_memory_proposals`: solo acepta conversaciones vinculadas a un proyecto del mismo propietario, guarda propuestas con evidencia literal y estado `unverified`, evita duplicados y registra el evento en la bitácora.
- La extracción automática existente ahora también clasifica recuerdos de proyecto (hechos, decisiones, requisitos, avances, bloqueos, próximos pasos, correcciones y referencias) y llama a la RPC global y a la RPC del proyecto. Los fallos de extracción siguen siendo no bloqueantes para el chat.
- Se añadió la RPC `ia_personal_set_project_memory_verification` y el botón **Confirmar recuerdo** en la pantalla del proyecto. La IA puede proponer, pero no elevar silenciosamente una inferencia a recuerdo confirmado.
- La Edge Function `ia-personal-api` quedó activa en versión 16 con la ruta de confirmación de recuerdos. El frontend incluye el control de confirmación y el service worker pasó a caché v9.

**Pendiente:** probar con una conversación real vinculada a un proyecto que una decisión explícita genere una propuesta no confirmada, que aparezca en la memoria del proyecto y que solo pase a confirmada al tocar el botón. La prueba requiere iniciar sesión en la app; no se pidieron ni manipularon contraseñas.

### Memoria de arranque para los proyectos existentes

La pantalla Proyectos ya no crea solamente carpetas vacías. En el primer ingreso autenticado, comprueba que existan **IA Personal Propia** y **Vendedor IA**, y carga los recuerdos iniciales confirmados que se recuperaron del historial previo. La carga es idempotente por título: si se interrumpe, completa los recuerdos faltantes sin duplicar los que ya existen.

- IA Personal Propia: propósito de fábrica de proyectos, memoria compartida entre voz y escritura, continuidad tras interrupciones y regla de no activar costos sin autorización.
- Vendedor IA: atención multi-rubro, modelo previsto de suscripción mensual más comisión, automatización comercial y lanzamiento por WhatsApp con número propio.

Estos recuerdos iniciales se guardan como confirmados y con fuente identificada como historial inicial del proyecto. Los recuerdos nuevos extraídos de conversaciones se guardan como no verificados hasta que el propietario los confirme.

## Planificación y tareas por proyecto — 2026-12-17

- `private.tasks` ahora admite `project_id` y una clave foránea compuesta con `owner_id`: una tarea solo puede pertenecer a un proyecto del mismo propietario. Al eliminar un proyecto, sus tareas asociadas se eliminan en cascada.
- RPCs nuevas autenticadas: `ia_personal_create_project_task`, `ia_personal_list_project_tasks` y `ia_personal_update_project_plan`. Todas verifican `auth.uid()`, limitan tamaños y no permiten acceso a proyectos de otra cuenta.
- `ia_personal_get_project_context` ahora devuelve también las tareas del proyecto con estado, prioridad y fechas; así el contexto que recibe la IA puede incluir trabajo pendiente y completado.
- Los cambios de estado de tareas vinculadas generan eventos en la bitácora del proyecto, además del historial propio de tareas.
- Edge Function `ia-personal-api` desplegada como versión 17, con rutas autenticadas para listar/crear tareas de proyecto y actualizar el plan.
- Interfaz: el detalle de cada proyecto ahora permite editar situación actual y próximo paso, crear tareas, iniciarlas, pausarlas, reanudarlas y completarlas.
- Service worker actualizado a caché v11.

**Pendiente de validación funcional:** comprobar con una sesión autenticada en la app que se pueda guardar el plan, crear una tarea, cambiar su estado y ver el movimiento en la bitácora. La API y el esquema se verifican desde el proyecto; no se han usado credenciales del propietario ni se ha afirmado una prueba móvil que todavía no se hizo.

### Continuidad de tareas en el razonamiento de la IA

El contexto de proyecto entregado al modelo ahora incluye sus tareas y estados. El prompt exige distinguir pendientes, en marcha, pausadas y completadas, no afirmar que algo está terminado sin que su estado lo confirme y respetar prioridades y tareas existentes. La Edge Function quedó en versión 18.

Se corrigió además la inicialización de la pantalla de proyecto para que use los nuevos campos editables del plan, sin referencias a los rótulos anteriores.

- El SQL de esta etapa quedó versionado en `supabase/migrations/20261217000000_project_planning.sql` para conservar una referencia reproducible de los cambios aplicados al esquema.

## Acciones del chat sobre el proyecto activo — 2026-12-17

- Edge Function `ia-personal-api` desplegada en versión 20, con autenticación JWT obligatoria.
- En conversaciones creadas desde **Trabajar en este proyecto**, el chat recibe el contexto del proyecto activo y puede usar llamadas de función de Groq para crear una tarea, actualizar situación/próximo paso o cambiar el estado de una tarea existente.
- Las operaciones usan RPCs autenticadas con el token del propietario. La creación y actualización de tareas/plan queda limitada al ID del proyecto asociado a esa conversación. Para cambiar el estado, la tarea también debe estar presente en la lista del proyecto activo.
- La IA solo recibe herramientas cuando el último mensaje contiene una orden explícita de acción sobre tarea o plan. Un mensaje genérico como «continuá» no autoriza cambios en la base.
- Se valida nombre, prioridad y estado permitido; las acciones no se extienden a mensajes a clientes, pagos, compras ni servicios externos.
- El flujo ejecuta una acción por respuesta del modelo y luego solicita una explicación final basada en el resultado real de la operación.

**Pendiente de prueba integral:** falta validar con una sesión autenticada real que el modelo solicite la herramienta correcta, que la RPC guarde el cambio y que el chat comunique el resultado. El despliegue activo confirma que la versión está publicada, pero no reemplaza esa prueba funcional.


## Control del teléfono Android desde IA Personal Propia — requisito confirmado 2026-12-17

El propietario solicita que IA Personal Propia pueda recibir órdenes por voz o texto y ejecutar acciones en su teléfono Android, abrir aplicaciones y operar funciones disponibles, con una excepción explícita: la IA nunca debe suplantar ni eludir la autenticación biométrica o las credenciales de seguridad del propietario.

### Objetivo funcional
- Abrir aplicaciones instaladas mediante mecanismos oficiales de Android cuando la aplicación de destino lo permita.
- Ejecutar acciones del sistema disponibles mediante APIs e intents autorizados: por ejemplo, iniciar una llamada a una pantalla del sistema, abrir ajustes concretos, preparar una alarma o compartir un archivo, según permisos y versión de Android.
- Automatizar interfaces de otras aplicaciones solo cuando exista un mecanismo permitido y técnicamente viable. La compatibilidad debe comprobarse aplicación por aplicación.
- Recibir órdenes por voz y texto, mostrar qué acción se va a ejecutar, informar el resultado real y permitir cancelar.
- Mantener una lista visible de permisos concedidos, actividad realizada y errores.

### Arquitectura necesaria
La PWA actual no tiene autoridad para controlar libremente Android. Esta capacidad requiere desarrollar un componente Android nativo complementario (o una aplicación Android propia que aloje el asistente), autenticado de forma segura con IA Personal Propia. La comunicación debe usar sesiones y tokens de corta duración, permisos mínimos, validación de órdenes y registro auditable; nunca incluir secretos de servidor en el teléfono.

Prioridad de implementación:
1. Abrir aplicaciones y pantallas del sistema mediante intents oficiales.
2. Ejecutar acciones nativas acotadas y reversibles, con permisos explícitos.
3. Incorporar automatización de interfaz mediante APIs de accesibilidad solo si es necesaria, transparente para el propietario y conforme a las políticas de Android y de distribución. No usarla para capturar credenciales, interceptar autenticaciones ni ocultar actividad.
4. Añadir un panel de permisos, confirmaciones y registro de acciones.
5. Probar compatibilidad en el Motorola Edge 60 Fusion y documentar qué acciones funcionan, cuáles requieren que el usuario toque la pantalla y cuáles no son posibles.

### Límite de autenticación y operaciones sensibles
- La IA no puede leer, copiar, almacenar, pedir ni reproducir huella, rostro, PIN, contraseña, patrón ni códigos de un solo uso.
- Si Android o una aplicación solicita autenticación biométrica o credenciales, la operación se detiene y el propietario completa personalmente el desafío en la interfaz oficial.
- Nunca intentar evitar bloqueos, permisos del sistema, protecciones de aplicaciones bancarias ni controles antifraude.
- Pagos, transferencias, compras, envío de mensajes a terceros, publicaciones, borrados irreversibles y otras acciones con consecuencias externas requieren confirmación clara antes de ejecutarse; la autenticación final, cuando corresponda, la realiza el propietario.
- El sistema debe distinguir entre abrir una aplicación, preparar una acción y completar realmente la operación. Solo informar éxito cuando exista una señal verificable.

### Estado
Este requisito queda incorporado a la arquitectura y a la hoja de ruta, pero **todavía no está implementado**. La app web actual no tiene control general del teléfono. El próximo trabajo específico es diseñar y construir el componente Android nativo, empezando por abrir aplicaciones y ejecutar acciones del sistema seguras. No activar automatizaciones amplias ni solicitar permisos de accesibilidad hasta tener una implementación explicada, limitada y probada.


### Primera base Android y compilación de prueba — 2026-12-17

- Se creó la rama aislada `android-companion-foundation` con una aplicación nativa Kotlin, independiente de la PWA.
- La primera compilación detectó incompatibilidad de destinos JVM (Java 1.8 frente a Kotlin 17); se alinearon ambos a JVM 17.
- La compilación posterior terminó correctamente y produjo el artefacto temporal `ia-personal-android-debug` (run 49957512884; SHA-256 `8c8ec4b6987a48f8d6c4e989ed07335496722659be1ec79319f06adafea89cd2`). El artefacto expira a los siete días y aún no se ha instalado ni probado en un teléfono.
- La pantalla Android de prueba contiene accesos manuales a WhatsApp, Chrome, cámara, ajustes Bluetooth, ajustes generales y alarmas.
- Endurecimiento preventivo: se retiró la recepción de enlaces externos sin autenticar. La app no acepta órdenes remotas todavía; el control desde la IA se habilitará solo después de diseñar emparejamiento autenticado, expiración de órdenes, permisos mínimos y bitácora.
- La compilación debe repetirse tras ese endurecimiento antes de considerar distribuible el APK.

**Próxima etapa:** implementar el emparejamiento seguro del dispositivo con la cuenta de IA Personal Propia y definir el canal de órdenes autenticadas. No incluir claves de servidor ni credenciales del propietario en el APK.
