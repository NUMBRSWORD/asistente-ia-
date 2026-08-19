-- Busca en la memoria episodica los recuerdos mas relevantes semanticamente
create or replace function asistente.buscar_memoria(
  query_embedding extensions.vector(1536),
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

-- Busca en el vault de Obsidian los chunks mas relevantes
create or replace function asistente.buscar_vault(
  query_embedding extensions.vector(1536),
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

-- Mantiene 'ultimo_mensaje_en' de la sesion actualizado automaticamente
create or replace function asistente.actualizar_ultimo_mensaje()
returns trigger
language plpgsql
as $$
begin
  update asistente.sesiones
    set ultimo_mensaje_en = now()
    where id = new.sesion_id;
  return new;
end;
$$;

create trigger trg_actualizar_ultimo_mensaje
  after insert on asistente.memoria_episodica
  for each row
  when (new.sesion_id is not null)
  execute function asistente.actualizar_ultimo_mensaje();
