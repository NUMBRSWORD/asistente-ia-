# Roadmap — Asistente IA Personal

Estado general: **Fase 6 completada** ✅ (Fases 4 y 5 saltadas por ahora, ver nota)

**Nota de orden:** se saltaron las Fases 4 (agente con herramientas) y 5 (Gmail/Calendar) para
llegar directo a voz el mismo día — no son prerrequisito técnico de la Fase 6. Retomar en orden
normal (Fase 4 → 5) cuando se siga construyendo.

---

## Fase 0 — Infraestructura base ✅ COMPLETADA
- [x] Proyecto Supabase dedicado (`asistente-ia`, región `sa-east-1`)
- [x] Extensión `pgvector` (0.8.2) activada
- [x] Esquema `asistente` separado de dominios de negocio (ALQUILER, MORAL Y DISCIPLINA)
- [x] Tablas: `sesiones`, `memoria_episodica`, `vault_embeddings`, `vault_ingesta_control`,
      `herramientas_ejecutadas`, `config`
- [x] Índices HNSW para búsqueda vectorial
- [x] RLS activo en todas las tablas (solo `service_role` tiene acceso)
- [x] Funciones RPC: `buscar_memoria()`, `buscar_vault()`
- [x] Trigger de actualización automática de sesión
- [x] Repositorio con control de versiones (`supabase/migrations`)
- [x] Suite de tests pgTAP (`supabase/tests`)
- [x] Pipeline CI/CD en GitHub Actions (tests + deploy + escaneo de secretos)

## Fase 1 — Bot básico funcional ✅ COMPLETADA
- [x] Crear bot en Telegram (@BotFather) y guardar token en credencial de n8n
- [x] Flujo n8n: Telegram Trigger → nodo Claude (API) → responde texto
- [x] Prompt de sistema base (personalidad, límites, tono)
- [x] Test manual: enviar mensaje y recibir respuesta coherente
- **Criterio de éxito:** conversación de ida y vuelta funcionando end-to-end

## Fase 2 — Memoria episódica (RAG de conversaciones) ✅ COMPLETADA
- [x] Nodo n8n que genera embedding de cada mensaje (Voyage AI, voyage-4-lite, 1024 dim)
- [x] Insertar en `asistente.memoria_episodica` (con `sesion_id`, `rol`, `embedding`)
- [x] Antes de responder: llamar `buscar_memoria()` vía RPC y pasar resultados al prompt
- [x] Test: verificar que el asistente recuerda algo mencionado en mensajes anteriores
- **Criterio de éxito:** el asistente cita correctamente algo dicho en una sesión anterior
- **Nota técnica:** el umbral de similitud de `buscar_memoria`/`buscar_vault` se bajó de 0.7 a 0.4 —
  0.7 era demasiado estricto para preguntas cortas cotidianas (ej. "mi color favorito" vs el mensaje
  original con el dato dio 0.59 de similitud y se descartaba). Ajustar si hay demasiado ruido/pocos recuerdos.

## Fase 3 — Vault de Obsidian como RAG separado ✅ COMPLETADA
- [x] Script/flujo de ingesta: lee `.md` (copia local en `C:\ObsidianVault`, sincronizada desde
      Google Drive) → chunking → embeddings (Voyage AI) → `vault_embeddings`. Workflow separado
      "Asistente IA - Ingesta Vault", corrida manual probada y confirmada (7 notas, 8 chunks).
- [x] Conectar `buscar_vault()` al workflow del bot — nodo "Buscar en vault" reutiliza el embedding
      del mensaje ya generado para memoria (sin llamada extra a Voyage), y "Consolidar memoria1"
      inyecta el resultado en el prompt de Claude junto con la memoria episódica.
- [x] **Criterio de éxito cumplido:** se probó pidiendo la plantilla de sanción y el bot respondió
      con el contenido real y completo del archivo `Plantilla - Sanción.md` (frontmatter, secciones,
      instrucciones de uso), no una respuesta genérica inventada.
- [x] Control incremental vía `vault_ingesta_control` — nodo "Obtener control ingesta" (GET, header
      `Accept-Profile` no `Content-Profile` porque es lectura) trae los hashes guardados, y "Trocear
      archivos" salta los archivos cuyo hash no cambió. Probado: primera corrida reprocesó todo
      (7 archivos, hashes viejos corruptos de una prueba anterior), segunda corrida detectó 0 cambios
      y el resto del flujo no se ejecutó, sin error.
- [x] Trigger de ingesta: se agregó **Schedule Trigger** (diario, medianoche) en paralelo al
      disparador manual, ambos alimentando los mismos nodos de inicio ("Leer archivos del vault"
      y "Obtener control ingesta") — la ingesta ahora corre sola todos los días además de poder
      forzarse manualmente.
- [x] Eficiencia: "Buscar en vault" y "Buscar memoria relevante1" corren en paralelo (ambos
      alimentados directo por el embedding del mensaje), unidos con un nodo **Merge** ("Unir",
      modo Append) antes de "Consolidar memoria1" — sin esto, conectar 2 ramas directo al mismo
      nodo causaba una condición de carrera ("Node X hasn't been executed") porque n8n no espera
      a ambas ramas sin un Merge explícito.

## Fase 4 — Agente con herramientas (Agentic RAG)
- [ ] Configurar nodo "AI Agent" / "Tools Agent" en n8n
- [ ] El modelo decide dinámicamente qué fuente consultar (memoria / vault / Gmail / Calendar)
- [ ] Reranking: reordenar top-K resultados por relevancia real antes de usarlos en el prompt
- [ ] Logging de cada decisión en `herramientas_ejecutadas` (auditoría completa)
- **Criterio de éxito:** el agente elige la herramienta correcta sin que se le indique explícitamente

## Fase 5 — Acciones externas (Gmail y Calendar)
- [ ] Conectar Gmail como herramienta (leer / redactar / enviar con confirmación)
- [ ] Conectar Calendar como herramienta (crear / consultar eventos)
- [ ] Capa de confirmación explícita antes de acciones irreversibles (enviar correo, crear evento)
- **Criterio de éxito:** "agéndame reunión mañana 3pm" crea el evento real sin errores

## Fase 6 — Voz (entrada y salida) ✅ COMPLETADA
- [x] Transcripción de notas de voz de Telegram (Whisper de OpenAI) — nodo "If" detecta si el
      mensaje trae `message.voice`, descarga el audio ("Descargar audio", Telegram File),
      lo transcribe ("Transcribir audio", multipart/form-data a `/v1/audio/transcriptions`),
      y converge con la rama de texto normal en un nodo "Resolver mensaje" antes de seguir el
      flujo normal (memoria + vault + Claude).
- [x] Síntesis de voz de respuesta (ElevenLabs) — nodo "If1" al final del flujo revisa si el
      mensaje original fue de voz; si sí, "Generar voz respuesta" llama a
      `/v1/text-to-speech/{voice_id}` y "Responder en voz" lo manda como audio por Telegram;
      si no, sigue respondiendo en texto normal como siempre.
- **Nota de la voz usada:** las voces de la "Voice Library" de ElevenLabs (compartidas/community,
  aunque estén guardadas en "Mis Voces") requieren plan pago para usarse vía API en cuentas Free
  — da error 402 "paid_plan_required". La solución gratuita: crear una voz propia con
  **Voice Design** (generador de IA incluido en el plan Free), esa sí es 100% tuya y funciona
  por API sin costo. Voice ID en uso: `SnNgZ8H6DxoaWB9JYGeK` (voz femenina, acento paisa).
- [ ] Feature flag `voz_activada` en tabla `config` — no se implementó como toggle en `config`;
      en su lugar, la salida en voz se activa automáticamente solo si el mensaje entrante fue
      de voz (responde en el mismo formato que preguntaste). Suficiente para el caso de uso real,
      se puede añadir el flag explícito después si hace falta forzar un modo u otro.
- **Criterio de éxito cumplido:** conversación completa por notas de voz, sin escribir — probado
  end-to-end (nota de voz → transcripción → memoria/vault → Claude → síntesis → respuesta en audio).
- **Limitación de plataforma (no es un bug):** los bots de Telegram no pueden hacer/recibir
  llamadas de voz en tiempo real (limitación de la Bot API de Telegram, no de este proyecto) —
  el intercambio de notas de voz es la experiencia más cercana posible a una "llamada".
- **Nota de depuración (dejar constancia):** el bug más difícil de hoy fue que el nodo
  "ObtenerSesion" tenía pegado por error el cuerpo JSON de otro nodo ("GenerarEmbeddingMensaje")
  — un despiste de copiar/pegar, no un problema de n8n. Si un nodo falla con un error que no
  tiene sentido para lo que ese nodo debería hacer, revisar primero si su contenido realmente
  corresponde a ese nodo antes de asumir un bug de la plataforma.

## Fase 7 — Proactividad
- [ ] `pg_cron` o cron de n8n: resumen diario 7am (Calendar + Gmail) sin que se le pida
- [ ] Alertas ante correos marcados como urgentes
- [ ] Feature flag `proactividad_activada` en `config`
- **Criterio de éxito:** recibir el resumen matutino sin interacción previa

---

## Principios de crecimiento (aplican a todas las fases)
1. **Ningún cambio de schema sin migración versionada** — todo pasa por `supabase/migrations`
2. **Ningún cambio a producción sin tests pgTAP en verde** — el CI bloquea el merge si fallan
3. **Separación de responsabilidades** — memoria episódica ≠ conocimiento del vault ≠ datos de negocio (ALQUILER, MORAL Y DISCIPLINA)
4. **Auditoría total** — toda acción del agente queda registrada en `herramientas_ejecutadas`
5. **Feature flags antes que hardcode** — cualquier módulo nuevo (voz, proactividad) se activa vía `config`, no editando código
