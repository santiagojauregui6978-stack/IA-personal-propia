# Configuración de Firebase Cloud Messaging para Android

## Estado actual

La app Android usa el identificador de paquete `com.iapersonal.propia`. El repositorio todavía no contiene `google-services.json`, Firebase Messaging ni un servicio Android que reciba notificaciones. Por eso FCM no está activo.

La arquitectura aprobada en PR #9 se mantiene: FCM será únicamente una señal para despertar/avisar al teléfono. El Motorola consultará después las órdenes reales por HTTPS, firmando cada solicitud con la clave ECDSA que ya está emparejada. El contenido de una notificación nunca autorizará ni ejecutará una orden.

## Paso que requiere al propietario

1. Abrir https://console.firebase.google.com/ e iniciar sesión con una cuenta Google propia.
2. Crear un proyecto nuevo llamado, por ejemplo, `IA Personal Propia`. El nombre es sólo una etiqueta; se puede elegir otro.
3. Dentro del proyecto, seleccionar **Agregar aplicación** y elegir **Android**.
4. En **Nombre del paquete Android**, escribir exactamente `com.iapersonal.propia`. No usar el nombre visible «IA Personal» ni el identificador de Supabase.
5. Completar el registro. Para la primera integración de FCM no hace falta configurar SHA-1 ni Google Analytics.
6. Descargar el archivo `google-services.json` que ofrece Firebase.
7. Adjuntar ese archivo en esta conversación para poder incorporarlo al proyecto y validar la configuración.

## Seguridad

- `google-services.json` contiene identificadores y configuración de cliente; no es una clave de cuenta de servicio. Aun así, debe corresponder al proyecto Firebase propio y al paquete exacto.
- No generar, descargar ni compartir claves JSON de **Service Account**, claves privadas, credenciales administrativas ni archivos de cuentas de servicio.
- No enviar contraseñas, códigos de verificación ni códigos de recuperación.
- La seguridad de las órdenes seguirá dependiendo de la autenticación del dispositivo, la firma ECDSA, la política local cifrada y las validaciones del servidor; no de mantener secreto el archivo de configuración cliente.
- FCM no recibirá instrucciones ejecutables ni contenido privado de conversaciones. Como máximo transportará un aviso mínimo para que la app consulte el servidor autenticado.

## Trabajo técnico posterior a recibir el archivo

1. Añadir Firebase BoM y Firebase Messaging compatibles con el proyecto Android.
2. Integrar el plugin de Google Services y comprobar que el archivo corresponde al applicationId.
3. Crear un servicio `FirebaseMessagingService` que sólo procese avisos mínimos y dispare una consulta autenticada al endpoint existente.
4. Registrar/renovar el token FCM en el servidor mediante una operación autenticada y firmada por el dispositivo; no aceptar tokens enviados por clientes no emparejados.
5. Añadir permisos y canal de notificaciones Android, con controles visibles para pausar y revocar.
6. Probar compilación, recepción, renovación de token, revocación y comportamiento sin red antes de publicar una APK.

No se habilitará ejecución automática por el mero hecho de instalar FCM. El servicio, las restricciones de Android y la política local deben estar implementados y probados primero.
