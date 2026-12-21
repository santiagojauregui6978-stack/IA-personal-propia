# Protocolo de solicitudes firmadas del teléfono

Estado: protocolo implementado en backend y cliente Android; pendiente de prueba funcional de extremo a extremo en un teléfono real.
Fecha inicial: 2026-12-17. Estado de despliegue actualizado: 2026-12-21.

## Objetivo

Cada solicitud de la app Android al backend debe demostrar posesión de la clave privada que se creó en Android Keystore durante el emparejamiento. El servidor acepta únicamente dispositivos activos y rechaza firmas inválidas, solicitudes vencidas y nonces repetidos.

## Clave

- Algoritmo: ECDSA sobre P-256 / secp256r1 con SHA-256.
- Formato público almacenado: DER SubjectPublicKeyInfo (SPKI).
- La clave privada no se exporta ni se envía.
- La clave privada se usa con `SHA256withECDSA` desde Android Keystore.
- Android convierte la firma ASN.1 DER de Java a los 64 bytes `r || s` requeridos por Web Crypto ECDSA. El servidor rechaza longitudes distintas de 64 bytes.

## Cabeceras obligatorias

- `X-IA-Device-Id`: UUID del dispositivo.
- `X-IA-Timestamp`: segundos Unix UTC, decimal, sin signo ni espacios.
- `X-IA-Nonce`: 32 bytes aleatorios codificados Base64URL sin padding (43 caracteres).
- `X-IA-Signature`: firma ECDSA P-256 en formato Base64URL sin padding (86 caracteres para 64 bytes).

No se acepta una identidad de propietario enviada por Android. El propietario se obtiene del registro del dispositivo en el backend.

## Canonicalización

El cliente calcula SHA-256 del cuerpo HTTP exacto en bytes UTF-8. Para un cuerpo vacío, el hash es SHA-256 de cero bytes.

La cadena firmada, codificada UTF-8, es exactamente:

```
IA-DEVICE-V1
<METHOD>
<PATH_AND_QUERY>
<TIMESTAMP>
<NONCE>
<BODY_SHA256_HEX_LOWERCASE>
```

Reglas:
- Método HTTP en mayúsculas.
- Path y query exactos, comenzando con `/`; sin host ni fragmento.
- Timestamp decimal en segundos.
- Nonce Base64URL exacto.
- Hash hexadecimal minúsculo de 64 caracteres.
- Cada campo separado por un único LF (`\n`); sin CR, sin espacios y sin LF final.
- No se normaliza ni se vuelve a serializar el cuerpo después de firmarlo.

## Validación en servidor

1. Rechazar método, ruta, cabeceras, tipos de contenido y tamaños no permitidos.
2. Parsear UUID, timestamp, nonce y firma con formatos y longitudes exactos.
3. Exigir timestamp dentro de una ventana máxima de 60 segundos respecto del reloj del servidor.
4. Obtener el dispositivo por ID y exigir estado `active`; recuperar owner_id y SPKI desde la tabla privada.
5. Importar SPKI como ECDSA P-256 y verificar la firma sobre la cadena canonicalizada.
6. Solo después de verificar la firma, llamar a `public.ia_personal_register_device_nonce`, RPC atómica que inserta el hash del nonce con vencimiento breve y actualiza `last_seen_at`. La restricción única por dispositivo rechaza repeticiones concurrentes.
7. La respuesta no incluye clave pública privada, propietario ni datos de otros dispositivos.

La verificación criptográfica se realiza en la Edge Function; `ia_personal_register_device_nonce` ya está aplicada en Supabase, es `SECURITY INVOKER`, usa `search_path = ''` y es ejecutable únicamente por `service_role`. Se verificó que `anon` y `authenticated` no tienen permiso de ejecución. No se utilizarán funciones `SECURITY DEFINER`.

## Política inicial de órdenes

- No se ejecutan órdenes recibidas por deep links, notificaciones ni enlaces externos.
- Primera fase: sondeo manual bajo demanda, sin servicio persistente ni ejecución en segundo plano.
- Primera acción remota permitida en pruebas: abrir una aplicación de una lista fija (WhatsApp, Chrome, cámara, ajustes, Bluetooth y alarmas). El cliente ignora cualquier paquete fuera de esa lista.
- El backend nunca envía código Kotlin, JavaScript, shell, comandos de sistema ni nombres de componentes arbitrarios.
- Enviar mensajes, publicar, comprar, pagar, borrar, compartir datos o modificar configuraciones sensibles exige confirmación explícita en el Motorola.
- Cada orden tiene ID aleatorio, vencimiento, estado y resultado mínimo. El dispositivo acusa recibo de cada ID una sola vez.
- Revocar un dispositivo invalida solicitudes nuevas de inmediato. Las órdenes pendientes se cancelan.

## Implementación disponible en backend y cliente

- Helper Android de firma ECDSA implementado en `DeviceRequestSigner.kt`.
- Edge Function `ia-device-auth` v6 (activa en producción): `/verify`, `/commands/next` y `/commands/{id}/state` verifican firma, vigencia, dispositivo activo y nonce único. Los cuerpos de cambio de estado también se firman.
- RPC de consulta de clave pública, registro atómico de nonce y cola privada aplicadas, restringidas a `service_role`.
- La cola permite solo acciones enumeradas, caducidad breve, lease temporal y transiciones que exigen confirmación local. Al revocar un dispositivo se cancelan las órdenes pendientes; una orden que ya está en `executing` no puede detenerse retroactivamente.
- `ia-device-command-admin` v4 (activa en producción) exige JWT válido del propietario para crear órdenes; no confía en `owner_id` recibido del cliente.
- La app incluye consulta manual y un diálogo «Autorizar/Rechazar»; valida otra vez el tipo de orden antes de ejecutar una actividad permitida. La compilación más reciente registrada terminó correctamente (run `50028007798`, commit `5dfd8f7`).
- Tanto inscripción como solicitudes firmadas envían la clave publicable `apikey` del proyecto Supabase; no es una clave secreta.

## Pendiente de validar

- Prueba real con un teléfono emparejado y sesión autenticada.
- Pruebas de firma real, repetición de nonce, vencimiento, revocación, autorización/rechazo y registro de resultado.
- Revisión operativa de límites de frecuencia del endpoint público de inscripción. El código de vínculo tiene 256 bits de entropía, un solo uso y vencimiento breve; aun así, no se debe describir el endpoint como limitado por tasa hasta implementar y verificar ese control.

Este documento define el contrato antes de programar ambas puntas. No es prueba de que el control remoto esté disponible.


### Protección de inscripción — actualización 2026-12-17

El endpoint público `ia-device-enroll` v4 (activa en producción) exige `cf-connecting-ip` del ingreso alojado y falla cerrado si falta. No usa `X-Forwarded-For` para decisiones de seguridad. Calcula HMAC-SHA-256 del origen con la clave secreta del backend y almacena solo ese identificador derivado. La RPC privada aplica un máximo de 10 solicitudes por IP en 10 minutos, con respuesta HTTP 429 y `Retry-After`. La tabla tiene RLS y la RPC solo puede ejecutarse con `service_role`. Esto reduce abuso desde una sola IP, pero no constituye una defensa completa contra ataques distribuidos.

## Estado de despliegue verificado — 2026-12-21

- `ia-device-enroll` v4 está activa. La IP se toma de `cf-connecting-ip`, se deriva con HMAC usando el secreto de backend y la RPC `ia_personal_check_device_enroll_rate_limit` aplica 10 solicitudes por ventana de 10 minutos por origen derivado. La tabla de límites solo es accesible a `service_role`; la función RPC también está restringida a `service_role`.
- `ia-device-auth` v6 está activa para verificación, consulta de órdenes y actualización de estados firmados.
- `ia-device-pairing-admin` v2 y `ia-device-command-admin` v4 están activas y requieren JWT; además validan la sesión con `auth.getUser`.
- El cliente web incluye emisión de código temporal, consulta y revocación de dispositivos, y envío de acciones enumeradas.
- La aplicación Android de la rama `android-companion-foundation` compila. El Release `android-latest` fue publicado el 2026-12-21.
- Todo lo anterior acredita implementación, despliegue y compilación. No acredita todavía emparejamiento ni ejecución real en el Motorola; esas pruebas siguen pendientes.
