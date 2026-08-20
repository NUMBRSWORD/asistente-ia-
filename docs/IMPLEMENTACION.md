# Guía de implementación — Asistente Personal (Hans)

Este documento está pensado para entregarse a Claude Code (u otro desarrollador) como
especificación técnica de lo que existe y lo que falta construir. Sigue el mismo orden
de fases que `ROADMAP.md`, pero con detalle de implementación: SQL, nodos de n8n,
variables de entorno, y criterios de prueba.

---

## 0. Contexto del proyecto (leer primero)

- **Stack:** n8n (Docker local, Windows), Supabase (Postgres + pgvector), Telegram Bot API,
  Claude API (Anthropic), Google Drive para Escritorio (vault de Obsidian sincronizado
  localmente en `C:\ObsidianVault`, copiado desde Drive porque Docker no lee bien unidades
  de red virtuales).
- **Supabase — proyecto `asistente-ia`:** `project_id = cnigvngzaspdwxqpedes`, región
  `sa-east-1`. Esquema dedicado: `asistente` (no usar `public`).
- **Otros proyectos Supabase del usuario (NO tocar desde este asistente sin permiso
  explícito):** `MORAL Y DISCIPLINA` (casos disciplinarios PNP), y un proyecto de
  alquileres migrado a otra cuenta.
- **Repo:** `github.com/NUMBRSWORD/asistente-ia-`, con CI/CD en GitHub Actions
  (`SUPABASE_ACCESS_TOKEN` y `SUPABASE_PROJECT_REF` ya configurados como secrets).
- **Convención de migraciones:** todo cambio de schema va en `supabase/migrations/`,
  nombrado `NNN_descripcion.sql`, y se aplica con `Supabase:apply_migration` (o
  `supabase db push` desde CLI). Cada tabla/función nueva debe tener su test en
  `supabase/tests/` (pgTAP).
- **Seguridad:** RLS activo en todo el esquema `asistente`. Solo `service_role` (usado
  por n8n) tiene acceso — nunca exponer `anon`/`authenticated` sin diseño explícito.

## Estado actual (ya construido y en producción)

- ✅ Fase 0 — infraestructura, CI/CD, tests base
- ✅ Fase 1 — bot de Telegram responde vía Claude API
- ✅ Fase 2 — memoria episódica funcionando end-to-end. El nodo de n8n
  "Guardar en memoria_episodica" hace un **INSERT directo** (no hay función RPC
  intermedia — `asistente.guardar_memoria()` no existe, no confundir con
  `asistente.buscar_memoria()` que sí existe). No hay invalidación automática de
  recuerdos contradictorios todavía — es una mejora pendiente, no algo ya construido.
- ✅ Vault copiado localmente en `C:\ObsidianVault` (solución al problema de Docker +
  unidades de red de Google Drive — Google Drive en modo streaming crea archivos
  "placeholder" que WSL2/Docker no puede leer aunque Windows Explorer sí los vea)
- 🔧 Fase 3.1 (ingesta del vault) — **en progreso, no terminada.** Workflow separado ya
  armado con 10 nodos (lectura → extracción de texto → chunking → embeddings Voyage →
  guardar en `vault_embeddings` → actualizar `vault_ingesta_control`) y probado hasta
  generar embeddings correctamente, pero **el nodo de chunking todavía no extrae bien
  `ruta_archivo`** de los metadatos binarios (queda vacío), lo que causa colisión en el
  upsert (`ON CONFLICT DO UPDATE command cannot affect row a second time`) porque varios
  chunks terminan con `ruta_archivo=''` + `chunk_index=0`. Ver notas técnicas en 3.1 antes
  de seguir. Además, el workflow de ingesta quedó pegado en el mismo archivo que el
  workflow del bot — **separarlos** antes de seguir (un Telegram Trigger publicado bloquea
  el test-execution del resto del workflow).

## Tablas existentes en `asistente` (no recrear, solo extender si hace falta)

```
asistente.sesiones              -- canal, canal_id, activa, metadata
asistente.memoria_episodica     -- sesion_id, rol, contenido, embedding(1024), vigente
asistente.vault_embeddings      -- ruta_archivo, chunk_index, contenido_chunk, embedding(1024), hash
asistente.vault_ingesta_control -- ruta_archivo (PK), hash_archivo, ultima_ingesta
asistente.herramientas_ejecutadas -- auditoría de tool calls del agente
asistente.config                -- feature flags (clave/valor jsonb)
```

**Nota de dimensión:** el embedding es `vector(1024)`, no 1536 — se migró de OpenAI a
**Voyage AI (`voyage-4-lite`, `output_dimension: 1024`)**, recomendado por Anthropic
para RAG con Claude. Si se agrega otro proveedor de embeddings a futuro, la dimensión
debe calzar con esta o requiere otra migración (alterar columna + reconstruir índice
HNSW en ambas tablas + actualizar la firma de `buscar_memoria`/`buscar_vault`).

Funciones RPC existentes: `asistente.buscar_memoria()`, `asistente.buscar_vault()`,
`asistente.obtener_o_crear_sesion(p_canal, p_canal_id)` (idempotente, usada por el nodo
"Obtener o crear sesión" del bot), trigger `actualizar_ultimo_mensaje`. El umbral
(`min_similitud`) de ambas funciones de búsqueda es **0.4 por defecto** (se bajó de 0.7
porque era demasiado estricto para preguntas cortas cotidianas — un caso real dio 0.59
de similitud y se descartaba).

---

## FASE 3 — Vault de Obsidian como RAG

### 3.1 Workflow de ingesta (nuevo workflow en n8n, separado del bot)

**Estado: ya construido con HTTP Request + Code nodes (no con nodos nativos de Postgres/
Supabase), falta terminar de depurar.** Nodos actuales, en orden:

1. **Manual Trigger** (falta agregar Cron Trigger para corridas futuras — no construido aún)
2. **Read/Write Files From Disk** (`n8n-nodes-base.readWriteFile`, operación "read"),
   `fileSelector: /data/vault/**/*.md`. Requiere que el contenedor de n8n tenga:
   - La carpeta montada: `-v "C:\ObsidianVault:/data/vault:ro"`
   - La variable de entorno `N8N_RESTRICT_FILE_ACCESS_TO=/data/vault` (sin esto, n8n
     rechaza el acceso al filesystem con "Access to the file is not allowed", incluso
     con el volumen ya montado — es un permiso separado a nivel de n8n, no de Docker)
3. **Extract From File** (operación "text") — convierte el binario a texto plano
4. **Code node "Trocear archivos"** (`runOnceForAllItems`): calcula `ruta_archivo`,
   `titulo`, hash del archivo, y divide el texto en chunks de ~500 palabras.
   **Gotchas confirmadas:**
   - El módulo `crypto` de Node **está bloqueado** en el sandbox del Code node de n8n
     (`Module 'crypto' is disallowed`). Usar una función hash simple en JS puro (tipo
     djb2/FNV) en vez de `crypto.createHash`. No hace falta que sea criptográfico, solo
     sirve para detectar cambios de contenido.
   - La ruta y nombre del archivo **no** vienen en `item.json` — vienen en
     `item.binary.data.directory` (ej. `/data/vault/02 Indices`) y
     `item.binary.data.fileName` (ej. `Por Código de Infracción.md`), como dos campos
     separados que hay que concatenar.
   - **Pendiente de confirmar:** si el nodo "Extract From File" preserva o descarta el
     objeto `binary` original al agregar el texto — si lo descarta, hay que mover la
     extracción de `ruta_archivo`/`titulo` a un paso ANTES de "Extract From File".
5. **Code node "Empaquetar para embeddings"** (`runOnceForAllItems`): junta todos los
   chunks de todos los archivos en un solo item, para poder mandarlos en una sola
   llamada batch a Voyage (Voyage acepta un array de textos en `input`, no hace falta
   una llamada HTTP por chunk — importante para no pegarle al rate limit de 3 RPM del
   tier gratuito de Voyage sin método de pago)
6. **HTTP Request a Voyage** (`POST https://api.voyageai.com/v1/embeddings`, modelo
   `voyage-4-lite`, `output_dimension: 1024`, `input_type: "document"`)
7. **Code node "Combinar embeddings con chunks"**: empareja cada chunk con su embedding
   por índice, arma las filas listas para insertar (embedding formateado como string
   `'[0.1,0.2,...]'`, no como array JSON crudo — ver nota de formato abajo)
8. **HTTP Request "Guardar chunks en vault_embeddings"** — POST bulk (array completo en
   un solo request) a `/rest/v1/vault_embeddings?on_conflict=ruta_archivo,chunk_index`
   con headers `Prefer: resolution=merge-duplicates`. **Bug conocido, sin resolver:**
   si `ruta_archivo` sale vacío para más de un chunk con el mismo `chunk_index` (ver
   punto 4), Postgres tira `ON CONFLICT DO UPDATE command cannot affect row a second
   time` porque el mismo INSERT bulk intenta actualizar la misma fila dos veces. Esto
   se arregla solo si el punto 4 queda bien resuelto.
9. **Code node "Preparar control de ingesta"**: agrupa los chunks por archivo para armar
   una fila por archivo (no por chunk) para `vault_ingesta_control`
10. **HTTP Request "Actualizar control de ingesta"** — upsert a
    `/rest/v1/vault_ingesta_control?on_conflict=ruta_archivo`

**No construido todavía:**
- Comparar hash contra `vault_ingesta_control` ANTES de re-procesar (para que la
  ingesta incremental realmente salte archivos sin cambios — hoy siempre reprocesa todo)
- Borrar chunks huérfanos cuando un archivo se elimina o cambia de cantidad de chunks
- Cron Trigger para corridas automáticas periódicas

**Nota de formato de embeddings:** PostgREST/pgvector espera el embedding como un
**string** con formato `"[0.1,0.2,0.3]"` en el body JSON del insert/RPC, no como un
array JSON nativo (`[0.1,0.2,0.3]`) — si se manda como array, PostgREST no lo castea
correctamente al tipo `vector`. Construir con `'[' + embedding.join(',') + ']'`.

**Autenticación con Supabase — usar Header Auth, no el tipo de credencial nativo
"Supabase":** el tipo de credencial nativo de n8n (`supabaseApi`, usado vía
"Predefined Credential Type" en un nodo HTTP Request) no inyectó los headers
correctamente en pruebas reales y dio 403 "Prohibido". Lo que sí funciona: una
credencial genérica **Header Auth** con `Name: Authorization`, `Value: Bearer <key>`,
más el header `apikey` puesto fijo (no vía credencial) en cada nodo con la
**clave publicable** (`sb_publishable_...`, segura de hardcodear, no es secreta). Para
el valor de `Authorization`, usar la key **legacy** `service_role` (JWT largo, empieza
con `eyJ...`, en Supabase → Settings → API Keys → pestaña "Legacy anon, service_role
API keys") — las claves nuevas `sb_secret_...` no mapean correctamente al rol
`service_role` de Postgres a través de PostgREST en las pruebas hechas, y sin ese rol
las consultas fallan con `permission denied for schema asistente` aunque los GRANT a
nivel de base de datos estén bien.

**Permisos de schema necesarios (ya aplicados vía migración, no repetir):** los schemas
personalizados como `asistente` no heredan permisos automáticos como sí lo hace
`public` — hace falta `grant usage on schema asistente to service_role, authenticator`
más `grant`/`alter default privileges` sobre tablas, secuencias y funciones. Ver
migración `009_grants_service_role.sql`. También hay que agregar `asistente` a
"Exposed schemas" en Supabase Dashboard → Settings → Data API (si no, cualquier
llamada a este schema vía REST da error aunque los permisos de Postgres estén bien).

### 3.2 Conectar la búsqueda del vault al workflow principal del bot

**No construido todavía** — solo existe el flujo de ingesta (3.1), falta esta parte.
En el workflow existente del bot, antes del nodo de Claude, agregar:
1. Generar embedding del mensaje entrante del usuario con **Voyage AI** (`voyage-4-lite`,
   `output_dimension: 1024`, mismo proveedor que 3.1 — usar `input_type: "query"` aquí,
   a diferencia de `"document"` que se usa en la ingesta, para mejor retrieval asimétrico)
2. Llamar RPC `asistente.buscar_vault(query_embedding, match_count=8, min_similitud=0.4)`
   — el umbral por defecto ya es 0.4, no 0.65 (se bajó por la misma razón que
   `buscar_memoria`, ver sección de tablas arriba)
3. Si hay resultados, formatear como bloque de contexto e inyectarlo en el prompt de
   sistema/mensaje antes de mandarlo a Claude (ej. `"Contexto relevante del vault:\n{{resultados}}"`)
4. Si no hay resultados relevantes, no inyectar nada (evitar ruido en el prompt)

### 3.3 Prueba de aceptación

Pedir algo que solo se pueda responder bien con una nota específica del vault (ej. una
plantilla real de oficio) y confirmar que la respuesta usa el contenido real, no genérico.

---

## FASE 3B — Ingesta de audio (clases grabadas)

Extiende el workflow de 3.1: cuando el archivo detectado no es `.md` sino de audio
(`.mp3`, `.wav`, `.m4a`, `.mp4` extrayendo solo audio):

1. **Verificar tamaño del archivo.** Si supera el límite del proveedor de transcripción
   (ej. ~25MB en Whisper de OpenAI), trocear:
   - Nodo Code o `ffmpeg` (vía Execute Command en n8n, si está disponible en el contenedor)
     para cortar en segmentos de ~10-15 min
2. **Transcribir cada segmento** (HTTP Request a Whisper API)
3. **Unir las transcripciones** en orden, como un solo texto continuo
4. **Generar resumen estructurado** con Claude (temas, puntos clave, fecha, curso —
   pedir un prompt de sistema específico para esto, distinto al del bot conversacional)
5. **Crear nota nueva `.md`** en `C:\ObsidianVault/Audios-Transcritos/` con:
   `## Resumen` + resumen generado, `## Transcripción completa` + texto completo
6. Esa nota entra al flujo normal de ingesta de 3.1 en la siguiente corrida (o se puede
   forzar el chunking+embedding inmediatamente en el mismo workflow, sin esperar al cron)

**Decisión pendiente:** ¿el archivo de audio se sube manualmente a la carpeta de Drive
(sincroniza a `C:\ObsidianVault` solo, hay que copiar/actualizar la copia local — ver
Fase 3C), o se manda por Telegram al bot? Definir antes de construir.

---

## FASE 3C — Vault como puente entre el bot y Claude.ai

No requiere desarrollo de n8n. Pasos para el usuario (documentar en README, no automatizar):

1. En claude.ai, activar el conector de Google Drive (Settings → Connectors)
2. Apuntar al mismo Drive donde vive el vault original (antes de la copia a `C:\ObsidianVault`)
3. Confirmar que Claude.ai puede leer/buscar notas de esa carpeta vía `Google Drive:search_files`
   y `Google Drive:read_file_content`
4. Definir convención de subcarpetas para evitar colisión: `Vault/Casos/`, `Vault/Audios/`,
   `Vault/Plantillas/`, `Vault/Notas-Bot/` (lo que escribe el bot va aparte de lo que Hans
   escribe manualmente)

---

## FASE 4 — Agente con herramientas (Agentic RAG)

1. Reemplazar el nodo simple de Claude en el workflow del bot por un nodo **AI Agent /
   Tools Agent** de n8n
2. Definir las herramientas disponibles para el agente en esta fase:
   - `buscar_memoria` (ya existe como RPC)
   - `buscar_vault` (ya existe como RPC)
   - (Gmail/Calendar se agregan en Fase 5, no antes)
3. El system prompt del agente debe indicar explícitamente cuándo usar cada herramienta
   (ej. "usa buscar_vault cuando la pregunta requiera una plantilla, normativa o
   conocimiento específico del trabajo del usuario; usa buscar_memoria para recordar
   contexto de conversaciones pasadas")
4. **Reranking simple:** después de obtener resultados de `buscar_vault` (top 8), agregar
   un paso donde el propio Claude reordena/filtra a los 3-4 más relevantes antes de
   usarlos en el prompt final — evita ruido cuando la búsqueda semántica trae resultados
   tangenciales
5. **Logging obligatorio:** cada vez que el agente use una herramienta, insertar un
   registro en `asistente.herramientas_ejecutadas` (`herramienta`, `parametros`,
   `resultado`, `exito`, `duracion_ms`)

### Prueba de aceptación
Mandar una pregunta ambigua (podría resolverse con memoria o con vault) y confirmar en
`herramientas_ejecutadas` que el agente eligió la herramienta correcta sin que se le
dijera explícitamente cuál usar.

---

## FASE 5 — Gmail y Calendar

1. Conectar credenciales de Gmail y Google Calendar en n8n (OAuth2, cuenta personal de Hans)
2. Agregar como herramientas del agente (Fase 4):
   - `gmail_leer` — buscar/leer correos recientes o por criterio
   - `gmail_redactar` — genera el borrador, **requiere confirmación explícita del usuario
     antes de enviar** (no hay auto-envío sin aprobación)
   - `calendar_consultar` — ver eventos existentes
   - `calendar_crear` — crear evento, **requiere confirmación si hay conflicto de horario**
3. Todas las acciones de escritura (enviar correo, crear evento) deben loguearse en
   `herramientas_ejecutadas` con el resultado real (éxito/fracaso)

### Migración necesaria
Ninguna tabla nueva — reutiliza `herramientas_ejecutadas` ya existente.

---

## FASE 5B — Notificaciones bancarias por Gmail

**Migración nueva requerida:**

```sql
create table asistente.movimientos_financieros (
  id uuid primary key default gen_random_uuid(),
  tipo text not null check (tipo in ('ingreso','gasto')),
  monto numeric(12,2) not null,
  categoria text,                    -- 'necesidades' | 'deseos' | 'ahorro', o null si no clasificado aún
  descripcion text,
  origen text not null default 'manual' check (origen in ('manual','notificacion_bancaria')),
  fecha date not null default current_date,
  creado_en timestamptz not null default now()
);
create index idx_movimientos_fecha on asistente.movimientos_financieros (fecha desc);
create index idx_movimientos_tipo on asistente.movimientos_financieros (tipo);
```

Pasos de n8n:
1. Filtro en el nodo de lectura de Gmail (Fase 5) para detectar remitentes de bancos
   conocidos (BCP, Interbank, BBVA — ajustar según los bancos reales de Hans)
2. Extraer monto/fecha/descripción del cuerpo del correo (regex o Claude con prompt
   estructurado pidiendo JSON)
3. Insertar en `movimientos_financieros` con `origen = 'notificacion_bancaria'`

---

## FASE 6 — Voz

1. Transcripción de entrada: si el mensaje de Telegram es de tipo audio/voice, agregar
   un paso de transcripción (Whisper) antes de pasarlo al agente — mismo patrón que 3B
2. Síntesis de salida: nodo HTTP Request a ElevenLabs con el texto de respuesta de Claude,
   devuelve audio → nodo Telegram "Send Audio/Voice" en vez de "Send Text"
3. Controlar con feature flag:

```sql
update asistente.config set valor = 'true' where clave = 'voz_activada';
```

El workflow debe leer este flag antes de decidir si sintetiza voz o responde solo texto.

---

## FASE 7 — Proactividad

1. Nuevo workflow con **Cron Trigger** (ej. diario 7:00 AM)
2. Verifica `asistente.config` → `proactividad_activada = true` antes de ejecutar nada
3. Consulta Gmail (correos no leídos/urgentes) + Calendar (eventos del día) vía las
   herramientas ya construidas en Fase 5
4. Genera resumen con Claude, envía por Telegram al `canal_id` de Hans (hardcoded o
   desde una tabla de configuración — no se necesita lógica multi-usuario aquí)

---

## FASE 8 — Domótica

**Decisiones pendientes del usuario antes de construir:**
- Marca de dispositivos (enchufes/interruptores inteligentes)
- Home Assistant self-hosted (recomendado) vs. depender solo de Google Home

Pasos generales (ajustar según la decisión):
1. Instalar Home Assistant (contenedor Docker aparte, o en el mismo host que n8n)
2. Conectar los dispositivos físicos a Home Assistant
3. En n8n, agregar herramienta `control_domotica` que llama a la API REST de Home
   Assistant (`/api/services/light/turn_on`, etc.)
4. Agregar como herramienta del agente (Fase 4), con confirmación no necesaria para
   acciones reversibles simples (encender/apagar luces)

---

## FASE 9 — Multi-tenant (FUERA DE ALCANCE, solo referencia)

No implementar. Documentado en `ROADMAP.md` como idea futura. Si se retoma, requiere
rediseño de schema (`usuario_id` en todas las tablas), flujo OAuth propio, y modelo de
costos — es un proyecto aparte, no una extensión incremental de este.

---

## FASE 10 — Panel de control y alertas de riesgo

Reutiliza infraestructura de Fase 7 (cron). Nuevo workflow o extensión del resumen diario:
1. Consultas SQL periódicas contra el proyecto `MORAL Y DISCIPLINA` (plazos venciendo,
   comparativas por tipo de infracción) — **requiere credential de Supabase separada**
   apuntando a ese proyecto, no al de `asistente-ia`
2. Consultas periódicas contra el proyecto de alquileres (pagos atrasados)
3. Resumen semanal (cron distinto, ej. domingo 8pm) combinando ambos dominios +
   `movimientos_financieros` (Fase 10B)

---

## FASE 10B — Asistente de finanzas personales (regla 50/30/20)

**Migración adicional a la de 5B:**

```sql
insert into asistente.config (clave, valor) values
  ('regla_finanzas_necesidades_pct', '50'),
  ('regla_finanzas_deseos_pct', '30'),
  ('regla_finanzas_ahorro_pct', '20')
on conflict (clave) do nothing;
```

Lógica del workflow:
1. Al registrar un `ingreso`, calcular los 3 montos objetivo según los porcentajes en
   `config` y (opcionalmente) guardarlos como referencia del mes en una tabla o solo
   calcularlos on-the-fly al momento del resumen
2. Al registrar un `gasto` (manual o desde 5B), clasificar en `necesidades`/`deseos`/
   `ahorro` — por palabras clave simples primero (ej. "mercado", "alquiler" → necesidades;
   "cine", "restaurante" → deseos), con fallback a que Claude clasifique si no hay match
3. Antes de confirmar el registro, sumar los gastos del mes en esa categoría y avisar si
   se acerca o supera el límite proporcional de esa categoría
4. Resumen de fin de mes (parte del cron de Fase 10): total percibido, gasto real por
   categoría vs. lo que tocaba, balance, comparación con el mes anterior

---

## FASE 11 — Respaldos automáticos

1. Cron semanal (n8n) que ejecuta `pg_dump` contra el proyecto `asistente-ia` (vía
   conexión directa a Postgres, no la API REST) y sube el archivo a Google Drive o
   un bucket separado
2. Cron semanal (o diario) que copia `C:\ObsidianVault` completo a una ubicación de
   respaldo distinta (además de la sincronización normal de Drive)
3. Verificación: un nodo que confirme que el archivo de backup se creó y no está vacío/
   corrupto; si falla, notificar por Telegram
4. **Importante:** probar la restauración al menos una vez manualmente antes de confiar
   en el proceso — no dar por hecho que un backup nunca probado funciona

---

## Decisiones pendientes que Claude Code debe preguntar antes de construir cada fase

- ~~Proveedor de embeddings (Fase 3)~~ — **ya decidido:** Voyage AI (`voyage-4-lite`,
  1024 dim), no OpenAI. No volver a preguntar esto.
- **Proveedor de transcripción** (Fase 3B/6): Whisper de OpenAI vs. alternativas
- **Proveedor de voz de salida** (Fase 6): ElevenLabs vs. alternativas
- **Bancos específicos a monitorear** (Fase 5B): confirmar cuáles usa Hans
- **Hardware de domótica** (Fase 8): marca/modelo de enchufes/interruptores
- **Porcentajes de la regla financiera** (Fase 10B): confirmar si 50/30/20 estándar o
  un reparto ajustado (ej. 60/20/20)
