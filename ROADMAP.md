# Roadmap — Asistente IA Personal

Estado general: **Fase 0 completada** ✅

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

## Fase 1 — Bot básico funcional
- [ ] Crear bot en Telegram (@BotFather) y guardar token en secrets de n8n
- [ ] Flujo n8n: Telegram Trigger → nodo Claude (API) → responde texto
- [ ] Prompt de sistema base (personalidad, límites, tono)
- [ ] Test manual: enviar mensaje y recibir respuesta coherente
- **Criterio de éxito:** conversación de ida y vuelta funcionando end-to-end

## Fase 2 — Memoria episódica (RAG de conversaciones)
- [ ] Nodo n8n que genera embedding de cada mensaje (API de embeddings)
- [ ] Insertar en `asistente.memoria_episodica` (con `sesion_id`, `rol`, `embedding`)
- [ ] Antes de responder: llamar `buscar_memoria()` vía RPC y pasar resultados al prompt
- [ ] Test: verificar que el asistente recuerda algo mencionado 3 mensajes atrás
- **Criterio de éxito:** el asistente cita correctamente algo dicho en una sesión anterior

## Fase 3 — Vault de Obsidian como RAG separado
- [ ] Script/flujo de ingesta: lee `.md` desde Google Drive → chunking → embeddings → `vault_embeddings`
- [ ] Control incremental vía `vault_ingesta_control` (solo re-procesa archivos con hash distinto)
- [ ] Trigger de ingesta: manual al inicio, luego programado (cron diario o webhook de cambios en Drive)
- [ ] Antes de responder si detecta necesidad de conocimiento: `buscar_vault()` vía RPC
- **Criterio de éxito:** pedir "redáctame un oficio de la infracción L45" y que use la plantilla real del vault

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

## Fase 6 — Voz (entrada y salida)
- [ ] Transcripción de notas de voz de Telegram (Whisper)
- [ ] Síntesis de voz de respuesta (ElevenLabs u otro proveedor)
- [ ] Feature flag `voz_activada` en tabla `config` para activar/desactivar sin redeploy
- **Criterio de éxito:** conversación completa por notas de voz, sin escribir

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
