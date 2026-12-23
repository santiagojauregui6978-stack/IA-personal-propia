# Reconciliación del historial de migraciones Supabase

Fecha de comprobación adicional: 2026-12-23
Proyecto: `nyoaaaapshdptqiwjtpv`

## Resultado correcto de la comparación

La comprobación directa confirmó **49 registros remotos** en `supabase_migrations.schema_migrations` y **36 archivos SQL** en `main`.

Importante: comparar solo los prefijos de versión literales produce una diferencia engañosa, porque varios archivos fueron renombrados con timestamps distintos y tres registros remotos contienen timestamps adicionales dentro del campo `name`. La comparación correcta debe normalizar el nombre canónico, no comparar únicamente el timestamp.

La auditoría previa del PR #4 ya hizo esa normalización y documentó:
- 33 nombres canónicos presentes en ambos lados.
- 16 registros remotos sin archivo local canónico.
- 3 archivos locales sin registro remoto canónico.
- 11 coincidencias con versión exacta.
- 22 coincidencias con versión distinta.

Por lo tanto, **no deben utilizarse los conteos literales de 38/25 que aparecieron en una comparación preliminar**: no representan migraciones realmente faltantes, sino diferencias de timestamp/nombre. El análisis detallado, las tablas de correspondencia y los límites de equivalencia están en [PR #4 — Documenta divergencias del historial de migraciones](https://github.com/santiagojauregui6978-stack/IA-personal-propia/pull/4), archivo `docs/RECONCILIACION-MIGRACIONES.md`.

## Conclusión para la integración FCM

El historial está parcialmente reconciliado por nombre canónico, pero los 22 casos con versiones diferentes no deben marcarse como equivalentes solo por compartir nombre: la auditoría anterior advierte que la presencia de objetos principales no demuestra igualdad completa de funciones, permisos, triggers ni efectos secundarios.

**No crear ni aplicar todavía una migración FCM en producción.** Antes hay que resolver la revisión pendiente del PR #4 y confirmar el origen/estado de las migraciones que no tienen archivo local canónico.

## Próxima secuencia segura

1. Revisar y cerrar la reconciliación documentada en PR #4, recuperando SQL originales cuando sea posible.
2. Comparar cuerpos completos de funciones, triggers, políticas, índices, restricciones y permisos en los casos con timestamp distinto.
3. Confirmar qué archivos locales son históricos ya aplicados y cuáles requieren una decisión separada.
4. Solo después preparar la migración FCM como archivo versionado y probarla en un entorno no productivo.
5. No ejecutar `db push`, `migration repair`, `db reset` ni modificar manualmente `supabase_migrations.schema_migrations` como atajo.

## Alcance de esta comprobación

- Solo se ejecutaron listados y consultas SQL de lectura.
- No se alteraron tablas, funciones, políticas, migraciones ni datos.
- No se registraron ni enviaron tokens FCM.
- No se modificó la aplicación Android ni el emparejamiento criptográfico.
- Esta documentación no autoriza ni realiza cambios de producción.
