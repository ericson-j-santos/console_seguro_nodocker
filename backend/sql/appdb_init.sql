-- Inicialização mínima do banco `dbquery_app`
-- Cria tabela audit_logs e outras estruturas mínimas usadas pelos scripts de permissão.
CREATE SCHEMA IF NOT EXISTS public;

CREATE TABLE IF NOT EXISTS audit_logs (
  id serial PRIMARY KEY,
  created_at timestamptz NOT NULL DEFAULT now(),
  action text,
  payload jsonb
);

-- Exemplo de outra tabela de aplicação (opcional)
CREATE TABLE IF NOT EXISTS app_data (
  id serial PRIMARY KEY,
  value text
);
