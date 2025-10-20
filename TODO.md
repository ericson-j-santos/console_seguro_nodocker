# TODO

- [x] Adicionar validações/whitelist e limites
  - Alterar `backend/app/main.py` para aceitar consultas estruturadas (schema/table/columns/filters) e impor whitelist de tabelas/colunas, limitar número máximo de linhas (env MAX_ROWS).
- [x] Adicionar 2 testes pytest
  - Criar `backend/tests/test_api.py` com testes que validem `/tables` e o endpoint `/query` usando uma tabela existente (`public.audit_logs`).
- [x] Reiniciar servidor e rodar testes
  - Reiniciar uvicorn e executar os testes pytest; reportar saída e corrigir falhas se necessário.
- [ ] Preparar branch/PR (opcional)
  - Preparar instruções para criar um branch limpo e empurrar as mudanças; não executado aqui por limitações de remoto.

Notes:

- Para rodar os testes localmente:

```bash
cd backend
. .venv/bin/activate
PYTHONPATH=$PWD pytest -q tests/test_api.py
```
