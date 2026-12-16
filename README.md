# IA Personal Propia

Asistente privado pensado para Android, con entrada por escritura y micrófono, y salida por el parlante del teléfono o dispositivos Bluetooth conectados.

## Objetivo del primer MVP
- Interfaz simple y legible para el Motorola Edge 60 Fusion.
- Conversación por texto.
- Dictado por micrófono cuando Chrome/Android lo soporte.
- Lectura de respuestas en voz alta con las voces disponibles en Android.
- Conversación de prueba guardada localmente en el navegador.
- Instalación como aplicación web progresiva (PWA).
- Publicación automática mediante GitHub Actions y GitHub Pages.

## Estado actual
La primera versión de la interfaz está cargada en la rama `main`. Incluye controles de escritura, micrófono, lectura en voz alta, borrado y recuperación de la conversación local.

**Todavía no está conectada a un modelo de inteligencia artificial.** Las respuestas actuales son mensajes de prueba. La siguiente etapa es conectar un backend seguro y el motor de IA, sin exponer claves privadas en el código del teléfono.

## Privacidad y límites
- El historial de esta versión se guarda en el almacenamiento local del navegador de ese dispositivo.
- El botón «Borrar conversación» elimina ese historial local.
- El reconocimiento de voz puede procesarse mediante los servicios de Android/Chrome, según la configuración del teléfono.
- No se envían conversaciones a un backend propio en esta etapa.

## Publicación
El flujo de GitHub Actions intenta publicar el contenido del repositorio en GitHub Pages cada vez que se actualiza la rama `main`. La primera publicación puede requerir habilitar GitHub Pages en la configuración del repositorio.

## Próximas etapas
1. Confirmar la publicación y probar la PWA en Android.
2. Crear el backend y conectar el modelo de IA mediante credenciales seguras.
3. Incorporar memoria configurable, permisos y controles de privacidad.
4. Probar micrófono, parlante del teléfono y Bluetooth en el Motorola.
