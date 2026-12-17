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

## Base de datos — 2026-12-17

Se aplicó la migración aditiva `add_secure_device_pairing_tables` al proyecto Supabase:
- `private.device_pairing_sessions`: desafíos temporales; guarda solo hash SHA-256 del código, vencimiento y marca de consumo.
- `private.paired_devices`: clave pública ECDSA P-256 en formato SPKI, huella SHA-256, etiqueta, estado y revocación.
- `private.device_request_nonces`: hashes de nonces únicos asociados al dispositivo para bloquear repeticiones.
- Las tres tablas tienen RLS activado.
- No hay permisos SELECT para `anon` ni `authenticated`; el acceso de backend se limita a `service_role`.
- Se verificaron índices, restricciones de longitud/formato y relación compuesta dispositivo-propietario.
- Se creó `public.ia_personal_consume_device_pairing`, `SECURITY INVOKER`, con `search_path` vacío y ejecución solo para `service_role`; consume el código y registra el dispositivo en una sola transacción. No se creó ningún endpoint remoto ni se habilitaron órdenes.

Verificación posterior a la migración:
- RLS habilitado en las tres tablas.
- SELECT denegado a `anon` y `authenticated`.
- SELECT permitido a `service_role`.
- Supabase Security Advisor no reportó problemas nuevos en estas tablas. Sí mostró dos avisos preexistentes del proyecto: protección contra contraseñas filtradas desactivada y extensión `pg_net` instalada en `public`; quedan fuera de esta migración y no se modificaron.

## Edge Functions de emparejamiento — 2026-12-17

Se desplegaron y versionaron dos funciones independientes:
- `ia-device-pairing-admin` v1, `verify_jwt=true`: valida la sesión del propietario; permite emitir un código aleatorio de 32 bytes con vencimiento de 5 minutos, listar hasta 50 dispositivos y revocar un dispositivo propio. El código se devuelve una sola vez y en la base solo queda su hash.
- `ia-device-enroll` v1, `verify_jwt=false`: endpoint público mínimo para el primer vínculo; valida tamaño/formato del código y la clave SPKI P-256, calcula hashes y llama a la operación SQL atómica. No acepta owner_id y devuelve solo el identificador del dispositivo.
- Los secretos de backend se leen desde variables de entorno de Edge Functions; no están en GitHub, frontend ni APK.
- No se emitió ningún código, no se registró ningún teléfono y no se activaron órdenes remotas. El flujo aún necesita pruebas funcionales autenticadas y conexión desde Android.

## Próximos pasos

1. Añadir en la web la interfaz autenticada para emitir códigos y administrar/revocar dispositivos.
2. Probar emisión, vencimiento, consumo único, duplicados y revocación mediante pruebas controladas.
3. Implementar en Android la generación/almacenamiento de claves ECDSA P-256 en Android Keystore y el intercambio del código.
4. Implementar autenticación de solicitudes firmadas, validación de nonces y auditoría.
5. Probar el flujo completo con una sesión real y el Motorola; después, recién diseñar y probar órdenes firmadas de bajo riesgo.

## Límites operativos

No habilitar el trabajador cron, facturación ni servicios pagos como parte de esta etapa. Las órdenes que puedan enviar mensajes, publicar, comprar, pagar, borrar datos o afectar a terceros seguirán requiriendo confirmación explícita.

## Verificación de CI — 2026-12-17

- Android build del commit 46dd2a729f0e8cb4308d713d1b7447c80e2047b4: success.
- Android build de los dos commits previos de endurecimiento: success.
- Android build del commit c6d53401323636d98f9dc9c59ee34d73b7e9d2ef: success (run 50018516932).
- Publicación de GitHub Pages del commit 969ff202f1850f5a540f35a88d1d9a7bc03099c6: success.
- Estos resultados verifican compilación y publicación, no instalación ni prueba física en el teléfono.
