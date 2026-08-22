-- Reconstruida el 2026-08-22 durante un control de calidad (ver nota en 006_guardar_memoria_dedup
-- sobre por que esta migracion faltaba en el repo). Contenido recuperado inspeccionando el schema
-- real de asistente.deudas y las funciones registrar_deuda/actualizar_saldo_deuda/plan_pago_deudas.
--
-- NOTA: no volver a aplicar via apply_migration en el proyecto actual -- ya existen en la base de
-- datos remota. Este archivo es solo para dejar el historial versionado.

create table if not exists asistente.deudas (
  id uuid primary key default gen_random_uuid(),
  nombre text not null,
  saldo_actual numeric not null,
  tasa_interes numeric not null default 0,
  pago_minimo numeric not null default 0,
  activa boolean not null default true,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);

create or replace function asistente.registrar_deuda(
  p_nombre text,
  p_saldo numeric,
  p_tasa_interes numeric default 0,
  p_pago_minimo numeric default 0
)
returns asistente.deudas
language sql
as $function$
  insert into asistente.deudas (nombre, saldo_actual, tasa_interes, pago_minimo)
  values (p_nombre, p_saldo, p_tasa_interes, p_pago_minimo)
  returning *;
$function$;

create or replace function asistente.actualizar_saldo_deuda(
  p_id uuid,
  p_nuevo_saldo numeric
)
returns asistente.deudas
language sql
as $function$
  update asistente.deudas
  set saldo_actual = p_nuevo_saldo,
      actualizado_en = now(),
      activa = (p_nuevo_saldo > 0)
  where id = p_id
  returning *;
$function$;

-- Metodo 'avalancha' (default): prioriza pagar primero la deuda con mayor tasa de interes.
-- Metodo 'bola_nieve': prioriza pagar primero la deuda con menor saldo.
create or replace function asistente.plan_pago_deudas(
  p_metodo text default 'avalancha'
)
returns setof asistente.deudas
language sql
as $function$
  select * from asistente.deudas
  where activa = true
  order by
    case when p_metodo = 'bola_nieve' then saldo_actual end asc,
    case when p_metodo = 'avalancha' then tasa_interes end desc;
$function$;
