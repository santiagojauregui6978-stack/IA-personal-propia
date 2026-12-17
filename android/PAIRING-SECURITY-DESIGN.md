# Emparejamiento seguro del teléfono — diseño técnico

Fecha: 2026-12-17
Estado: diseño aprobado para implementación; todavía no desplegado ni probado.

## Objetivo

Vincular la aplicación Android nativa IA Personal con la cuenta autenticada de IA Personal Propia, de modo que el propietario pueda autorizar órdenes desde su asistente sin compartir contraseñas, códigos OTP, claves privadas ni autenticación biométrica.

Este módulo forma parte de IA Personal Propia. No es un proyecto separado.

## Principios obligatorios

- El usuario inicia sesión en la aplicación web mediante el flujo normal de Supabase Auth. La aplicación Android no solicita ni recibe la contraseña de Supabase.
- El cliente web solo usa la clave publicable. Nunca se distribuyen la clave service-role, la clave de Groq ni secretos de Edge Functions.
- El emparejamiento requiere una aprobación explícita desde una sesión web autenticada y un código de un solo uso, de corta duración.
- El dispositivo genera su propio par de claves ECDSA P-256 dentro de Android Keystore. La clave privada no sale del dispositivo ni se exporta.
- El backend guarda únicamente la clave pública, el propietario, el estado y metadatos mínimos del dispositivo.
- Cada orden remota debe estar autenticada criptográficamente, tener protección contra repetición y quedar registrada.
- Revocar un dispositivo debe invalidarlo inmediatamente en el backend.
- No se capturan, almacenan ni transmiten huella, rostro, PIN, patrón, contraseña ni códigos OTP.
- Las acciones externas o sensibles requieren confirmación explícita en el teléfono o en la interfaz autenticada del propietario.
- La app Android no ejecuta intents arbitrarios. Solo acciones permitidas mediante una lista explícita.

## Flujo de emparejamiento

1. El propietario abre IA Personal Propia en el navegador y ya tiene una sesión autenticada.
2. La interfaz solicita al backend una sesión de emparejamiento. El backend genera un código aleatorio de alta entropía, guarda solo su hash, lo vincula al usuario autenticado y le asigna vencimiento breve (objetivo: 5 minutos).
3. Android genera una clave ECDSA P-256 en Android Keystore y muestra una pantalla para introducir el código.
4. Android envía el código y la clave pública al endpoint de emparejamiento por HTTPS.
5. El backend valida el hash, el vencimiento, el estado no utilizado y los límites de intentos; consume el código atómicamente y crea el dispositivo asociado al propietario.
6. Android recibe solo el identificador público del dispositivo y la confirmación de emparejamiento. La clave privada permanece en Android Keystore.
7. La web muestra el nuevo dispositivo y permite revocarlo.

El código de emparejamiento no es una contraseña permanente ni se reutiliza para firmar órdenes.

## Autenticación de órdenes posteriores

- Cada solicitud incluye device_id, marca temporal, identificador aleatorio de solicitud, método/ruta y hash del cuerpo.
- Android firma el mensaje canónico con ECDSA P-256/SHA-256 usando la clave privada del Keystore.
- Un endpoint específico de dispositivos verifica la firma con la clave pública registrada, comprueba que el dispositivo siga activo, valida la ventana temporal y rechaza identificadores de solicitud ya usados.
- La verificación de firma debe ocurrir en el backend antes de interpretar o ejecutar cualquier orden.
- El endpoint de dispositivos no debe confiar en un owner_id enviado por Android; obtiene el propietario exclusivamente del registro de dispositivo verificado.
- Las solicitudes firmadas no sustituyen las reglas de autorización por acción. Cada acción se valida contra el propietario, permisos concedidos, límites y política de confirmación.

## Separación de endpoints y secretos

- Mantener ia-personal-api con verify_jwt=true para el uso normal autenticado desde la web.
- Crear un endpoint de dispositivos separado solo cuando esté implementada la verificación criptográfica completa. Si el gateway requiere verify_jwt=false para esta ruta, el propio endpoint debe rechazar por defecto toda solicitud sin firma válida y aplicar límites de frecuencia.
- El secreto service-role, si se necesita para operaciones internas, permanece únicamente en secretos de Edge Functions. Nunca se incorpora al APK, a index.html, a GitHub ni a logs.
- No aceptar enlaces profundos con órdenes, tokens persistentes en URLs ni comandos externos sin autenticación.

## Datos que habrá que persistir

En el esquema privado de Supabase, sin exposición directa por Data API:
- device_pairing_sessions: propietario, hash del código, vencimiento, fecha de consumo, intentos y estado.
- paired_devices: propietario, identificador, clave pública, nombre descriptivo, versión de app, fecha de alta, último uso, revocación y estado.
- device_request_nonces o tabla equivalente: identificador de solicitud único, dispositivo, vencimiento y fecha de consumo para impedir repetición.

Las tablas tendrán RLS de defensa en profundidad, índices únicos para códigos/solicitudes consumidos y acceso de cliente restringido. Las operaciones de emisión, consumo, firma y revocación se implementarán mediante funciones autenticadas o Edge Functions con validaciones explícitas. No se crearán funciones SECURITY DEFINER sin necesidad demostrada y revisión de permisos.

## Permisos Android

La versión base no necesita permisos de contactos, SMS, micrófono, archivos generales, administración del dispositivo ni Accessibility. Se evaluará cada permiso por separado cuando una función concreta lo requiera. No habilitar Accessibility en esta etapa.

## Fases de implementación

1. Completar revisión de amenazas y contratos de API.
2. Crear tablas privadas, índices, políticas y funciones atómicas de emparejamiento/revocación.
3. Implementar emisión de código desde la web autenticada.
4. Implementar generación/almacenamiento de claves en Android Keystore y pantalla para introducir el código.
5. Implementar endpoint de intercambio con consumo atómico y límites de intentos.
6. Implementar firma de solicitudes, protección contra repetición y revocación.
7. Probar con un dispositivo real y una sesión autenticada, sin compartir credenciales.
8. Recién después habilitar órdenes remotas de bajo riesgo; mantener confirmación para acciones externas o sensibles.

## Estado verificado al iniciar este diseño

- Rama Android aislada: android-companion-foundation.
- App Android base compilada correctamente en GitHub Actions después de retirar el manejador de órdenes no autenticadas.
- La app todavía solo ejecuta acciones manuales locales; no está vinculada a Supabase, no recibe órdenes remotas y no se ha instalado ni probado en el Motorola.
- La aplicación web principal continúa en main; esta especificación se mantiene en la rama Android hasta que se integre conscientemente.
- No activar cron ni facturación como parte de este trabajo.