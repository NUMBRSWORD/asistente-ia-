-- Test funcional: el trigger debe actualizar ultimo_mensaje_en al insertar memoria
begin;
create extension if not exists pgtap with schema extensions;
select plan(2);

do $$
declare
  v_sesion_id uuid;
  v_ts_inicial timestamptz;
  v_ts_actualizado timestamptz;
begin
  insert into asistente.sesiones (canal, canal_id)
    values ('telegram', 'test_chat_123')
    returning id, ultimo_mensaje_en into v_sesion_id, v_ts_inicial;

  perform pg_sleep(0.05);

  insert into asistente.memoria_episodica (sesion_id, rol, contenido)
    values (v_sesion_id, 'usuario', 'mensaje de prueba');

  select ultimo_mensaje_en into v_ts_actualizado
    from asistente.sesiones where id = v_sesion_id;

  perform ok(v_ts_actualizado > v_ts_inicial, 'ultimo_mensaje_en debe actualizarse tras insertar memoria');
  perform ok(v_sesion_id is not null, 'La sesión de prueba debe haberse creado');
end $$;

select * from finish();
rollback;
