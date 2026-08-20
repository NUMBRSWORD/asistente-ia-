-- 0.7 era demasiado estricto para preguntas cortas cotidianas (ej: "mi color favorito" vs
-- el mensaje original donde se dio el dato dio 0.59 de similitud y quedaba descartado).
drop function if exists asistente.buscar_memoria(extensions.vector, uuid, int, float);
create or replace function asistente.buscar_memoria(
  query_embedding extensions.vector(1024),
  p_sesion_id uuid default null,
  match_count int default 6,
  min_similitud float default 0.4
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
  min_similitud float default 0.4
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
