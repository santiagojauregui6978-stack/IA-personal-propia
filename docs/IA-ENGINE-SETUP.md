# Motor de IA Personal: estado y puesta en marcha

## Estado
- Función Edge `ia-personal-chat` desplegada en Supabase.
- Exige una sesión válida de Supabase Auth (JWT); no acepta llamadas anónimas.
- La clave del proveedor se lee exclusivamente desde el secreto del servidor `OPENAI_API_KEY`.
- Modelo configurable mediante `IA_MODEL`; valor inicial previsto: `gpt-4.1-mini`.
- Usa la Responses API y `store: false`; el backend no guarda el contenido enviado al proveedor.
- Límite inicial: 20 mensajes por solicitud, 6.000 caracteres por mensaje y 900 tokens de salida.
- CORS limitado al sitio GitHub Pages del proyecto.
- La interfaz pública actual todavía no se conecta a esta función: antes hay que incorporar inicio de sesión seguro y probarlo con una cuenta autorizada.

## Secretos pendientes
Configurar en Supabase > Edge Functions > Secrets:
- `OPENAI_API_KEY`: clave de proyecto de OpenAI API. Nunca subirla a GitHub ni pegarla en el código del navegador.
- `IA_MODEL` (opcional): modelo elegido después de revisar precios y disponibilidad.

No se configuró ninguna clave ni se habilitó facturación. La función devuelve un aviso claro mientras falte la clave.

## Contrato de la función
POST `/functions/v1/ia-personal-chat`
Headers:
- `Authorization: Bearer <Supabase access token>`
- `apikey: <Supabase publishable key>`
- `Content-Type: application/json`

Body:
```json
{
  "messages": [
    {"role": "user", "content": "Hola"}
  ]
}
```

Respuesta:
```json
{"reply": "¡Hola! ¿En qué te ayudo?", "model": "gpt-4.1-mini"}
```

## Próximos pasos antes de activarla
1. Decidir proveedor y presupuesto mensual máximo.
2. Crear/confirmar usuario Supabase Auth para el dueño de la app.
3. Incorporar login en la PWA y enviar el token a esta función.
4. Configurar el secreto solo cuando el dueño apruebe el proveedor y el gasto.
5. Probar errores, límites, privacidad y consumo antes de uso normal.

## Seguridad
No desactivar la verificación JWT. No colocar claves privadas en `app.js`, `index.html`, archivos estáticos, repositorio ni capturas. La clave de API y la suscripción ChatGPT son servicios separados.
