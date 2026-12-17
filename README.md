# IA Personal Propia

Asistente personal privado para Android, pensado para conversar por texto y voz, usando el micrófono y la salida de audio activa del teléfono o de Bluetooth.

## Aplicación
La versión privada con inicio de sesión e historial se publica como PWA en Supabase:
https://nyoaaaapshdptqiwjtpv.supabase.co/functions/v1/ia-personal-web

La versión de GitHub Pages es el primer prototipo estático y no es la aplicación privada definitiva.

## Funciones preparadas
- Inicio de sesión con Supabase Auth.
- Conversaciones guardadas en Supabase.
- Motor de lenguaje conectado a Groq mediante una función segura de servidor.
- Modelo inicial: `openai/gpt-oss-20b`.
- Dictado por micrófono mediante Web Speech API, cuando Chrome/Android lo permita.
- Lectura de respuestas en voz alta mediante las voces disponibles en Android.
- Selector de voz y botón para escuchar una prueba antes de elegir.
- Instalación como PWA en la pantalla de inicio.
- Límite de consumo del chat: 20 solicitudes por propietario por ventana fija de 60 segundos; ante fallo del control de límite, el backend bloquea la solicitud.

## Estado técnico
- PWA privada: función `ia-personal-web` versión 15 activa. Se corrigieron las rutas del manifiesto, icono y trabajador de servicio para que apunten a las rutas reales de Supabase.
- API privada: función `ia-personal-api` versión 27 activa y con JWT obligatorio; las respuestas incluyen `Cache-Control: no-store`.
- La clave de Groq se mantiene como secreto de servidor `GROQ_API_KEY`; no se incluye en el navegador ni en el repositorio.
- No se configuró una tarjeta ni facturación de pago para este proyecto.
- El trabajador autónomo en segundo plano todavía no está activado. El cron permanece pausado hasta completar las pruebas y autorizar expresamente su activación.

## Corrección de instalación PWA — 17-12-2026
- Se detectó que el HTML conservaba rutas relativas antiguas para el manifiesto, el icono y el trabajador de servicio, aunque el servidor ya entregaba esos recursos mediante parámetros `manifest`, `icon` y `sw`.
- Se corrigieron las tres rutas en `index.html` y en la función privada desplegada.
- La versión 15 quedó activa. Se recuperó su fuente y se verificó que el HTML desplegado coincide exactamente con `index.html` de GitHub y que ya no contiene las rutas relativas anteriores.
- La comprobación fue estática de la fuente desplegada; todavía falta probar instalación, manifiesto y trabajador de servicio en un navegador real.

## Registro y aislamiento de cuentas
- La interfaz web todavía muestra el botón «Crear mi cuenta» y llama a Supabase Auth `signUp`.
- En la última revisión del 17-12-2026, la base de datos tenía una sola cuenta registrada. Este recuento no demuestra que el registro público esté desactivado.
- La configuración global de altas de Supabase Auth no se pudo verificar desde las herramientas disponibles; no se modificó para evitar bloquear el acceso del propietario.
- Las tablas de datos personales revisadas usan RLS y políticas de propiedad por `auth.uid()`. Las tablas internas de emparejamiento y límites permanecen cerradas al acceso directo de usuarios.
- Pendiente: comprobar en el panel de Supabase si se permiten nuevas altas y decidir una política de acceso (registro cerrado o altas controladas) después de validar el inicio de sesión del propietario.

## Instalación en Android
Abrir la URL de la aplicación en Chrome y elegir **Instalar** o **Agregar a pantalla principal**. No instalar APK ni cambiar permisos especiales del teléfono hasta terminar las pruebas guiadas.

## Seguridad
Las claves privadas permanecen en el servidor. Nunca incluir claves de proveedores en archivos públicos, JavaScript del navegador o capturas. Las conversaciones requieren autenticación y se guardan en el proyecto privado de Supabase. Las acciones del teléfono requieren autorización y la autenticación del sistema, cuando corresponda, la completa el usuario.

## Autonomía y trabajo continuo
La arquitectura y el estado real del trabajador autónomo están documentados en [docs/AUTONOMIA-Y-TRABAJO-CONTINUO.md](docs/AUTONOMIA-Y-TRABAJO-CONTINUO.md). La ejecución programada en la nube todavía no está activada; se habilitará después de probar el motor y configurar la autorización segura.

## Caché y aislamiento de la PWA — 17-12-2026
- Se revisó el trabajador de servicio que entrega la función privada: solo responde a navegaciones GET del shell; no intercepta solicitudes API autenticadas (fetch/XHR), POST ni las respuestas de chat, memorias o proyectos.
- La caché usa el prefijo exclusivo `ia-personal-shell-`; al activar una versión nueva solo elimina cachés anteriores de esta misma aplicación, no las de otras aplicaciones del mismo origen.
- El servidor entrega HTML, manifiesto, icono y trabajador con `Cache-Control: no-store`. El shell se conserva únicamente para ofrecer una pantalla de respaldo si no hay conexión.
- Se sincronizaron `service-worker.js` y `manifest.webmanifest` del repositorio con las rutas reales de la PWA privada. Estos archivos estáticos del repositorio no sustituyen la función desplegada.
- La revisión fue de código y configuración; todavía falta comprobar el comportamiento HTTP y en Chrome/Android real.
- También se sincronizó `supabase/functions/ia-personal-web/index.ts` con la versión 15 realmente desplegada; antes conservaba rutas antiguas y podía provocar una regresión en un futuro despliegue. La fuente del trabajador de servicio del repositorio se comprobó idéntica a la incrustada en la PWA activa.

## Respuestas privadas sin caché — 17-12-2026
- La API autenticada ahora envía `Cache-Control: no-store` en sus respuestas, incluidas respuestas de error y preflight CORS, para evitar almacenamiento HTTP de datos personales.
- Desplegada `ia-personal-api` versión 26, con `verify_jwt=true`.
- Se recuperó la fuente desplegada y se verificó que coincide exactamente con GitHub; también se confirmó que conserva la validación del usuario y el límite de 20 respuestas por minuto.
- Verificación estática completada. Todavía falta una prueba HTTP/navegador real con sesión del propietario.

## Límite de tamaño de mensajes — 17-12-2026
- La API privada rechaza con HTTP 413 los mensajes de más de 6.000 caracteres antes de guardarlos.
- El límite coincide con el máximo de caracteres que el chat incorpora por mensaje al contexto del modelo; evita almacenar mensajes enormes que luego se procesarían solo parcialmente.
- Desplegada `ia-personal-api` versión 27 con JWT obligatorio. Se verificó que la fuente activa coincide exactamente con GitHub y conserva `Cache-Control: no-store`.
- La validación fue estática; no se envió un mensaje de prueba ni se consumió cuota del modelo.
