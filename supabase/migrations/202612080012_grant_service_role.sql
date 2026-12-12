-- Migration 0012: Grant Full Schema, Table & Sequence Privileges to service_role
-- Fixes Edge Functions (create-khqr, verify-payment) using SUPABASE_SERVICE_ROLE_KEY
-- failing with 42501 permission denied on public tables.

grant usage on schema public to service_role;
grant all privileges on all tables in schema public to service_role;
grant all privileges on all sequences in schema public to service_role;
grant all privileges on all routines in schema public to service_role;

alter default privileges in schema public
  grant all privileges on tables to service_role;
alter default privileges in schema public
  grant all privileges on sequences to service_role;
