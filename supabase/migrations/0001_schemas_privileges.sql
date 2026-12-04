-- 0001_schemas_privileges.sql : private schema and restrictive default privileges
create schema if not exists private;

-- Private schema is strictly internal (never exposed to PostgREST or client roles)
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to service_role;

-- Public schema: keep usage for API roles, forbid DDL by public
revoke create on schema public from public;
grant usage on schema public to anon, authenticated, service_role;

-- Ensure extensions schema is reachable for schema-qualified extensions.crypt / gen_random_bytes
grant usage on schema extensions to postgres, anon, authenticated, service_role;

-- Default privileges: no implicit EXECUTE, SELECT, INSERT, UPDATE, DELETE for public/anon/authenticated
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
alter default privileges in schema public revoke all on tables from public, anon, authenticated;
alter default privileges in schema public revoke all on sequences from public, anon, authenticated;

alter default privileges in schema private revoke execute on functions from public, anon, authenticated;
alter default privileges in schema private revoke all on tables from public, anon, authenticated;
alter default privileges in schema private revoke all on sequences from public, anon, authenticated;
