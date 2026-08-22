-- Reconstruida el 2026-08-22 durante un control de calidad (ver nota en 006_guardar_memoria_dedup
-- sobre por que esta migracion faltaba en el repo). Contenido recuperado inspeccionando el schema
-- real: columnas, constraints e indices de asistente.finanzas, y la definicion de las funciones
-- registrar_gasto/resumen_finanzas.
--
-- NOTA: no volver a aplicar via apply_migration en el proyecto actual -- las tablas y funciones
-- ya existen en la base de datos remota. Este archivo es solo para dejar el historial versionado.

create table if not exists asistente.finanzas (
  id uuid primary key default gen_random_uuid(),
  sesion_id uuid,
  monto numeric not null,
  categoria text not null check (categoria in ('necesidad', 'deseo', 'ahorro')),
  descripcion text,
  creado_en timestamptz not null default now()
);

create index if not exists idx_finanzas_creado_en on asistente.finanzas (creado_en);

create or replace function asistente.registrar_gasto(
  p_sesion_id uuid,
  p_monto numeric,
  p_categoria text,
  p_descripcion text
)
returns asistente.finanzas
language sql
as $function$
  insert into asistente.finanzas (sesion_id, monto, categoria, descripcion)
  values (p_sesion_id, p_monto, p_categoria, p_descripcion)
  returning *;
$function$;

create or replace function asistente.resumen_finanzas(
  p_mes text default to_char(now(), 'YYYY-MM')
)
returns table(categoria text, total numeric)
language sql
as $function$
  select categoria, sum(monto) as total
  from asistente.finanzas
  where to_char(creado_en, 'YYYY-MM') = p_mes
  group by categoria;
$function$;
