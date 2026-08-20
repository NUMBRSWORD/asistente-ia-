-- Los esquemas personalizados (a diferencia de "public") no reciben permisos automaticos
-- para los roles de la API de Supabase. Hay que otorgarlos explicitamente.

grant usage on schema asistente to service_role, authenticator;

grant all on all tables in schema asistente to service_role;
grant all on all sequences in schema asistente to service_role;
grant execute on all functions in schema asistente to service_role;

alter default privileges in schema asistente grant all on tables to service_role;
alter default privileges in schema asistente grant all on sequences to service_role;
alter default privileges in schema asistente grant execute on functions to service_role;
