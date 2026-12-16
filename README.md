# IA Personal Propia

Asistente privado para Android, con entrada por escritura y micrófono, y salida por el parlante del teléfono o dispositivos Bluetooth conectados.

## Objetivo del primer MVP
- Interfaz simple, legible y cómoda desde el Motorola Edge 60 Fusion.
- Conversación por texto.
- Dictado por micrófono cuando el navegador lo soporte.
- Lectura de respuestas en voz alta mediante las voces disponibles en Android.
- Diseño instalable como aplicación web progresiva (PWA).

## Estado real
Esta primera etapa construye la interfaz y las capacidades locales de voz. Todavía no conecta un modelo de IA ni guarda conversaciones en la nube. Esas funciones requieren configurar un servicio de backend y sus credenciales de forma segura; nunca se debe poner una clave privada dentro del código del teléfono.

## Cómo probar
Abrir `index.html` desde un servidor HTTPS compatible. Para instalarla en Android, publicar la PWA en un hosting HTTPS y usar Chrome > menú > Añadir a pantalla principal.

## Privacidad
El prototipo no envía el texto ni el audio a un servidor propio. El reconocimiento de voz puede depender del servicio de reconocimiento configurado por Android/Chrome.
