-- Cambia el retorno de obtener_o_crear_sesion de escalar a tabla de una columna,
-- para que la respuesta de PostgREST sea consistente con buscar_memoria/buscar_vault
-- (un arreglo JSON, en vez de un valor JSON suelto) al consumirla desde n8n.
drop function if exists asistente.obtener_o_crear_sesion(text, text);

create or replace function asistente.obtener_o_crear_sesion(
  p_canal text,
  p_canal_id text
)
returns table (sesion_id uuid)
language plpgsql
as $$
declare
  v_id uuid;
begin
  select id into v_id
  from asistente.sesiones
  where canal = p_canal and canal_id = p_canal_id and activa = true
  order by iniciado_en desc
  limit 1;

  if v_id is null then
    insert into asistente.sesiones (canal, canal_id)
    values (p_canal, p_canal_id)
    returning id into v_id;
  end if;

  return query select v_id;
end;
$$;
