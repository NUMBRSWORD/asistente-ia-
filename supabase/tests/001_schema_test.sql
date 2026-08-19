-- Tests automatizados del esquema "asistente" usando pgTAP
-- Se ejecutan en CI vía: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

-- 1. El esquema existe
select has_schema('asistente', 'El esquema asistente debe existir');

-- 2. Las tablas principales existen
select has_table('asistente', 'sesiones', 'Tabla sesiones debe existir');
select has_table('asistente', 'memoria_episodica', 'Tabla memoria_episodica debe existir');
select has_table('asistente', 'vault_embeddings', 'Tabla vault_embeddings debe existir');
select has_table('asistente', 'herramientas_ejecutadas', 'Tabla herramientas_ejecutadas debe existir');
select has_table('asistente', 'config', 'Tabla config debe existir');

-- 3. Columnas críticas existen con el tipo esperado
select has_column('asistente', 'memoria_episodica', 'embedding', 'memoria_episodica debe tener columna embedding');
select has_column('asistente', 'vault_embeddings', 'embedding', 'vault_embeddings debe tener columna embedding');

-- 4. RLS está activo en todas las tablas sensibles (defensa en profundidad)
select ok(
  (select relrowsecurity from pg_class where oid = 'asistente.memoria_episodica'::regclass),
  'RLS debe estar activo en memoria_episodica'
);
select ok(
  (select relrowsecurity from pg_class where oid = 'asistente.vault_embeddings'::regclass),
  'RLS debe estar activo en vault_embeddings'
);

-- 5. Las funciones RPC de búsqueda existen
select has_function('asistente', 'buscar_memoria', 'Función buscar_memoria debe existir');
select has_function('asistente', 'buscar_vault', 'Función buscar_vault debe existir');

-- 6. Constraint de rol válido en memoria_episodica
select throws_ok(
  $$ insert into asistente.memoria_episodica (rol, contenido) values ('rol_invalido', 'test') $$,
  '23514',
  null,
  'Debe rechazar un rol que no sea usuario/asistente/sistema'
);

-- 7. Unicidad de chunks del vault (ruta_archivo + chunk_index)
select col_is_unique('asistente', 'vault_embeddings', array['ruta_archivo','chunk_index'], 'Debe existir constraint unique en (ruta_archivo, chunk_index)');

-- 8. Config inicial sembrada correctamente
select results_eq(
  $$ select valor::text from asistente.config where clave = 'version_schema' $$,
  $$ values ('"1.0.0"') $$,
  'version_schema debe iniciar en 1.0.0'
);

select * from finish();
rollback;
