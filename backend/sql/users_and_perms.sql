
-- As permissões são aplicadas condicionalmente para que o mesmo arquivo possa
-- ser executado tanto no banco 'seguranca' (onde existe o schema seg)
-- quanto no banco 'dbquery_app' (onde existe a tabela audit_logs).

DO $$
BEGIN
	-- Se o schema 'seg' existir no banco atual, aplique as permissões para ro_user
	IF EXISTS (SELECT 1 FROM pg_namespace WHERE nspname = 'seg') THEN
		EXECUTE 'GRANT USAGE ON SCHEMA seg TO ro_user';
		EXECUTE 'GRANT SELECT ON ALL TABLES IN SCHEMA seg TO ro_user';
		EXECUTE 'ALTER DEFAULT PRIVILEGES IN SCHEMA seg GRANT SELECT ON TABLES TO ro_user';
	END IF;
END
$$;

-- Tentar conceder CONNECT ao app_user no banco dbquery_app de forma segura.
DO $$
BEGIN
	BEGIN
		EXECUTE 'GRANT CONNECT ON DATABASE dbquery_app TO app_user';
	EXCEPTION WHEN others THEN
		-- ignore failures (e.g., falta de privilégios)
		NULL;
	END;
END
$$;

-- Usar grants condicionais para a tabela audit_logs (presente em dbquery_app)
DO $$
BEGIN
	IF EXISTS (SELECT 1 FROM pg_class WHERE relname = 'audit_logs' AND relkind = 'r') THEN
		EXECUTE 'GRANT SELECT, INSERT ON audit_logs TO app_user';
	END IF;
END
$$;

-- Uso de esquema público para app_user (public existe em todos os bancos)
GRANT USAGE ON SCHEMA public TO app_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA seg GRANT SELECT ON TABLES TO ro_user;

GRANT CONNECT ON DATABASE dbquery_app TO app_user;
GRANT USAGE ON SCHEMA public TO app_user;
GRANT SELECT, INSERT ON audit_logs TO app_user;
