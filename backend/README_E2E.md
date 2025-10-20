# E2E tests (Playwright)

Steps to run the Playwright E2E test locally.

Prereqs

- Python virtualenv with `backend/requirements.txt` installed.
- Playwright browsers installed (see step below).
- PostgreSQL with the `dbquery_app` database available and the schema created by `backend/sql/appdb_init.sql`.

Install and prepare

```bash
cd backend
. .venv/bin/activate
pip install -r requirements.txt
# install playwright browsers once
playwright install
```

Seed the DB with test rows (optional but recommended):

```bash
# run the seed SQL on dbquery_app as postgres user
cat sql/e2e_seed.sql | sudo -u postgres psql -d dbquery_app
```

Run the server and tests

```bash
# start the server (foreground)
PYTHONPATH=$PWD . .venv/bin/activate && uvicorn app.main:app --host 127.0.0.1 --port 8000

# in another terminal (with venv active):
pytest -q tests/e2e/test_ui_e2e.py
```

CI notes

- Use `playwright install` in CI pipeline before running tests.
- Provide a Postgres service and run the seed SQL prior to tests.
