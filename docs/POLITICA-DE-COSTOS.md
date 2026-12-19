# Política de costos — IA Personal Propia

## Regla obligatoria del proyecto

IA Personal Propia no puede generar gastos variables ni compromisos económicos por decisión autónoma.

Se permiten únicamente:
- Servicios gratuitos, mientras permanezcan dentro de sus límites gratuitos.
- Suscripciones de precio fijo, económicas y previamente aprobadas por el propietario.

No se permiten:
- Cobros por hora, minuto, token, consulta, ejecución o consumo.
- Recursos que puedan quedar activos y acumular cargos.
- Activación automática de facturación, ampliación de planes o contratación de servicios.
- Acciones de la IA que creen, amplíen o renueven compromisos económicos.

## Controles antes de integrar un proveedor

1. Verificar por escrito el precio, el límite y las condiciones del nivel gratuito.
2. Confirmar que no exista facturación automática ni excedentes cobrables.
3. Si el proveedor no permite garantizar un gasto máximo de cero, no habilitar llamadas reales.
4. No guardar claves de proveedores pagos ni habilitar facturación sin autorización explícita.
5. Registrar el costo mensual máximo aprobado antes de cualquier contratación.
6. La IA no puede modificar estos controles ni autorizar gastos por sí misma.

## Situación técnica observada (18-12-2026)

- El backend actual consulta Groq para responder el chat.
- También puede realizar llamadas adicionales para proponer recuerdos y actualizar resúmenes; las acciones con herramientas pueden requerir una segunda llamada.
- El código maneja límites y errores del nivel gratuito, pero eso por sí solo no demuestra que la cuenta del proveedor tenga la facturación desactivada ni garantiza ausencia de cargos.
- Por lo tanto, no se debe activar ni probar el proveedor real hasta verificar que la cuenta y su configuración impidan cargos variables.
- Las pruebas automatizadas deben seguir usando proveedores simulados y no consumir tokens reales.

## Condición para habilitar un servicio

Solo se habilita después de que el propietario conozca y apruebe el costo fijo mensual total. Si el proveedor no ofrece una modalidad compatible con esta política, se descarta y se busca una alternativa gratuita o de suscripción fija.

## Controles de llamadas secundarias (18-12-2026)

- La extracción automática de recuerdos queda desactivada por defecto. Solo se ejecuta si el entorno configura explícitamente `IA_ENABLE_AUTOMATIC_MEMORY_EXTRACTION=true`.
- La actualización automática de resúmenes queda desactivada por defecto. Solo se ejecuta si el entorno configura explícitamente `IA_ENABLE_AUTOMATIC_SUMMARIES=true`.
- No configurar esas variables hasta verificar y aprobar las condiciones de costo del proveedor. La respuesta principal del chat sigue siendo una llamada separada y también requiere autorización económica antes de usar un proveedor real.
- Estos interruptores reducen llamadas secundarias; no garantizan por sí solos que el proveedor principal no genere cargos.
