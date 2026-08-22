# Cambios — 22 de agosto 2026 (sesión tarde)

## Workflow "Asistente IA - Ingesta Vault" (no versionado en git, solo referencia)

### Nuevo: Fase 3B — Ingesta de audio/video de clases grabadas
- Rama que detecta audio/video en una carpeta dedicada del vault, transcribe con Whisper,
  resume con Claude, y genera una nota `.md` con el resumen + transcripción completa
- **Pausada al final de la sesión** (desconectada del disparador) para no gastar tokens de IA
  innecesariamente, ya que el método `.vtt` cubre el caso de uso principal sin costo

### Nuevo: Fase 3C — Ingesta de PDFs (libros y códigos de derecho)
- Extracción de texto nativo para PDFs digitales (gratis)
- OCR con visión de Claude para PDFs escaneados (consume tokens, solo si hace falta)
- Búsqueda limitada a la carpeta `06 Codigos y Libros de Derecho` dentro del vault

### Nuevo: ingesta de subtítulos `.vtt` (método principal actual)
- Detecta archivos `.vtt` (captions descargados junto con el video, ej. de YouTube)
- Limpia el ruido de formato de auto-captions y los integra al mismo pipeline de embeddings
- Sin costo de IA — solo la llamada a Voyage para generar los embeddings

### Bugs encontrados y corregidos hoy
1. **Búsquedas de Drive sin acotar a una carpeta:** la búsqueda de PDFs y de audio escaneaba
   todo el Drive del usuario, mezclando documentos financieros personales (estados de cuenta,
   comprobantes de pago) con el vault de estudio/trabajo. Se crearon carpetas dedicadas dentro
   del vault real (`06 Codigos y Libros de Derecho`, `07 Clases Grabadas`) y se limitaron las
   búsquedas a ellas.
2. **`setNodeParameter` con ruta incorrecta (`/parameters/filter` en vez de `/filter`):** creó
   una estructura anidada duplicada que n8n ignora silenciosamente sin dar error. Causó que el
   filtro de carpeta nunca se aplicara realmente (bug #1 seguía activo a pesar del "fix"), y que
   las extensiones de video (`.mp4/.mkv/.mov`) agregadas para soporte de OBS nunca se activaran
   en el filtro real. Corregido usando la ruta relativa correcta a la raíz del nodo.
3. **`Preparar control de ingesta` fallaba si una rama no tenía nada que procesar:** en n8n, un
   nodo con 0 items de entrada puede quedar sin ejecutarse del todo, y referenciarlo con
   `$('nodo').all()` lanza un error en vez de devolver un arreglo vacío. Se envolvió cada
   referencia en un `try/catch` que devuelve `[]` si el nodo no corrió.
4. **Límite de tamaño de Whisper (25 MB):** un video de clase grabado en OBS pesaba 431 MB — muy
   por encima del límite. Resuelto adoptando `.vtt` como método principal (sin límite de tamaño).
5. **Cuota de Google Drive API excedida:** por disparar demasiadas ejecuciones de prueba
   seguidas durante la depuración. Se resolvió solo, esperando a que se reseteara.

## Estructura de carpetas nueva en Drive (dentro de "Moral y Disciplina - PNP Ventanilla")
- `06 Codigos y Libros de Derecho` — PDFs de códigos y libros de derecho
- `07 Clases Grabadas` — reservada para audio/video si se reactiva esa rama
- ` 08 Video de ley 30714` — carpeta creada por Hans para las clases del Diplomado (contiene
  los `.vtt` que sí se están procesando)

## Base de datos
- Sin migraciones SQL nuevas esta sesión (todo reutiliza tablas existentes:
  `vault_embeddings`, `vault_ingesta_control`)
