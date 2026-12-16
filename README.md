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
- Modelo inicial gratuito: `openai/gpt-oss-20b`.
- Dictado por micrófono mediante Web Speech API, cuando Chrome/Android lo permita.
- Lectura de respuestas en voz alta mediante las voces disponibles en Android.
- Instalación como PWA en la pantalla de inicio.

## Estado de activación
La aplicación, las funciones de backend y el almacenamiento de mensajes están preparados. Falta crear la cuenta gratuita de Groq y agregar su clave como secreto privado `GROQ_API_KEY` en Supabase. Hasta ese momento no habrá respuestas reales del modelo.

No se configuró una tarjeta, facturación ni plan pago. El plan gratuito de Groq tiene límites de uso que pueden cambiar; consultar https://console.groq.com/docs/rate-limits.

## Instalación en Android
Abrir la URL de la aplicación en Chrome y elegir **Instalar** o **Agregar a pantalla principal**. La guía técnica completa está en [docs/IA-ENGINE-SETUP.md](docs/IA-ENGINE-SETUP.md).

## Seguridad
Las claves privadas permanecen en el servidor. Nunca incluir claves de proveedores en archivos públicos, JavaScript del navegador o capturas. Las conversaciones requieren autenticación y se guardan en el proyecto privado de Supabase.

## Autonomía y trabajo continuo
La arquitectura y el estado real del trabajador autónomo están documentados en [docs/AUTONOMIA-Y-TRABAJO-CONTINUO.md](docs/AUTONOMIA-Y-TRABAJO-CONTINUO.md). El trabajo programado en la nube todavía no está activado; se habilitará después de probar el motor y configurar la autorización segura.
