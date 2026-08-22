-- Reconstruida el 2026-08-22 durante un control de calidad: esta migracion se habia aplicado
-- directo a la base de datos remota (sesion del 2026-08-20) pero nunca se guardo como archivo en
-- el repo, violando el principio de "ningun cambio de schema sin migracion versionada". El
-- contenido se recupero inspeccionando la definicion real de la funcion antes de que la
-- migracion 011 la modificara (ver 20260821140000_011_guardar_memoria_invalida_respuestas_asistente.sql).
--
-- NOTA: no volver a aplicar esta migracion via apply_migration -- el objeto ya existe en la base
-- de datos remota y ya quedo superado por la migracion 011. Este archivo es solo para que el
-- historial de `supabase/migrations` coincida con lo que de verdad se aplico, en orden.

create or replace function asistente.guardar_memoria(
  p_sesion_id uuid,
  p_rol text,
  p_contenido text,
  p_embedding vector,
  p_importancia smallint default 1,
  p_umbral_similitud double precision default 0.88
)
returns uuid
language plpgsql
as $function$
declare
  v_nuevo_id uuid;
begin
  -- Si es un mensaje del usuario, invalidar recuerdos previos muy parecidos
  -- (mismo tema / dato que probablemente esta siendo actualizado o corregido)
  if p_rol = 'usuario' then
    update asistente.memoria_episodica
      set vigente = false
      where sesion_id = p_sesion_id
        and rol = 'usuario'
        and vigente = true
        and 1 - (embedding <=> p_embedding) >= p_umbral_similitud;
  end if;

  insert into asistente.memoria_episodica
    (sesion_id, rol, contenido, embedding, importancia)
  values
    (p_sesion_id, p_rol, p_contenido, p_embedding, p_importancia)
  returning id into v_nuevo_id;

  return v_nuevo_id;
end;
$function$;
