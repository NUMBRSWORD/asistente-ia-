# Asistente IA Personal

Asistente conversacional personal (tipo "Jarvis"), con memoria persistente, acceso a un
vault de Obsidian como base de conocimiento, y capacidad de ejecutar acciones en
Gmail/Calendar — orquestado con n8n y la API de Claude.

## Estructura del repo

```
asistente-ia/
├── supabase/
│   ├── migrations/     # Cambios de schema, versionados y ordenados cronológicamente
│   └── tests/          # Tests pgTAP — corren en cada PR antes de mergear
├── n8n/workflows/       # Exportes JSON de los flujos de n8n
├── docs/
│   └── arquitectura.md
├── .github/workflows/
│   ├── ci.yml           # Tests automatizados + deploy a producción
│   └── seguridad.yml    # Escaneo de secretos filtrados
├── scripts/
├── ROADMAP.md            # Plan de fases, de bot básico a asistente proactivo
└── .env.example
```

## Requisitos

- [Supabase CLI](https://supabase.com/docs/guides/cli)
- Cuenta de n8n (cloud o self-hosted)
- Bot de Telegram (creado vía @BotFather)
- API key de Claude (Anthropic)
- API key de servicio de embeddings

## Desarrollo local

```bash
supabase start        # levanta Postgres local con todas las extensiones
supabase db reset      # aplica todas las migraciones desde cero
supabase test db        # corre la suite completa de pgTAP
```

## Flujo de trabajo para cambios de schema

1. Crear una nueva migración: `supabase migration new nombre_del_cambio`
2. Escribir el SQL en `supabase/migrations/`
3. Si agrega una tabla/función nueva, agregar su test correspondiente en `supabase/tests/`
4. Abrir PR — el CI corre automáticamente los tests contra una base limpia
5. Al mergear a `main`, el deploy a producción se dispara solo si los tests pasaron

## Ver también

- [`ROADMAP.md`](./ROADMAP.md) — plan completo por fases
- [`docs/arquitectura.md`](./docs/arquitectura.md) — decisiones de diseño y por qué
