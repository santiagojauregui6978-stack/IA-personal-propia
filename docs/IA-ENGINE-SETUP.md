# Motor de IA Personal: estado y puesta en marcha

## Estado verificado
- Aplicación privada publicada como PWA en Supabase Edge Function `ia-personal-web` (versión 4).
- Inicio de sesión con Supabase Auth; el navegador conserva una sesión segura.
- Conversaciones e historial almacenados en la base de datos privada de Supabase.
- API autenticada en `ia-personal-api` (versión 2), con ruta para generar y guardar respuestas.
- Motor adaptado a Groq API, compatible con el formato OpenAI.
- Modelo inicial: `openai/gpt-oss-20b`, seleccionado para comenzar con el plan gratuito de Groq.
- Función alternativa `ia-personal-chat` también adaptada a Groq (versión 2).
- Clave del proveedor solo se leerá desde el secreto privado `GROQ_API_KEY` del servidor.
- El historial guarda tanto mensajes del usuario como respuestas de IA. La función SQL de guardado de respuestas verifica autenticación y propiedad de la conversación.
- Micrófono mediante Web Speech API y lectura en voz alta mediante SpeechSynthesis de Android/Chrome.
- Instalación como PWA desde el navegador Android; audio por la salida activa del teléfono o Bluetooth.

## Lo que falta para activar respuestas reales
**No se configuró todavía la clave de Groq.** El motor y la aplicación están preparados, pero el chat responderá un aviso de configuración hasta que se agregue esa clave privada. No se activó facturación ni plan pago.

1. Crear una cuenta gratuita en [Groq Console](https://console.groq.com/).
2. Generar una API key desde la sección API Keys.
3. No pegar la clave en GitHub, en la aplicación ni en este chat. Se cargará como secreto `GROQ_API_KEY` en Supabase > Edge Functions > Secrets.
4. Dejar `GROQ_MODEL` sin configurar para usar el modelo predeterminado `openai/gpt-oss-20b`.
5. Probar inicio de sesión, envío, respuesta, guardado y recuperación del historial.

El plan gratuito de Groq tiene límites de solicitudes y tokens que pueden variar por modelo y organización. Consultar los límites vigentes en [Rate Limits oficiales](https://console.groq.com/docs/rate-limits). Al alcanzar el límite, la app informa que hay que esperar a que se renueve el cupo. No se actualiza automáticamente a un plan pago.

## Aplicación para instalar luego
URL de la PWA:
https://nyoaaaapshdptqiwjtpv.supabase.co/functions/v1/ia-personal-web

Abrir esa dirección en Chrome en Android. Cuando la app esté lista para instalar, usar el botón **Instalar** que aparece arriba o el menú de Chrome > **Instalar aplicación** / **Agregar a pantalla principal** (el texto puede variar). La app instalada abre en pantalla completa.

La página de GitHub Pages anterior sigue siendo un prototipo estático; para la versión privada con cuenta e historial se usará la URL de Supabase indicada arriba.

## Rutas técnicas
- `POST /functions/v1/ia-personal-api/conversations/{id}/chat`: genera respuesta con Groq y la guarda.
- `POST /functions/v1/ia-personal-api/conversations/{id}/messages`: guarda el mensaje del usuario.
- `POST /functions/v1/ia-personal-chat`: endpoint autenticado alternativo para respuestas sin guardar historial.

## Seguridad y privacidad
- Nunca colocar `GROQ_API_KEY` en `app.js`, `index.html`, repositorios públicos, capturas o almacenamiento del navegador.
- La app requiere una sesión de Supabase Auth para consultar y guardar conversaciones.
- Las conversaciones quedan en la base de datos del proyecto Supabase y se consultan mediante funciones que filtran por el usuario autenticado.
- El proveedor recibe el contexto reciente necesario para responder. No se solicita guardar conversaciones en Groq.
- El dictado puede ser procesado por los servicios de voz de Android/Chrome, según su configuración.
- No compartir contraseñas ni códigos de acceso.
