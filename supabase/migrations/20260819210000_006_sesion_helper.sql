-- Obtiene la sesion activa para un canal/canal_id, o la crea si no existe (idempotente para n8n)
create or replace function asistente.obtener_o_crear_sesion(
  p_canal text,
  p_canal_id text
)
returns uuid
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

  return v_id;
end;
$$;
