# Control del teléfono — estado y siguiente etapa

Actualizado: 2026-12-17

## Estado confirmado

- El control del teléfono es un módulo de IA Personal Propia, no un producto separado.
- Existe una app Android nativa inicial en la rama android-companion-foundation.
- La app base compila correctamente en GitHub Actions.
- La app actual solo permite acciones manuales locales predefinidas: abrir WhatsApp, Chrome, cámara, Bluetooth, ajustes y alarmas.
- No está conectada a Supabase, no recibe órdenes remotas y todavía no se instaló ni probó en el Motorola Edge 60 Fusion.
- Se retiró el mecanismo anterior de órdenes por enlaces profundos sin autenticación.
- La app no solicita permisos de accesibilidad, contactos, SMS, administración del dispositivo ni permisos amplios de archivos.

## Emparejamiento seguro

Se documentó el diseño técnico en la rama android-companion-foundation, archivo android/PAIRING-SECURITY-DESIGN.md.

El diseño requiere:
- Sesión normal de Supabase Auth en la web para que el propietario autorice el vínculo.
- Código de emparejamiento aleatorio de un solo uso, con hash en backend, vencimiento breve y consumo atómico.
- Clave ECDSA P-256 generada y protegida por Android Keystore; la clave privada nunca se exporta.
- Clave pública registrada en el backend y asociada al propietario.
- Firma criptográfica de cada orden, protección contra repetición, auditoría y revocación inmediata.
- Ninguna contraseña, OTP, PIN, patrón, huella o rostro compartido con la IA.
- Ninguna clave service-role, Groq o secreto de backend dentro del APK o del frontend.

## Próximos pasos

1. Revisar el contrato de API y el modelo de amenazas.
2. Crear las tablas privadas y operaciones atómicas de emparejamiento y revocación con RLS.
3. Implementar el código temporal desde la web autenticada.
4. Implementar claves Android Keystore y firma de solicitudes.
5. Probar el flujo completo con una sesión real y el Motorola antes de habilitar órdenes remotas.

## Límites operativos

No habilitar el trabajador cron, facturación ni servicios pagos como parte de esta etapa. Las órdenes que puedan enviar mensajes, publicar, comprar, pagar, borrar datos o afectar a terceros seguirán requiriendo confirmación explícita.

## Verificación de CI — 2026-12-17

- Android build del commit 46dd2a729f0e8cb4308d713d1b7447c80e2047b4: success.
- Android build de los dos commits previos de endurecimiento: success.
- Publicación de GitHub Pages del commit 969ff202f1850f5a540f35a88d1d9a7bc03099c6: success.
- Estos resultados verifican compilación y publicación, no instalación ni prueba física en el teléfono.