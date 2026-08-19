-- Esquema dedicado para no mezclar con "public" si en el futuro se agregan más dominios
create schema if not exists asistente;

-- Sesiones de conversación (una por canal/hilo activo)
create table asistente.sesiones (
  id uuid primary key default gen_random_uuid(),
  canal text not null default 'telegram',
  canal_id text not null,               -- chat_id de Telegram u otro
  iniciado_en timestamptz not null default now(),
  ultimo_mensaje_en timestamptz not null default now(),
  activa boolean not null default true,
  metadata jsonb not null default '{}'::jsonb
);
create index idx_sesiones_canal_id on asistente.sesiones (canal, canal_id);
create index idx_sesiones_activa on asistente.sesiones (activa) where activa = true;

-- Memoria episódica: cada intercambio relevante con su embedding
create table asistente.memoria_episodica (
  id uuid primary key default gen_random_uuid(),
  sesion_id uuid references asistente.sesiones(id) on delete set null,
  rol text not null check (rol in ('usuario','asistente','sistema')),
  contenido text not null,
  embedding extensions.vector(1536),
  importancia smallint not null default 1 check (importancia between 1 and 5),
  metadata jsonb not null default '{}'::jsonb,
  creado_en timestamptz not null default now(),
  vigente boolean not null default true   -- permite invalidar recuerdos obsoletos sin borrarlos
);
create index idx_memoria_sesion on asistente.memoria_episodica (sesion_id);
create index idx_memoria_creado_en on asistente.memoria_episodica (creado_en desc);
create index idx_memoria_vigente on asistente.memoria_episodica (vigente) where vigente = true;

-- Log de auditoría de cada herramienta ejecutada por el agente (trazabilidad total)
create table asistente.herramientas_ejecutadas (
  id uuid primary key default gen_random_uuid(),
  sesion_id uuid references asistente.sesiones(id) on delete set null,
  herramienta text not null,             -- 'gmail.send', 'calendar.create_event', 'drive.write', etc
  parametros jsonb not null default '{}'::jsonb,
  resultado jsonb,
  exito boolean not null default false,
  duracion_ms integer,
  creado_en timestamptz not null default now()
);
create index idx_herramientas_sesion on asistente.herramientas_ejecutadas (sesion_id);
create index idx_herramientas_creado_en on asistente.herramientas_ejecutadas (creado_en desc);

-- Configuración / feature flags del asistente (para activar/desactivar módulos sin redeploy)
create table asistente.config (
  clave text primary key,
  valor jsonb not null,
  actualizado_en timestamptz not null default now()
);

insert into asistente.config (clave, valor) values
  ('version_schema', '"1.0.0"'),
  ('voz_activada', 'false'),
  ('proactividad_activada', 'false');
