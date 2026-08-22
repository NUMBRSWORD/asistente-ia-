-- Reconstruida el 2026-08-22 durante un control de calidad (ver nota en 006_guardar_memoria_dedup
-- sobre por que esta migracion faltaba en el repo). Contenido recuperado inspeccionando el schema
-- real de asistente.vault_audio_procesados.
--
-- NOTA: no volver a aplicar via apply_migration en el proyecto actual -- ya existe en la base de
-- datos remota. Este archivo es solo para dejar el historial versionado.
--
-- Tabla de control incremental para la rama de ingesta de audio/video de clases grabadas
-- (Fase 3B) -- mismo patron que vault_ingesta_control, pero separada porque el flujo de
-- audio/video (Whisper + resumen) es distinto al de texto/vtt.

create table if not exists asistente.vault_audio_procesados (
  ruta_archivo text primary key,
  nombre_archivo text,
  procesado_en timestamptz not null default now()
);
