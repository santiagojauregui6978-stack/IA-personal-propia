# Reconciliación del historial de migraciones Supabase

Fecha de auditoría: 2026-12-23
Proyecto: `nyoaaaapshdptqiwjtpv`

## Resultado verificado (solo lectura)

Se compararon los identificadores de migración registrados en el proyecto remoto con los nombres de archivo SQL del directorio `supabase/migrations` de la rama `main`.

- Supabase CLI/MCP `list_migrations`: **49 migraciones** registradas.
- Consulta directa de solo lectura a `supabase_migrations.schema_migrations`: **49 filas**.
- Rama `main`: **36 archivos SQL**.
- Identificadores de versión exactamente coincidentes entre archivos y remoto: **11**.
- Versiones presentes en el historial remoto que no tienen un archivo con el mismo prefijo de versión en `main`: **38**.
- Archivos SQL de `main` cuyo prefijo de versión no está registrado en remoto: **25**.
- Las ramas `android-unattended-architecture` y `android-policy-command-gate` consultadas solo contienen un archivo SQL en `supabase/migrations` (`20261217000000_project_planning.sql`).

La diferencia no demuestra por sí sola que falten objetos de base de datos: varias migraciones parecen haber sido renombradas/reagrupadas o versionadas con marcas de tiempo diferentes. Pero sí demuestra que no se puede asumir que el historial versionado de Git represente exactamente el historial aplicado en el proyecto remoto.

## Decisión de seguridad

**No crear ni aplicar todavía una migración FCM en el proyecto remoto.** Tampoco ejecutar `migration repair`, `db push`, `db reset`, ni editar manualmente `supabase_migrations.schema_migrations`.

No se debe marcar como aplicadas migraciones que no se hayan reconciliado por contenido. No se deben volver a ejecutar migraciones históricas a ciegas.

## Próxima secuencia segura

1. Obtener un inventario de los archivos SQL de todas las migraciones históricas originales que correspondan a las 49 versiones remotas, desde commits/ramas/PRs anteriores o desde un respaldo confiable.
2. Comparar cada SQL histórico con el esquema y las funciones actuales del proyecto, registrando equivalencias cuando una migración haya sido renombrada o consolidada.
3. Determinar qué archivos representan cambios ya aplicados y cuáles son posteriores o exclusivos de Git.
4. Preparar una migración de reconciliación solo después de demostrar el estado real. Si el historial necesita reparación, elaborar un plan explícito, revisable y reversible antes de cualquier operación.
5. Mantener la futura tabla de tokens FCM y sus funciones fuera de producción hasta completar esa reconciliación.

## Alcance de esta auditoría

- Solo se ejecutaron consultas de lectura y listados.
- No se alteraron tablas, funciones, políticas, migraciones ni datos.
- No se registraron ni enviaron tokens FCM.
- No se modificó la aplicación Android ni el emparejamiento criptográfico.
- Esta documentación no autoriza ni realiza cambios de producción.
