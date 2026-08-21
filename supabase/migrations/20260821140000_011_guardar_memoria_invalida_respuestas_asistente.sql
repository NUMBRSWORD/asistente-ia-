-- Amplia guardar_memoria() para que, al invalidar recuerdos parecidos al corregir
-- un dato, tambien invalide respuestas viejas del asistente sobre el mismo tema.
--
-- Antes: solo invalidaba mensajes viejos con rol = 'usuario'. Resultado observado:
-- el usuario corrigio "mi color favorito es azul" (antes dijo "plomo"), el mensaje
-- viejo del usuario se invalido bien, pero varias respuestas del propio asistente
-- que seguian afirmando "Plomo" (guardadas como memoria_episodica con rol =
-- 'asistente') nunca se invalidaron -- quedaron vigente = true para siempre y el
-- agente las seguia citando, contradiciendose con la correccion mas reciente.
--
-- Limpieza de datos ya guardados con el patron viejo: ver commit que acompaña esta
-- migracion (UPDATE puntual sobre memoria_episodica, no repetible via migracion
-- porque depende del contenido textual de filas existentes).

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
  if p_rol = 'usuario' then
    update asistente.memoria_episodica
      set vigente = false
      where sesion_id = p_sesion_id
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
