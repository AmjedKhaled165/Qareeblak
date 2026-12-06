-- ============================================================================
-- Qareeblak Least-Privilege PostgreSQL Runtime Role Setup
-- ============================================================================
-- Compatible with PostgreSQL 14+, Coolify Postgres, Azure PostgreSQL, and Neon.
--
-- Usage:
--   1. Connect as a superuser / database owner (migration role).
--   2. Replace <STRONG_RUNTIME_PASSWORD> with a cryptographically random secret
--      (e.g. `openssl rand -base64 36`) and <DB_NAME> / <MIGRATION_ROLE>.
--   3. Execute once after initial migrations have run.
--   4. Update the application runtime DATABASE_URL to use `qareeblak_app_user`
--      and set SKIP_RUNTIME_DDL=true and SKIP_MIGRATIONS=true in server env.
-- ============================================================================

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'qareeblak_app_user') THEN
        CREATE ROLE qareeblak_app_user WITH
            LOGIN
            NOSUPERUSER
            NOCREATEDB
            NOCREATEROLE
            NOREPLICATION
            NOINHERIT
            PASSWORD '<STRONG_RUNTIME_PASSWORD>';
    END IF;
END
$$;

-- Restrict schema creation from untrusted roles
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM qareeblak_app_user;

-- Allow connection and schema lookup ONLY (replace qareeblak with your DB name if different)
GRANT CONNECT ON DATABASE qareeblak TO qareeblak_app_user;
GRANT USAGE ON SCHEMA public TO qareeblak_app_user;

-- Grant data-plane DML ONLY on all existing tables (NO DROP, TRUNCATE, ALTER, REFERENCES, TRIGGER)
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM qareeblak_app_user;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO qareeblak_app_user;

-- Grant sequence usage ONLY for SERIAL / IDENTITY columns
REVOKE ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public FROM qareeblak_app_user;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO qareeblak_app_user;

-- Ensure future tables & sequences created by migrations automatically grant DML-only rights
-- (Run ALTER DEFAULT PRIVILEGES under the role that executes schema migrations)
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    REVOKE ALL ON TABLES FROM qareeblak_app_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO qareeblak_app_user;

ALTER DEFAULT PRIVILEGES IN SCHEMA public
    REVOKE ALL ON SEQUENCES FROM qareeblak_app_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT USAGE, SELECT ON SEQUENCES TO qareeblak_app_user;

-- Verification query (uncomment to inspect granted privileges):
-- SELECT grantee, table_name, privilege_type
-- FROM information_schema.role_table_grants
-- WHERE grantee = 'qareeblak_app_user'
-- ORDER BY table_name, privilege_type;
