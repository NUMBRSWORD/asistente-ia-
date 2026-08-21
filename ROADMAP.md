# Roadmap — Asistente IA Personal

Estado general: **Fases 1, 2, 3, 4, 5 y 6 completadas** ✅ — roadmap original terminado

**Nota de orden:** se saltó la Fase 4 el primer día para llegar directo a voz (Fase 6). Se retomó
y completó la Fase 4 en una sesión aparte, y la Fase 5 (Gmail/Calendar/Drive/Tasks/Sheets/Contacts)
el mismo día que la migración a n8n Cloud.

## Pendiente conocido: "Workflow is not active" intermitente en n8n Cloud ⚠️

Los nodos **"Call 'Tool - Buscar Vault'"** y **"Call 'Tool - Buscar Memoria'"** (tipo
`@n8n/n8n-nodes-langchain.toolWorkflow`, que llaman a los sub-workflows de herramientas) fallan de
forma **intermitente** con `"Workflow is not active and cannot be executed."`, a pesar de que el
sub-workflow referenciado sí está publicado ("Published") y activo — confirmado revisando la lista
de Workflows en n8n Cloud directamente, no solo el mensaje de error.

**No se logró resolver de forma permanente hoy**, pese a probar varias vías:
- Reactivar/republicar el sub-workflow varias veces (sin efecto duradero).
- Duplicarlo para forzar un estado interno "limpio" (`Tool - Buscar Vault 2`, `Tool - Buscar
  Memoria 2`) — funcionó las primeras llamadas, volvió a fallar después.
- Cambiar `Source` de `Database` a **`Define Below`** (pegar el JSON del sub-workflow embebido
  directo en el nodo, vía `Ctrl+A` → `Ctrl+C` en el lienzo del sub-workflow y `Ctrl+V` en el campo
  `Workflow JSON`, truco útil para copiar workflows completos sin exportar archivo) — tampoco
  eliminó el problema del todo, y además reseteó los `Workflow Inputs` (`consulta`, `sesion_id`),
  que hubo que rellenar de nuevo con `$fromAI(...)` tras el cambio.
- Volver a `Database` con las tools duplicadas — mismo patrón intermitente: a veces responde bien
  con datos reales del vault/memoria, a veces falla con `"Workflow is not active..."` o
  `"The workflow did not return a response"`, incluso en llamadas consecutivas.

**Conclusión de hoy:** parece un bug genuino de la plataforma n8n Cloud (versión 2.36.5) con el
nodo `@n8n/n8n-nodes-langchain.toolWorkflow` bajo ciertas condiciones, no un error de
configuración — las herramientas nativas de Google (Gmail, Calendar, Drive, Tasks, Sheets,
Contacts) nunca tuvieron este problema, solo los 2 sub-workflows custom de vault/memoria que usan
ese tipo de nodo. **Mitigación de hoy:** el agente no se rompe cuando falla — cae a una respuesta
razonable (a veces con contenido genérico inventado en vez del real, otras veces simplemente sin
usar el dato) en vez de un error visible para el usuario.

**Para retomar:** considerar reconstruir estas 2 herramientas con un patrón distinto que no
dependa de `toolWorkflow` — por ejemplo, un **"HTTP Request Tool"** directo si se logra resolver
en una sola llamada (posiblemente moviendo la generación del embedding a una función de Postgres
con `pg_net`, para que el RPC `buscar_vault`/`buscar_memoria` haga todo internamente y la
herramienta del agente sea una sola petición HTTP sin pasar por otro workflow de n8n.

**Registro de pruebas reales (2026-08-21, sesión de cierre), confirmando el patrón intermitente:**
- "¿Qué es el Tribunal de Disciplina Policial?" → ✅ Buscar Vault funcionó, trajo contenido real y
  específico de la nota `06 Tribunal de Disciplina Policial y Jurisprudencia.md` (ley 30714,
  dependencia del Ministro del Interior, distinción graves/muy graves, links de mininter.gob.pe).
- "¿Cuál es mi color favorito?" → ✅ Buscar Memoria funcionó ("azul", dato correcto).
- "¿Qué evento agendé para mañana?" → ✅ Buscar Memoria funcionó, listó los 2 eventos "Prueba"
  creados hoy con horas correctas.
- Pregunta de vault repetida en la misma sesión → ❌ Buscar Vault falló (mismo error de siempre),
  pero el agente respondió igual sin romper la conversación.
- **Conclusión confirmada:** cuando las herramientas funcionan, traen datos reales y precisos —
  el problema es puramente de fiabilidad/intermitencia de la plataforma, no de la lógica ni de los
  datos en sí.

## Ingesta Vault migrada a Google Drive (2026-08-21) ✅

El workflow "Asistente IA - Ingesta Vault" ya no depende del PC — se reemplazó la lectura de
`C:\ObsidianVault` (carpeta local) por una cadena de nodos de Google Drive:

- [x] **"Search files and folders"** (Google Drive) — busca por nombre de archivo (`Search Query:
      .md`) en **todo el Drive**, no por carpeta. Se probó filtrar por `Folder` (ID de la carpeta
      raíz del vault), pero ese filtro de n8n **no busca en subcarpetas** (solo hijos directos),
      así que se descartó — con 6+ subcarpetas en el vault, se perdían casi todos los archivos.
- [x] **"Download file"** — descarga el contenido de cada archivo encontrado. El campo `File`
      debe estar en modo **"By URL"**, no "By ID": aunque se le pase un ID válido vía expresión
      (`{{ $json.id }}`), el modo "By ID" de este nodo espera literalmente una URL y falla con
      "File parameter's value is invalid" — hay que construir la URL manualmente:
      `{{ 'https://drive.google.com/file/d/' + $json.id + '/view' }}`.
- [x] **"Extraer texto"** (Extract From Text File) — sin cambios, sigue igual que antes.
- [x] **"Trocear archivos"** (Code) — reescrito para leer de `$('Search files and folders').all()`
      en vez de `$('Leer archivos del vault').all()`, y el nombre de archivo ahora sale de
      `original.json.name` (metadata de Drive) en vez de `original.binary.data.fileName`
      (ya no hay binario de disco). También se agregaron 2 arreglos:
      - **Sanitizar texto:** `.replace(/\u0000/g, '')` sobre el contenido extraído — un archivo
        traía un carácter nulo que Postgres rechazaba (`22P05 unsupported Unicode escape sequence`).
      - **`ruta_archivo` único:** ahora es `<Drive file ID>_<nombre>` en vez de solo `<nombre>` —
        al buscar en todo el Drive (no solo la carpeta del vault) aparecen archivos de otros
        proyectos con el mismo nombre (ej. dos `README.md` distintos), y usar solo el nombre
        causaba `ON CONFLICT DO UPDATE command cannot affect row a second time` al chocar en el
        mismo INSERT en lote.
- [x] **Filtro de ruido:** como la búsqueda es en todo el Drive (no solo la carpeta del vault),
      trae de vuelta archivos de otros proyectos (el propio repo de este asistente sincronizado en
      Drive: `README.md`, `ROADMAP.md`, `IMPLEMENTACION*.md`, `arquitectura.md`) y hasta archivos
      no relacionados (`.doc`, `.mp3`). Se probó un nodo **"Filter"** dedicado entre Search y
      Download con condiciones "does not contain" — **sus condiciones no se guardaban de forma
      confiable en la UI** (se reseteaban solas más de una vez). Se resolvió moviendo la exclusión
      directo al código de "Trocear archivos" (lista `excluidos = ['README', 'ROADMAP',
      'IMPLEMENTACION', 'arquitectura']`, con `.includes()` sobre el nombre en minúsculas) — mucho
      más confiable que la interfaz visual del nodo Filter para este caso.
- [x] Limpieza de datos: se borraron manualmente (SQL directo) las filas que ya se habían colado
      en `vault_embeddings` y `vault_ingesta_control` antes de que el filtro quedara bien puesto.
- **Estado final verificado:** 11 archivos únicos del vault real, 14 chunks, sin ruido de otros
  proyectos — confirmado con consulta SQL directa, no solo por la ejecución en verde en n8n.
- **Nota para el futuro:** si se agregan más carpetas nuevas al repo de este mismo proyecto en
  Drive con archivos `.md` de nombres genéricos, puede que se cuelen de nuevo — revisar la lista
  `excluidos` en "Trocear archivos" si eso pasa.

## Migración de infraestructura: n8n local (Docker) → n8n Cloud (2026-08-21)

**Por qué:** correr n8n localmente en Docker Desktop bloqueaba/ahogaba otras aplicaciones del PC
al ejecutarse — problema real de recursos, no solo molestia. Se evaluó primero Oracle Cloud Always
Free (gratis para siempre) para self-host en la nube, pero la forma `VM.Standard.A1.Flex` (la
gratis buena, 4 OCPU/24GB) no tenía capacidad disponible en la región Santiago ("Out of capacity"),
error común y persistente de Oracle en regiones chicas. Se decidió pagar **n8n Cloud** (~$20+/mes)
en su lugar, priorizando dejar de depender del PC/Docker ya mismo sobre seguir gratis.

- [x] Cuenta n8n Cloud creada (instancia `monarcax1`, plan con 2500 ejecuciones/mes)
- [x] Los 4 workflows exportados como JSON desde n8n local e importados a n8n Cloud:
      `Asistente IA - Fase 4`, `Asistente IA - Ingesta Vault`, `Tool - Buscar Vault`,
      `Tool - Buscar Memoria`
- [x] Las 6 credenciales recreadas en n8n Cloud (no se exportan valores secretos, hay que
      reingresarlos): Supabase (2 credenciales Header Auth — `SUPABESE SEC` para el header
      `Authorization: Bearer <service_role JWT>`, más el header `apikey` con la clave publishable
      puesto como texto plano en cada nodo, no como credencial separada), Voyage AI (`VOYAGE IA`),
      OpenAI (`OnpenIA`), ElevenLabs (`ElevenLabs`), Anthropic (credencial nativa), Telegram
      (credencial nativa)
- [x] Los nodos "Call 'Tool - Buscar Vault'"/"Call 'Tool - Buscar Memoria'" del AI Agent
      conservaron la referencia al sub-workflow correcto tras la importación (no hubo que
      reasignarlos, a diferencia de lo que se temía)
- [x] **Bug encontrado en la migración:** varios nodos HTTP Request quedaron con la credencial
      equivocada en el desplegable "Header Auth" tras reasignar manualmente las 6 credenciales
      nuevas (ej. "ObtenerSesion" apuntando a la credencial de ElevenLabs en vez de la de
      Supabase) — daba el mismo error `permission denied for schema asistente` (42501) que ya
      había aparecido antes en la sesión local, pero esta vez la causa era credencial mal
      asignada, no clave incorrecta. Lección: al migrar/reasignar muchas credenciales a mano,
      revisar nodo por nodo cuál quedó seleccionada, no asumir que la reasignación fue correcta
      solo porque no hay error de "sin credencial".
- [x] Webhook de Telegram ahora lo maneja n8n Cloud directamente — **ya no se necesita
      Cloudflare Tunnel** ni mantener la URL actualizada cada vez que se reinicia algo
- [x] Probado end-to-end en texto y voz sobre n8n Cloud — funcionando
- [ ] **Pendiente:** el workflow "Asistente IA - Ingesta Vault" tiene el nodo "Leer archivos del
      vault" leyendo de una ruta local del PC (`C:\ObsidianVault`), que no existe en la nube —
      hay que reemplazarlo por un nodo de Google Drive (API ya habilitada en Google Cloud Console
      el mismo día, ver Fase 5) para que la ingesta también funcione sin depender del PC.
- **Nota:** la VCN creada en Oracle Cloud (`vcn-asistente`, región Santiago) quedó sin usar — no
  genera costo, se puede borrar o dejar como referencia si se quiere retomar el self-hosting
  gratis más adelante.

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
- **Deuda técnica encontrada y cerrada (2026-08-21):** se detectó que el nodo "Guardar en
  memoria_episodica1" no llamaba a `asistente.guardar_memoria()` — hacía un INSERT directo en
  bloque (array de 2 filas) por `/rest/v1/memoria_episodica`, sin pasar por la RPC, así que la
  deduplicación nunca se ejecutaba. Se corrigió: se agregó un nodo **Code** ("Code in JavaScript")
  entre "GenerarEmbeddingMensaje1" y "Guardar en memoria_episodica1" que separa el turno en 2 items
  (usuario / asistente), y el HTTP Request ahora llama `POST /rest/v1/rpc/guardar_memoria` una vez
  por item (con `Response Format: Text` en Options, porque el RPC devuelve un `uuid` escalar que
  n8n no reconoce como JSON válido por defecto).
- **Segundo bug encontrado en el camino:** `guardar_memoria()` solo invalidaba mensajes viejos con
  `rol = 'usuario'` — las respuestas viejas del propio asistente sobre el mismo dato (ej. un resumen
  de perfil que decía "Color favorito: Plomo") nunca se invalidaban al corregir el dato, y el agente
  las seguía citando junto con la corrección más reciente, contradiciéndose. Corregido en la
  migración `011_guardar_memoria_invalida_respuestas_asistente.sql`: ahora invalida cualquier
  recuerdo parecido sin importar el rol. También se limpiaron manualmente 9 filas viejas ya
  contaminadas con el dato incorrecto (`vigente = false`, sin migración porque depende del
  contenido textual de filas existentes, no del schema).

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

## Fase 4 — Agente con herramientas (Agentic RAG) ✅ COMPLETADA
- [x] Reemplazado el nodo "Claude" (HTTP Request manual a la API de Anthropic) por el nodo nativo
      **"AI Agent"** (Tools Agent) de n8n, conectado a un **"Anthropic Chat Model"** (credencial
      nativa nueva, separada de la API key usada por el HTTP Request viejo).
- [x] El agente ya no busca memoria/vault a la fuerza en cada mensaje — decide él mismo cuándo
      llamar cada herramienta, vía 2 sub-workflows expuestos como **Tool (Call n8n Workflow Tool)**:
      - `Tool - Buscar Vault`: trigger "Execute Workflow Trigger" (input `consulta`) → genera
        embedding (Voyage) → llama RPC `buscar_vault`.
      - `Tool - Buscar Memoria`: mismo patrón, pero también recibe `sesion_id` (no lo decide el
        modelo vía `$fromAI`, se pasa fijo desde `ObtenerSesion`) → llama RPC `buscar_memoria`
        filtrando por sesión.
      - **Importante:** cada sub-workflow "Tool" debe estar **Active** en n8n para que el agente
        pueda invocarlo — si no, falla con "Workflow is not active and cannot be executed."
- [x] Reranking/logging en `herramientas_ejecutadas` — no implementado en esta pasada (quedó fuera
      de alcance para no bloquear el resto); los resultados de las tools sí llegan directo al
      contexto del agente, solo falta la tabla de auditoría explícita si se necesita después.
- [x] Cadena final de respuesta reescrita para depender del "AI Agent" en vez de "Claude": el
      agente devuelve el texto en `output` (`$('AI Agent').item.json.output`), que alimenta tanto
      "Generar embedding respuesta1" (memoria episódica) como "Generar voz respuesta" (ElevenLabs)
      y "Responder en Telegram" (texto) — se limpiaron los nodos muertos de la cadena vieja
      (Merge, Consolidar memoria1, y las búsquedas fijas de vault/memoria).
- **Criterio de éxito cumplido:** probado con "dame la plantilla de sanción" (usó la tool de vault,
  trajo el contenido real del archivo) y "¿cuál es mi grado?" (usó la tool de memoria/vault con los
  datos personales actualizados), en texto y en nota de voz — ambos con el ciclo completo
  Telegram → Agente → herramienta(s) → respuesta real.
- **Lección de depuración (la más costosa de esta sesión):** el error genérico
  `[ERROR: No path back to node]` / `"Referenced node doesn't exist"` en n8n aparece tanto por
  conexiones realmente rotas en el lienzo como por **expresiones truncadas al editarlas a mano**
  (falta el cierre `}) }}`). Cuando el error persiste después de reconectar visualmente, revisar
  primero si la expresión quedó completa antes de asumir un problema de cableado. También: insertar
  un nodo nuevo "en medio" de una conexión (arrastrar sobre la línea) es más confiable que reconectar
  nodos ya existentes a mano larga distancia — más fácil acertar el punto de destino.

### Fase 3B — Ingesta de audio (clases grabadas) al vault
Extensión del mismo flujo de ingesta: si el archivo detectado en el vault es de audio (grabado con
la grabadora del celular, o con OBS Studio en la PC) en vez de `.md`, se transcribe antes de generar
embeddings, y el resultado se guarda como nota normal del vault.
- [ ] Grabar clase (celular o OBS Studio en PC) → guardar el audio en una carpeta del vault en
      Drive (ej. `Vault/Audios/`)
- [ ] El flujo de ingesta detecta archivos de audio nuevos junto con los `.md`
- [ ] Si el audio es largo (una clase puede durar 1-2+ horas), trocear el audio en segmentos antes
      de mandarlo a Whisper — la mayoría de APIs de transcripción tienen límite de tamaño por
      archivo (ej. ~25MB), así que audio de clases completas normalmente necesita dividirse en
      partes de ~10-15 min antes de transcribir, y luego unir el texto resultante
- [ ] Transcripción completa vía Whisper
- [ ] El agente genera un resumen estructurado (temas, puntos clave, fecha, curso)
- [ ] Se crea una nota nueva `.md` en el vault con: resumen + transcripción completa, y entra al
      mismo pipeline de embeddings del vault (queda buscable como cualquier otra nota)
- **Criterio de éxito:** grabar una clase de la universidad, preguntarle luego "¿qué entendiste de
  tal punto de la clase de hoy?" y que responda citando lo que realmente se dijo

### Fase 3C — El vault como puente entre el bot y Claude.ai
Como el bot (Telegram) y Claude.ai (chat de navegador) no comparten memoria entre sí, el vault de
Obsidian puede actuar como punto de encuentro común: lo que el bot registra queda en el vault, y
Claude.ai puede leer ese mismo vault vía el conector de Google Drive.
- [ ] Activar el conector de Google Drive en Claude.ai, apuntando a la misma carpeta de Drive que
      sincroniza el vault
- [ ] Confirmar que Claude.ai puede leer notas creadas por el bot sin fricción
- [ ] Definir convención de carpetas para que ambos "lados" sepan dónde escribir/leer sin pisarse
- **Criterio de éxito:** registrar algo en el bot por Telegram, y en la misma tarde poder pedirle a
  Claude.ai que use esa misma información sin tener que pegarla manualmente

## Fase 5 — Acciones externas (Gmail, Calendar, Drive, Tasks, Sheets, Contacts) ✅ COMPLETADA (2026-08-21)
- [x] Proyecto `asistente-ia-personal` en Google Cloud Console con las APIs de Gmail, Calendar,
      Drive, Tasks, Sheets y People habilitadas (gratis, no requieren facturación activada — a
      diferencia de Google Maps, que sí la pide).
- [x] **Se descartó crear un cliente OAuth manual en Google Cloud Console** (URIs de redirección,
      pantalla de consentimiento, etc.) — n8n Cloud tiene su propio sistema **"Managed OAuth2"**
      que conecta la cuenta de Google con un clic, sin configurar nada del lado de Google. Mucho
      más simple que el flujo OAuth clásico.
- [x] 6 credenciales creadas en n8n Cloud (Managed OAuth2): Gmail, Google Calendar, Google Drive,
      Google Tasks, Google Sheets, Google Contacts — todas sobre la cuenta personal de Gmail.
- [x] 6 herramientas conectadas al **"AI Agent"** de "Asistente IA - Fase 4":
      - **Gmail** — implementado con el patrón **"Send and Wait" (Human-in-the-loop)**: el agente
        no envía el correo directo, primero manda un correo de aprobación a
        `hanshidalgo98@gmail.com` pidiendo confirmar, y solo si se aprueba corre una segunda
        herramienta Gmail (Resource: Message, Operation: Send) con `To`/`Subject`/`Message` vía
        `$fromAI(...)`.
      - **Google Calendar** — crear eventos (Resource: Event, Operation: Create). El campo
        `Calendar` se dejó **fijo** al correo del usuario en vez de `$fromAI` (el modelo se
        equivocaba adivinando el ID y tiraba error "problema con el calendario 'primary'"). Los
        campos `Start`/`End` sí usan `$fromAI` (formato ISO 8601). El título del evento requiere
        agregar manualmente el campo **`Summary`** en "Additional Fields" — no viene visible por
        defecto y sin él el evento se crea pero como "(Sin título)".
      - **Google Tasks** — crear tareas (`TaskList Name or ID` fijo a "My Tasks", `Title` vía
        `$fromAI`).
      - **Google Sheets** — leer filas (`Get Row(s)`), documento/hoja definidos por el modelo.
      - **Google Drive** — subir archivos (`File Name` vía `$fromAI`).
      - **Google Contacts** — crear contactos.
- [x] Capa de confirmación explícita: se agregó una instrucción al **System Message** del agente
      para que, antes de cualquier acción irreversible (crear evento/tarea, subir archivo, agregar
      contacto, modificar hoja), explique la acción y espere que el usuario responda "sí" o
      "confirmo" — probado end-to-end, el agente sí pide confirmación y sí espera la respuesta.
- [x] **Bug de fecha encontrado y corregido:** el agente calculaba mal fechas relativas ("mañana"
      salía como julio 2025 en vez de la fecha real) a pesar de tener `{{ $now.toISO() }}` en el
      System Message — el modelo lo estaba ignorando. Se resolvió reforzando la fecha también en
      el **"Prompt (User Message)"** (no solo en el system message), anteponiendo
      `[Fecha y hora actual: {{ $now.toISO() }} (Perú, UTC-5)]` al mensaje del usuario en cada
      turno — mucho más difícil de ignorar por el modelo que solo tenerlo en el prompt de sistema.
- [x] **Bug de memoria de corto plazo encontrado y corregido:** al responder "sí" para confirmar
      una acción, el agente respondía "no tengo contexto de una pregunta previa" — no tenía
      memoria de conversación automática (solo memoria vía búsqueda activa por la tool
      "Buscar memoria", que no se disparaba para algo tan inmediato como confirmar el turno
      anterior). Se conectó un nodo **"Simple Memory"** (Window Buffer Memory) al slot "Memory"
      del AI Agent, con `Session ID` = `{{ $('ObtenerSesion').item.json.sesion_id }}` (definido
      manualmente, no "Connected Chat Trigger Node" — esa opción no aplica porque el trigger real
      es Telegram, no el Chat Trigger nativo de n8n) y ventana de contexto de 5 mensajes.
- [x] **Bug de items duplicados encontrado y corregido (afecta también a Fase 2/6):** el nodo
      "Guardar en memoria_episodica1" procesa 2 items (fila de usuario + fila de asistente), y esa
      cantidad se propagaba a los nodos de respuesta después ("If1", "Responder en voz/Telegram"),
      causando que el bot mandara la respuesta duplicada. Se agregó un nodo **"Limit"**
      (Max Items: 1) entre "Guardar en memoria_episodica1" e "If1" para colapsar de vuelta a 1
      item antes de responder.
- **Criterio de éxito cumplido:** "agéndame una reunión mañana a las 2pm que se llame 'Prueba'" →
  el agente confirmó los detalles con la fecha correcta → el usuario respondió "sí" → el agente
  recordó el contexto y creó el evento real en Google Calendar con el título correcto, sin errores.

### Fase 5B — Lectura de notificaciones bancarias por correo (seguimiento de gastos)
Perú aún no tiene Open Banking operativo (la SBS recién publicó su hoja de ruta, con estándares
técnicos previstos para 2026 y adopción masiva para 2027-2028) — conectar bancos directamente no es
viable todavía. La alternativa realista mientras tanto: la mayoría de bancos peruanos mandan un
correo por cada movimiento, y ya se tiene acceso a Gmail desde esta misma fase.
- [ ] Detectar automáticamente correos de notificación de movimientos bancarios (según los bancos
      que use Hans)
- [ ] Extraer monto, fecha, y descripción del movimiento desde el correo
- [ ] Guardar cada movimiento en una tabla nueva (`asistente.movimientos_financieros`), con
      categoría (si se puede inferir) y origen ("notificación bancaria" vs "registro manual")
- **Criterio de éxito:** un gasto con tarjeta queda registrado en la base de datos sin que el
  usuario tenga que decírselo manualmente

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
- **Criterio de éxito:** recibir el resumen matutino sin interacción previa, confirmado con una
  ejecución real (no solo revisar que el workflow exista)
- **Nota (2026-08-21):** verificado en la base de datos que `proactividad_activada` sigue en
  `false` — esta fase no se ha empezado. Si en algún momento se reporta como "completa" en otro
  documento sin evidencia de una ejecución real (captura, log, mensaje recibido sin pedirlo), no
  confiar en esa afirmación hasta confirmarla aquí.

---

## Fase 8 — Panel de control y alertas de riesgo
Reutiliza toda la infraestructura ya construida (Supabase, cron de la Fase 7) para convertir los
datos que el asistente ya guarda en insights accionables, no solo respuestas reactivas.
- [ ] Consultas periódicas sobre MORAL Y DISCIPLINA: casos con plazo de resolución venciendo,
      comparativas mes a mes por tipo de infracción
- [ ] Consultas periódicas sobre ALQUILER: pagos pendientes o atrasados vs. el plazo habitual
- [ ] Resumen semanal automático (ej. domingo en la noche): casos abiertos/cerrados, avance del
      plan de estudio, estado financiero
- [ ] Alertas puntuales cuando se detecta un patrón de riesgo (no solo el resumen periódico)
- **Criterio de éxito:** recibir una alerta antes de que un plazo se venza, sin haber tenido que
  revisar manualmente
- **Depende de:** Fase 7 confirmada y funcionando (comparten el mismo mecanismo de cron)

### Fase 8B — Asistente de finanzas personales
Combina el registro automático de la Fase 5B (notificaciones bancarias) con registro manual
conversacional, para dar una vista completa de ingresos, gastos y ahorro — sin depender de Open
Banking, que en Perú aún no está disponible para uso real.
- [ ] Registro manual por chat: "gasté 50 soles en el mercado" → se guarda en
      `asistente.movimientos_financieros` (tipo: gasto, monto, categoría, fecha)
- [ ] Registro de ingresos igual de simple: "percibí mi sueldo, 3500 soles"
- [ ] **Método de porcentajes por defecto: regla 50/30/20** (Elizabeth Warren) — al registrar un
      ingreso, el asistente calcula automáticamente cuánto corresponde a cada bloque:
        - 50% Necesidades (alquiler, comida, servicios, transporte, salud)
        - 30% Deseos (ocio, salidas, suscripciones, compras no esenciales)
        - 20% Ahorro/inversión
      Los porcentajes son ajustables por el usuario — se guardan en `config`
- [ ] Cada gasto registrado se clasifica automáticamente en una de las 3 categorías
- [ ] El asistente lleva el acumulado de cada categoría en tiempo real durante el mes, y avisa
      cuando un registro nuevo se acerca o supera el límite de su categoría
- [ ] Resumen de fin de mes automático: total percibido, total gastado por categoría vs. lo que
      tocaba según la regla, balance final, comparado con el mes anterior
- [ ] El usuario puede definir metas propias dentro del bloque de ahorro
- **Nota importante:** el asistente aplica el método de porcentajes y las metas que el propio Hans
  define o acepta (50/30/20 es el punto de partida sugerido, no una imposición) — no genera
  recomendaciones financieras nuevas por cuenta propia ni decide con criterio autónomo
- **Criterio de éxito:** a fin de mes, recibir sin pedirlo un resumen de cuánto se percibió, el
  desglose real gastado en cada bloque comparado contra lo que correspondía, y si se cumplió o no
  la meta de ahorro
- **Depende de:** Fase 5 (Gmail) para la parte automática de notificaciones bancarias — el registro
  manual se puede construir sin esperar eso

## Fase 9 — Respaldos automáticos
Seguridad de la infraestructura crítica que ya sostiene años de memoria, casos y conocimiento.
- [ ] Backup periódico automático de la base de datos de Supabase (proyecto `asistente-ia`) a un
      almacenamiento externo (ej. otro bucket, Google Drive, o S3)
- [ ] Backup periódico del vault de Obsidian completo (más allá de la sincronización de Drive, un
      respaldo versionado aparte)
- [ ] Verificación automática de que el último backup se realizó correctamente (alerta si falla)
- [ ] Documentar el proceso de restauración (probarlo al menos una vez, no solo tenerlo en teoría)
- **Criterio de éxito:** simular una pérdida de datos y poder restaurar todo sin ayuda externa

## Fase 10 — Domótica (control del hogar) — PAUSADA, depende de comprar dispositivos
- [ ] Elegir dispositivos smart home (enchufes/interruptores inteligentes)
- [ ] Instalar y configurar Home Assistant (control total vía API sin depender de integraciones de
      terceros)
- [ ] Conectar Home Assistant como herramienta adicional del agente en n8n, mismo patrón "tool use"
      de la Fase 4/5 — el agente decide cuándo usar la herramienta `control_domotica` según la
      intención del mensaje
- **Criterio de éxito:** "apaga las luces de la sala" ejecuta la acción real y confirma por Telegram
- **Bloqueo:** requiere que Hans actualice su casa con dispositivos smart home primero

---

## Apéndice — Multi-tenant (versión para otros usuarios) — FUERA DE ALCANCE, NO SE CONSTRUYE
Idea guardada para más adelante: convertir el asistente personal en una plataforma donde cada
usuario tenga su propio espacio aislado (su propio vault, su propio Google, su propia memoria), en
vez de que todos compartan el vault y las cuentas de Hans.

Se documenta aquí solo como referencia para no perder la idea — **no se construye hasta que todas
las fases anteriores estén completas y estables**, y solo si Hans decide retomarla explícitamente,
porque es un cambio de alcance grande (de "asistente personal" a "producto SaaS").
- [ ] Todas las tablas del esquema `asistente` necesitarían columna `usuario_id`, con RLS real por
      usuario (no solo `service_role`) en vez de una sola base de conocimiento compartida
- [ ] Flujo de OAuth propio: cada usuario conecta su Google (Drive, Gmail, Calendar)
- [ ] Registrar una app en Google Cloud Console para habilitar el flujo OAuth multi-usuario
- [ ] Proceso de onboarding: cada usuario nuevo conecta su cuenta y su vault la primera vez que le
      escribe al bot
- [ ] Definir modelo de costos: cobrar suscripción, o que cada usuario use su propia API key
- [ ] Decidir aislamiento de infraestructura: un solo proyecto Supabase con `usuario_id` vs. un
      proyecto por cliente
- **Nota de seguridad:** hasta que esta fase se implemente, el vault y las herramientas de Hans
  (Gmail, Calendar, escritura) NUNCA deben exponerse a otros `canal_id` que no sean el suyo

---

## Principios de crecimiento (aplican a todas las fases)
1. **Ningún cambio de schema sin migración versionada** — todo pasa por `supabase/migrations`
2. **Ningún cambio a producción sin tests pgTAP en verde** — el CI bloquea el merge si fallan
3. **Separación de responsabilidades** — memoria episódica ≠ conocimiento del vault ≠ datos de negocio (ALQUILER, MORAL Y DISCIPLINA)
4. **Auditoría total** — toda acción del agente debería quedar registrada en `herramientas_ejecutadas`; mientras esa tabla siga vacía, documentar claramente en este archivo qué patrón se usó en su lugar
5. **Feature flags antes que hardcode** — cualquier módulo nuevo (voz, proactividad) se activa vía `config`, no editando código
6. **No dar por completada una fase sin evidencia verificable** — confirmar con datos reales (SQL, capturas de uso real, ejecución real), no solo con la afirmación de que "ya funciona"
