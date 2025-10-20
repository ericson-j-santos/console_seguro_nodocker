# Setup do banco (local)

Este repositório inclui scripts para criar bancos e usuários PostgreSQL localmente sem Docker.

Recomendações rápidas:

- Para que o processo `postgres` consiga ler os arquivos SQL com `psql -f`, assegure que os arquivos em `backend/sql/` sejam legíveis pelo usuário do sistema que executa o serviço `postgres`.
  - Uma forma segura é executar (na raiz do repositório):

```bash
chmod a+r backend/sql/*.sql
```

- O script `backend/setup_db.sh` possui um fallback quando o processo `postgres` não consegue abrir os arquivos do repositório: ele pode (a) tentar `chmod a+r` se você passar `--fix-perms` ou exportar `FIX_PERMS=1`, ou (b) usar um fallback que faz pipe do conteúdo para `psql` executado como `postgres`.

- Se você estiver usando o script em uma máquina onde não existe `sudo` sem senha para o usuário atual, o script tentará usar `sudo -u postgres` de forma interativa.

Como usar (modo não-interativo):

```bash
PGHOST=localhost PGPORT=5432 RO_PASS='s3nh@ro' APP_PASS='s3nh@app' ./backend/setup_db.sh --fix-perms
```

