#!/usr/bin/env bash
set -euo pipefail

# setup_db.sh
# Cria bancos, usuários e aplica os scripts SQL do projeto.
# Uso (modo não-interativo):
#   PGHOST=localhost PGPORT=5432 RO_PASS=... APP_PASS=... ./setup_db.sh
# Ou execute interativamente e será solicitado as senhas.

PGHOST=${PGHOST:-localhost}
PGPORT=${PGPORT:-5432}
SEG_DB=${SEG_DB:-seguranca}
APP_DB=${APP_DB:-dbquery_app}
RO_USER=${RO_USER:-ro_user}
APP_USER=${APP_USER:-app_user}

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SQL_DIR="$PROJECT_ROOT/backend/sql"
ENV_EXAMPLE="$PROJECT_ROOT/backend/.env.example"
ENV_FILE="$PROJECT_ROOT/backend/.env"

# Optional flag/ENV: FIX_PERMS - if set to 1, script will try to add read permissions to SQL files
# You can pass as first argument: ./setup_db.sh --fix-perms or export FIX_PERMS=1
FIX_PERMS=${FIX_PERMS:-0}
if [ "${1-}" = "--fix-perms" ]; then
  FIX_PERMS=1
  shift
fi

# Detecta se podemos usar sudo -u postgres psql (usuário local 'postgres')
if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
  SUDO="sudo -u postgres"
elif [ "$(id -u)" -eq 0 ]; then
  SUDO=""
else
  # se não conseguimos sudo sem senha, ainda podemos tentar usar sudo e pedir senha interativa
  if command -v sudo >/dev/null 2>&1; then
    SUDO="sudo -u postgres"
  else
    SUDO=""
  fi
fi

echo "Project root: $PROJECT_ROOT"
echo "SQL dir: $SQL_DIR"

# Ler senhas (se não passadas por variáveis de ambiente)
if [ -z "${RO_PASS-}" ]; then
  read -rsp "Password for $RO_USER: " RO_PASS
  echo
fi
if [ -z "${APP_PASS-}" ]; then
  read -rsp "Password for $APP_USER: " APP_PASS
  echo
fi

psql_super() {
  local sql="$1"
  if [ -n "$SUDO" ]; then
    $SUDO psql -v ON_ERROR_STOP=1 -c "$sql"
  else
    psql -v ON_ERROR_STOP=1 -c "$sql"
  fi
}

psql_super_file() {
  local db="$1"; shift
  local file="$1"
  if [ ! -f "$file" ]; then
    echo "Arquivo SQL não encontrado: $file" >&2
    exit 1
  fi
  # Tenta executar o arquivo diretamente
  if [ -n "$SUDO" ]; then
    if $SUDO psql -v ON_ERROR_STOP=1 -d "$db" -f "$file"; then
      return 0
    else
      echo "Aviso: falha ao executar $file diretamente como postgres; tentando fallback (pipe)" >&2
    fi
  else
    if psql -v ON_ERROR_STOP=1 -d "$db" -f "$file"; then
      return 0
    else
      echo "Aviso: falha ao executar $file diretamente; tentando fallback (pipe)" >&2
    fi
  fi

  # Se solicitado, tente ajustar permissões para leitura pelo owner
  if [ "$FIX_PERMS" = "1" ]; then
    echo "Tentando ajustar permissões de leitura em $file (chmod a+r)" >&2
    chmod a+r "$file" || true
  fi

  # Fallback: pipe o conteúdo para psql executado como postgres (isso evita necessidade de o processo postgres abrir o arquivo)
  if command -v cat >/dev/null 2>&1; then
    if [ -n "$SUDO" ]; then
      cat "$file" | $SUDO psql -v ON_ERROR_STOP=1 -d "$db" -f -
    else
      cat "$file" | psql -v ON_ERROR_STOP=1 -d "$db" -f -
    fi
  else
    echo "Erro: não foi possível executar fallback; comando cat não encontrado" >&2
    exit 1
  fi
}

echo "Criando bancos de dados: $SEG_DB , $APP_DB"
psql_super "CREATE DATABASE \"$SEG_DB\";" || true
psql_super "CREATE DATABASE \"$APP_DB\";" || true

# Aplicar scripts
echo "Aplicando script rodb_init.sql em $SEG_DB"
psql_super_file "$SEG_DB" "$SQL_DIR/rodb_init.sql"

echo "Aplicando script appdb_init.sql em $APP_DB"
psql_super_file "$APP_DB" "$SQL_DIR/appdb_init.sql"

# Criar ou atualizar usuários (cria se não existir, senão altera a senha)
echo "Criando/atualizando usuários: $RO_USER e $APP_USER"

echo "Aplicando permissões (users_and_perms.sql) em $SEG_DB"
psql_super_file "$SEG_DB" "$SQL_DIR/users_and_perms.sql" || true
echo "Aplicando permissões (users_and_perms.sql) em $APP_DB (fallback - erros serão ignorados)"
psql_super_file "$APP_DB" "$SQL_DIR/users_and_perms.sql" || true
# Prepara valores escapados para SQL (escapa aspas simples nas senhas)
RO_PASS_SQL=${RO_PASS//\'/''}
APP_PASS_SQL=${APP_PASS//\'/''}

# cria um arquivo SQL temporário a partir de um template seguro (uso de $$ preservado)
tmp_tpl=$(mktemp)
cat > "$tmp_tpl" <<'SQLT'
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '__RO_USER__') THEN
    CREATE USER "__RO_USER__" WITH PASSWORD '__RO_PASS__';
  ELSE
    ALTER ROLE "__RO_USER__" WITH PASSWORD '__RO_PASS__';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '__APP_USER__') THEN
    CREATE USER "__APP_USER__" WITH PASSWORD '__APP_PASS__';
  ELSE
    ALTER ROLE "__APP_USER__" WITH PASSWORD '__APP_PASS__';
  END IF;
END$$;
SQLT

tmp_sql=$(mktemp)
sed -e "s|__RO_USER__|$RO_USER|g" \
    -e "s|__APP_USER__|$APP_USER|g" \
    -e "s|__RO_PASS__|$RO_PASS_SQL|g" \
    -e "s|__APP_PASS__|$APP_PASS_SQL|g" \
    "$tmp_tpl" > "$tmp_sql"

# executar via psql_super_file no banco 'postgres'
psql_super_file "postgres" "$tmp_sql"

# remover temporários
rm -f "$tmp_tpl" "$tmp_sql"

# Aplicar permissões definidas em users_and_perms.sql no banco de aplicação (assume que o script usa audit_logs no dbquery_app)
echo "Aplicando permissões (users_and_perms.sql) em $APP_DB"
psql_super_file "$APP_DB" "$SQL_DIR/users_and_perms.sql" || true

# Atualizar backend/.env
echo "Atualizando $ENV_FILE"
if [ -f "$ENV_EXAMPLE" ] && [ ! -f "$ENV_FILE" ]; then
  cp "$ENV_EXAMPLE" "$ENV_FILE"
fi

set_env_var() {
  local key="$1"; local value="$2"; local file="$3"
  if grep -qE "^$key=" "$file" 2>/dev/null; then
    sed -i "s|^$key=.*|$key=$value|" "$file"
  else
    echo "$key=$value" >> "$file"
  fi
}

READONLY_URL="postgresql://$RO_USER:$RO_PASS@$PGHOST:$PGPORT/$SEG_DB"
APP_URL="postgresql://$APP_USER:$APP_PASS@$PGHOST:$PGPORT/$APP_DB"

if [ -f "$ENV_FILE" ]; then
  set_env_var "READONLY_DATABASE_URL" "$READONLY_URL" "$ENV_FILE"
  set_env_var "APP_DATABASE_URL" "$APP_URL" "$ENV_FILE"
  echo "Escrevi as URLs de conexão em $ENV_FILE"
else
  echo "READONLY_DATABASE_URL=$READONLY_URL" > "$ENV_FILE"
  echo "APP_DATABASE_URL=$APP_URL" >> "$ENV_FILE"
  echo "Criei $ENV_FILE com as variáveis de conexão"
fi

cat <<EOF

Setup concluído.
- Bancos: $SEG_DB, $APP_DB
- Usuários: $RO_USER, $APP_USER
Arquivo de env: $ENV_FILE
Rodar backend:
  cd $PROJECT_ROOT/backend
  python -m venv .venv
  source .venv/bin/activate
  pip install -r requirements.txt
  uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
EOF
