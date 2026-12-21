# Arquitectura: ejecución remota previamente autorizada en Android

Estado: diseño técnico inicial; no desplegado ni instalado.

## Objetivo del propietario

Poder dejar el Motorola Edge 60 Fusion en un lugar y enviar instrucciones desde IA Personal Propia mientras trabaja, sin tocar el teléfono para cada acción rutinaria. La autorización se concede una vez durante la configuración inicial, con límites claros, y se puede pausar o revocar.

## Situación verificada

- El teléfono está emparejado y su identidad se verifica mediante ECDSA P-256 / Android Keystore.
- El servidor valida firma, nonce, ventana temporal y estado activo del dispositivo.
- La app Android actual solo consulta órdenes manualmente.
- La app muestra confirmación local para cada orden.
- La cola y la RPC de reclamación fijan actualmente `requires_confirmation = true`.
- El manifiesto actual solo declara INTERNET; todavía no hay servicio persistente, recepción push ni política local de permisos.

## Límite importante de Android

No se puede prometer control absoluto ni apertura garantizada de cualquier aplicación desde segundo plano. Android restringe el inicio de servicios y actividades desde segundo plano. Un servicio en primer plano exige una notificación persistente; los trabajos periódicos tienen ventanas y cuotas, y las restricciones de batería del fabricante pueden demorar o detener la ejecución. Incluso con un servicio activo, el sistema puede bloquear que una app abra una pantalla encima de la que el usuario está utilizando.

Por tanto, el diseño debe distinguir entre:
1. órdenes que pueden ejecutarse de forma segura en segundo plano;
2. órdenes de interfaz cuya ejecución depende de las reglas de lanzamiento de actividades de Android;
3. acciones sensibles que siempre deben requerir intervención explícita.

No se deben usar root, ADB expuesto por red, abuso de accesibilidad, superposiciones engañosas ni mecanismos para eludir PIN, patrón, biometría o pantallas de seguridad.

## Arquitectura propuesta

### A. Consentimiento inicial en el Motorola

Una pantalla de configuración explica y permite activar/desactivar:
- recepción de órdenes remotas;
- ejecución automática de una lista cerrada de acciones rutinarias;
- servicio visible en segundo plano y su notificación persistente;
- exclusiones de acciones sensibles;
- pausa inmediata y revocación del dispositivo.

El usuario concede los permisos de Android en las pantallas oficiales del sistema. No se solicitará confirmación física para cada orden rutinaria que coincida con la política previamente autorizada.

La política local debe guardarse con integridad protegida por Android Keystore. No se debe confiar solo en una bandera enviada por el servidor: el Motorola valida localmente cada orden contra su propia política.

### B. Recepción de órdenes

Preferencia: Firebase Cloud Messaging como señal de aviso/despertar, no como canal de autoridad. El mensaje push no contiene instrucciones ejecutables ni secretos; solo indica que hay trabajo. El teléfono consulta la cola por HTTPS usando la firma ECDSA existente.

Alternativa de respaldo: WorkManager para sincronizaciones diferidas. No sirve como garantía de ejecución inmediata. Evitar sondeo agresivo permanente por consumo de batería.

### C. Autenticación y autorización

Conservar y ampliar el protocolo existente:
- firma ECDSA P-256 generada y mantenida en Android Keystore;
- nonce de un solo uso, ventana temporal, TLS y rechazo de repetición;
- órdenes con ID único, caducidad breve y lease;
- validación de propietario, dispositivo activo, conversación y política local;
- registro de cada recepción, decisión local, ejecución y resultado.

El servidor nunca puede ampliar por sí solo la lista de permisos locales. La política aprobada en el teléfono es el límite efectivo.

### D. Categorías de órdenes

**Rutinarias, candidatas a autorización previa:** consultar estado del propio dispositivo, comprobar conectividad, obtener información no sensible, abrir una aplicación permitida solo cuando Android permita legalmente iniciar su actividad desde segundo plano.

**Condicionadas por Android:** abrir WhatsApp/Chrome, cambiar pantallas o automatizar una interfaz. No garantizar que se abra en primer plano cuando la app puente está en segundo plano. Accessibility solo se evaluará si hace falta para una función concreta, con explicación y consentimiento separado; no es una vía para saltar las protecciones del sistema.

**Siempre excluidas de ejecución autónoma:** enviar mensajes o publicar en nombre del usuario, llamadas, pagos, compras, transferencias, borrado de datos, cambios de seguridad, acceso a credenciales, lectura de contenido privado de terceros, concesión de permisos, acciones que acepten contratos o impliquen consecuencias externas. Requieren intervención explícita y no se habilitan por una autorización genérica.

### E. Servicio y controles visibles

- Servicio en primer plano solo cuando esté habilitado por el propietario y permitido por Android.
- Notificación persistente con estado: conectado, pausado o sin conexión.
- Acción «Pausar» y acción «Detener control remoto».
- Revocación desde la web invalida nuevas órdenes; el teléfono comprueba el estado activo al autenticarse.
- Al reiniciar el teléfono, la reanudación depende de las reglas de Android y de la autorización concedida; no prometer disponibilidad continua.
- Registro local mínimo y estado remoto para que el chat informe si una orden fue recibida, bloqueada, iniciada o completada. «Actividad iniciada» no equivale a que una tarea dentro de otra app haya terminado.

## Cambios necesarios antes de programar

1. Diseñar una política de capacidades versionada, con valores por defecto desactivados.
2. Añadir consentimiento y controles locales en Android.
3. Implementar recepción fiable de órdenes con FCM y respaldo diferido, tras configurar el proyecto Firebase.
4. Extender la cola/RPC para incluir categoría de riesgo y versión de política; no aceptar `requires_confirmation=false` desde el cliente web sin validar el permiso local.
5. Actualizar el autenticador de dispositivo para reportar capacidades y estado de servicio, sin exponer claves privadas.
6. Cambiar la API de chat para que informe «orden enviada» y espere un resultado verificable, sin afirmar que la acción ocurrió antes de recibirlo.
7. Probar con el Motorola real: pantalla bloqueada/desbloqueada, ahorro de batería, reinicio, pérdida de red, app cerrada, Doze y restricciones del fabricante.

## Integración con ChatGPT

La comunicación con modelos OpenAI se implementa como una integración API separada, con clave guardada solo en el servidor y límites de datos/costos. No otorga acceso automático a esta conversación de ChatGPT ni a la cuenta del usuario.

## Criterio de aceptación

El usuario puede habilitar una política limitada una sola vez en el Motorola; después, las órdenes rutinarias autorizadas se reciben y procesan sin tocar físicamente el teléfono por cada una, siempre que Android permita ese tipo de ejecución. Toda acción fuera de la política se bloquea, se registra y se explica. El propietario puede pausar o revocar el control.
