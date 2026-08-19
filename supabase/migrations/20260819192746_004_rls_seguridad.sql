alter table asistente.sesiones enable row level security;
alter table asistente.memoria_episodica enable row level security;
alter table asistente.herramientas_ejecutadas enable row level security;
alter table asistente.vault_embeddings enable row level security;
alter table asistente.vault_ingesta_control enable row level security;
alter table asistente.config enable row level security;

-- Sin políticas para 'anon' ni 'authenticated' => bloqueado por defecto.
-- Solo 'service_role' (la key que usará n8n en el backend) puede leer/escribir,
-- porque service_role SIEMPRE hace bypass de RLS en Supabase.
-- Esto evita que estas tablas queden expuestas si algún día se activa la API pública.
