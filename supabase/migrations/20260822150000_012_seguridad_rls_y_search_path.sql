-- Control de calidad (2026-08-22): corrige 2 hallazgos reales de seguridad detectados con
-- Supabase Advisors, ambos introducidos por las tablas/funciones agregadas en la sesion del
-- 22 de agosto que nunca pasaron por una revision de seguridad:
--
-- 1. RLS deshabilitado del todo (no solo "sin politicas") en 4 tablas nuevas: finanzas, deudas,
--    vault_audio_procesados, vault_pdf_procesados. finanzas y deudas contienen datos financieros
--    personales -- sin RLS, cualquier rol con acceso a la tabla (no solo service_role) podria
--    leerlas. Se activa RLS sin politicas, igual que el resto de tablas del esquema (el diseño
--    del proyecto es que solo `service_role` accede, vía bypass de RLS, no via políticas).
--
-- 2. 9 funciones con "search_path mutable" (WARN de Supabase Advisors) -- sin un search_path
--    explicito, una funcion SECURITY DEFINER (o incluso invoker, en ciertos escenarios) es
--    vulnerable a que alguien con permiso de crear objetos en un esquema anterior en el
--    search_path intercepte referencias sin calificar. Riesgo bajo en este proyecto (un solo
--    usuario, sin otros roles con CREATE), pero es una correccion barata y correcta igual.

-- 1. Activar RLS en las 4 tablas que quedaron sin protección
alter table asistente.finanzas enable row level security;
alter table asistente.deudas enable row level security;
alter table asistente.vault_audio_procesados enable row level security;
alter table asistente.vault_pdf_procesados enable row level security;

-- 2. Fijar search_path explícito en las 9 funciones señaladas por el linter
alter function asistente.actualizar_ultimo_mensaje() set search_path = 'asistente, public';
alter function asistente.obtener_o_crear_sesion(text, text) set search_path = 'asistente, public';
alter function asistente.buscar_memoria(vector, uuid, integer, double precision) set search_path = 'asistente, public';
alter function asistente.buscar_vault(vector, integer, double precision) set search_path = 'asistente, public';
alter function asistente.guardar_memoria(uuid, text, text, vector, smallint, double precision) set search_path = 'asistente, public';
alter function asistente.registrar_gasto(uuid, numeric, text, text) set search_path = 'asistente, public';
alter function asistente.resumen_finanzas(text) set search_path = 'asistente, public';
alter function asistente.registrar_deuda(text, numeric, numeric, numeric) set search_path = 'asistente, public';
alter function asistente.actualizar_saldo_deuda(uuid, numeric) set search_path = 'asistente, public';
alter function asistente.plan_pago_deudas(text) set search_path = 'asistente, public';
