-- Cambia de embeddings OpenAI (1536 dim) a Voyage AI voyage-4-lite (1024 dim, recomendado por Anthropic para RAG con Claude)
-- Las tablas estan vacias todavia, asi que no hace falta reprocesar datos existentes.

drop index if exists asistente.idx_memoria_embedding_hnsw;
drop index if exists asistente.idx_vault_embedding_hnsw;

alter table asistente.memoria_episodica alter column embedding type extensions.vector(1024);
alter table asistente.vault_embeddings alter column embedding type extensions.vector(1024);

create index idx_memoria_embedding_hnsw
  on asistente.memoria_episodica
  using hnsw (embedding extensions.vector_cosine_ops);

create index idx_vault_embedding_hnsw
  on asistente.vault_embeddings
  using hnsw (embedding extensions.vector_cosine_ops);

drop function if exists asistente.buscar_memoria(extensions.vector, uuid, int, float);
create or replace function asistente.buscar_memoria(
  query_embedding extensions.vector(1024),
  p_sesion_id uuid default null,
  match_count int default 6,
  min_similitud float default 0.7
)
returns table (
  id uuid,
  contenido text,
  rol text,
  similitud float,
  creado_en timestamptz
)
language sql stable
as $$
  select
    m.id,
    m.contenido,
    m.rol,
    1 - (m.embedding <=> query_embedding) as similitud,
    m.creado_en
  from asistente.memoria_episodica m
  where m.vigente = true
    and (p_sesion_id is null or m.sesion_id = p_sesion_id)
    and 1 - (m.embedding <=> query_embedding) >= min_similitud
  order by m.embedding <=> query_embedding
  limit match_count;
$$;

drop function if exists asistente.buscar_vault(extensions.vector, int, float);
create or replace function asistente.buscar_vault(
  query_embedding extensions.vector(1024),
  match_count int default 8,
  min_similitud float default 0.65
)
returns table (
  id uuid,
  ruta_archivo text,
  titulo text,
  contenido_chunk text,
  similitud float
)
language sql stable
as $$
  select
    v.id,
    v.ruta_archivo,
    v.titulo,
    v.contenido_chunk,
    1 - (v.embedding <=> query_embedding) as similitud
  from asistente.vault_embeddings v
  where 1 - (v.embedding <=> query_embedding) >= min_similitud
  order by v.embedding <=> query_embedding
  limit match_count;
$$;
