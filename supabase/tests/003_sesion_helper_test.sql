-- Tests de la función obtener_o_crear_sesion (idempotencia de sesiones para n8n)
begin;
create extension if not exists pgtap with schema extensions;
select plan(3);

-- 1. La función existe
select has_function('asistente', 'obtener_o_crear_sesion', 'Función obtener_o_crear_sesion debe existir');

-- 2. Llamarla dos veces con el mismo canal_id debe devolver el mismo id (idempotente)
select results_eq(
  $$
    select (select sesion_id from asistente.obtener_o_crear_sesion('telegram', 'chat_test_123')) =
           (select sesion_id from asistente.obtener_o_crear_sesion('telegram', 'chat_test_123'))
  $$,
  $$ values (true) $$,
  'Debe reutilizar la sesión existente para el mismo canal_id'
);

-- 3. Con un canal_id distinto debe crear una sesión distinta
select isnt(
  (select sesion_id from asistente.obtener_o_crear_sesion('telegram', 'chat_test_123')),
  (select sesion_id from asistente.obtener_o_crear_sesion('telegram', 'chat_test_999')),
  'Debe crear una sesión distinta para un canal_id distinto'
);

select * from finish();
rollback;
