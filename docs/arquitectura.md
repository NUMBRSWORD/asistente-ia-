# Arquitectura — Asistente IA Personal

## Vista general

```
Telegram (texto/voz)
        |
        v
   n8n (orquestador)
        |
        v
  API de Claude (razonamiento + tool use)
        |
   +----+-------------------+---------------------+
   |                        |                      |
Supabase asistente-ia   Google Drive (vault)   Gmail / Calendar
(memoria + auditoría)   (RAG conocimiento)      (acciones externas)
```

## Separación de datos (por qué 3 proyectos/dominios distintos)

| Proyecto Supabase     | Contiene                              | Propósito                         |
|------------------------|----------------------------------------|------------------------------------|
| `asistente-ia`          | memoria episódica, vault embeddings, logs | Infraestructura transversal del agente |
| `MORAL Y DISCIPLINA`    | casos disciplinarios, infracciones L1-L117 | Dominio de negocio (trabajo PNP) |
| (migrado) alquileres    | datos de alquiler                     | Dominio de negocio (finanzas personales) |

El agente puede consultar los proyectos de dominio como **herramientas adicionales**, sin que su memoria interna dependa de ellos ni viceversa.

## Esquema `asistente` (dentro del proyecto asistente-ia)

- **`sesiones`** — un registro por conversación activa (canal + chat_id)
- **`memoria_episodica`** — cada mensaje relevante con su embedding (1536 dim), marcado como `vigente` o no
- **`vault_embeddings`** — chunks del vault de Obsidian con embedding, únicos por (ruta_archivo, chunk_index)
- **`vault_ingesta_control`** — hash por archivo para ingesta incremental (no reprocesa lo que no cambió)
- **`herramientas_ejecutadas`** — auditoría de cada acción tomada por el agente
- **`config`** — feature flags (voz, proactividad, versión de schema)

## Por qué memoria episódica y vault están separados

Si se mezclan en la misma tabla/búsqueda, un hecho reciente de una conversación puede competir en ranking con conocimiento estático del vault, y ninguno de los dos se recupera con precisión. Mantenerlos separados (dos funciones RPC distintas: `buscar_memoria` y `buscar_vault`) permite que el agente decida a cuál consultar según la intención del mensaje — esto es lo que se conoce como **Agentic RAG**.

## Seguridad

- RLS activo en todas las tablas del esquema `asistente`
- Sin políticas para `anon`/`authenticated` → acceso bloqueado por defecto
- Solo la `service_role key` (usada exclusivamente por el backend en n8n) puede leer/escribir
- Ningún dato sensible sale del proyecto sin pasar por el flujo de n8n auditado

## CI/CD

- Cada cambio a `supabase/**` dispara el workflow `ci.yml`
- Se levanta un Postgres local (`supabase start`), se aplican migraciones, se corre la suite pgTAP
- Solo si los tests pasan, un push a `main` dispara el deploy real (`supabase db push`) al proyecto de producción
- `seguridad.yml` escanea cada commit en busca de credenciales filtradas (gitleaks)
