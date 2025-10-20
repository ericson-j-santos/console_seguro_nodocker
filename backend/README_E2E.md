# E2E (Playwright) — instruções locais e CI

Este documento descreve como preparar o ambiente local para executar os testes E2E (Playwright) incluídos em `backend/tests/e2e` e como rodar os testes unitários que validam a API.

Pré-requisitos

- Python 3.11+ e virtualenv (ou venv)
- PostgreSQL rodando localmente com o banco `dbquery_app` (ou adapte as URLs em `backend/.env`)
- Acesso ao usuário `postgres` para aplicar scripts SQL (ou execute os scripts com uma conta que tenha permissões equivalentes)

Preparar o ambiente (local)

1. Criar/ativar virtualenv e instalar dependências

```bash
cd backend
python -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
```

2. Instalar navegadores do Playwright (uma só vez)

```bash
# instala chromium, firefox e webkit por padrão; pode usar --with-deps se precisar de bibliotecas do sistema
python -m playwright install
```

3. Preparar o banco de dados (seed)

```bash
# aplicar schema/init se necessário
sudo -u postgres psql -d dbquery_app -f sql/appdb_init.sql

# semear dados de teste (opcional, recomendado)
cat sql/e2e_seed.sql | sudo -u postgres psql -d dbquery_app
```

4. Criar `backend/.env` com as variáveis (exemplo)

```
APP_DATABASE_URL=postgresql://app_user:password@localhost:5432/dbquery_app
READONLY_DATABASE_URL=postgresql://ro_user:password@localhost:5432/seguranca
ALLOWED_TABLES=public.audit_logs
MAX_ROWS=500
```

Executando localmente

1. Start do servidor (foreground)

```bash
cd backend
. .venv/bin/activate
# executa com PYTHONPATH=$PWD para que imports relativos funcionem
PYTHONPATH=$PWD uvicorn app.main:app --host 127.0.0.1 --port 8000
```

2. Em outro terminal (com venv ativo), rodar os testes

```bash
# testes unitários
pytest -q

# teste E2E (Playwright)
pytest -q tests/e2e/test_ui_e2e.py::test_ui_cursor_pagination -q
```

O que o E2E faz

- Abre a página estática `/static/ui.html` e usa a interface para executar uma consulta sobre `public.audit_logs`.
- Verifica que a resposta tem `rows` e, se houver `next_cursor`, clica em "Next" e valida a próxima página.

CI / integração contínua

- Execute `python -m playwright install` antes de executar os testes em CI.
- Garanta um serviço Postgres disponível e aplique os scripts SQL de inicialização e seed antes do job dos testes.
