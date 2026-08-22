-- Reconstruida el 2026-08-22 durante un control de calidad (ver nota en 006_guardar_memoria_dedup
-- sobre por que esta migracion faltaba en el repo). Contenido recuperado inspeccionando el schema
-- real de asistente.vault_pdf_procesados.
--
-- NOTA: no volver a aplicar via apply_migration en el proyecto actual -- ya existe en la base de
-- datos remota. Este archivo es solo para dejar el historial versionado.
--
-- Tabla de control incremental para la rama de ingesta de PDFs (Fase 3C) -- registra tambien el
-- metodo de extraccion usado (texto nativo vs OCR con vision de Claude), a diferencia de
-- vault_ingesta_control que no distingue metodo.

create table if not exists asistente.vault_pdf_procesados (
  ruta_archivo text primary key,
  nombre_archivo text,
  metodo_extraccion text,
  procesado_en timestamptz not null default now()
);
