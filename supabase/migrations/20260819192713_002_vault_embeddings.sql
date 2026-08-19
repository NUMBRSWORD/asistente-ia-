create table asistente.vault_embeddings (
  id uuid primary key default gen_random_uuid(),
  ruta_archivo text not null,           -- ruta relativa dentro del vault en Drive
  titulo text not null,
  chunk_index integer not null default 0,
  contenido_chunk text not null,
  hash_contenido text not null,         -- hash del chunk para saber si cambió y re-embeder solo lo necesario
  embedding extensions.vector(1536),
  actualizado_en timestamptz not null default now(),
  unique (ruta_archivo, chunk_index)
);
create index idx_vault_ruta on asistente.vault_embeddings (ruta_archivo);
create index idx_vault_actualizado on asistente.vault_embeddings (actualizado_en desc);

-- Tabla de control de ingesta: qué archivos ya se procesaron y cuándo, para ingesta incremental
create table asistente.vault_ingesta_control (
  ruta_archivo text primary key,
  hash_archivo text not null,
  ultima_ingesta timestamptz not null default now(),
  num_chunks integer not null default 0
);
