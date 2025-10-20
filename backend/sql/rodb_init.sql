-- Inicialização mínima do banco `seguranca`
-- Cria schema e uma tabela de exemplo utilizada apenas para testes locais.
CREATE SCHEMA IF NOT EXISTS seg;

CREATE TABLE IF NOT EXISTS seg.example_table (
  id serial PRIMARY KEY,
  created_at timestamptz NOT NULL DEFAULT now(),
  data text
);

-- Coloque aqui outras definições de objetos que o projeto realmente usa.
