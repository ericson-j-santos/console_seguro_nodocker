from fastapi import FastAPI, HTTPException, Body
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field
from typing import List, Optional, Any
from dotenv import load_dotenv
import os
import psycopg
from psycopg.rows import dict_row
import base64
import json

load_dotenv(os.path.join(os.path.dirname(__file__), '..', '.env'))

app = FastAPI(title='DB Simulator API')

# mount static UI
static_dir = os.path.join(os.path.dirname(__file__), '..', 'static')
app.mount('/static', StaticFiles(directory=static_dir), name='static')


@app.get('/ui')
def serve_ui():
    return {
        "html": "open /static/ui.html in your browser or navigate to /static/ui.html"
    }


def get_app_conn():
    url = os.getenv('APP_DATABASE_URL')
    if not url:
        raise RuntimeError('APP_DATABASE_URL not configured')
    return psycopg.connect(url, row_factory=dict_row)


def get_ro_conn():
    url = os.getenv('READONLY_DATABASE_URL')
    if not url:
        raise RuntimeError('READONLY_DATABASE_URL not configured')
    return psycopg.connect(url, row_factory=dict_row)


class QueryRequest(BaseModel):
    # structured request: prefer this shape for safety
    schema_name: Optional[str] = Field(default='public')
    table: str = Field(..., description='Table name (no schema)')
    columns: Optional[List[str]] = Field(default_factory=lambda: ['*'])
    filters: Optional[List[Any]] = Field(default_factory=list)
    limit: Optional[int] = Field(default=None, ge=1)
    order_by: Optional[List[str]] = Field(default_factory=list, description='List of columns to order by, optionally with DESC as "col DESC"')
    offset: Optional[int] = Field(default=0, ge=0)
    # Cursor pagination: opaque token returned by previous call
    cursor: Optional[str] = Field(default=None, description='Opaque cursor token for keyset pagination')


def _allowed_tables():
    # ENV: ALLOWED_TABLES as comma-separated list, default allow public.audit_logs
    raw = os.getenv('ALLOWED_TABLES', 'public.audit_logs')
    allowed = []
    for part in raw.split(','):
        part = part.strip()
        if not part:
            continue
        if '.' in part:
            allowed.append(tuple(part.split('.', 1)))
        else:
            allowed.append(('public', part))
    return allowed


def _is_table_allowed(schema: str, table: str) -> bool:
    return (schema, table) in _allowed_tables()


def _max_rows():
    try:
        return int(os.getenv('MAX_ROWS', '500'))
    except Exception:
        return 500


@app.get('/')
def health():
    return {'status': 'ok'}


@app.get('/tables')
def list_tables():
    # retorna tabelas acessíveis pelo app_user
    try:
        with get_app_conn() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT table_schema, table_name, table_type FROM information_schema.tables WHERE table_schema NOT IN ('information_schema','pg_catalog') ORDER BY table_schema, table_name")
                rows = cur.fetchall()
                return {'tables': rows}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get('/tables/{schema}/{table}/columns')
def columns(schema: str, table: str):
    try:
        with get_app_conn() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT column_name, data_type, is_nullable FROM information_schema.columns WHERE table_schema=%s AND table_name=%s ORDER BY ordinal_position", (schema, table))
                return {'columns': cur.fetchall()}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post('/query')
def run_query(req: QueryRequest = Body(...)):
    # structured query builder + whitelist
    schema = req.schema_name or 'public'
    table = req.table
    if not _is_table_allowed(schema, table):
        raise HTTPException(status_code=403, detail='Table not allowed')

    # sanitize column names (allow alphanumeric and _)
    def _col_ok(c: str) -> bool:
        return c == '*' or c.replace('_', '').isalnum()

    cols = req.columns or ['*']
    if not all(_col_ok(c) for c in cols):
        raise HTTPException(status_code=400, detail='Invalid column name')

    limit = req.limit
    if limit is None:
        # if no limit provided, client MUST provide order_by to ensure deterministic results
        if not req.order_by:
            raise HTTPException(status_code=400, detail='order_by is required when no limit is provided')
        limit = _max_rows()
    else:
        if limit > _max_rows():
            limit = _max_rows()

    # Build query with simple filters: expect filters as list of {col, op, value}
    # For backward compatibility, if filters is a flat list of tuples, we also accept it.
    where_clauses = []
    params = []
    # normalize filters
    norm_filters = []
    for f in req.filters or []:
        if isinstance(f, dict) and {'col', 'op', 'value'}.issubset(f.keys()):
            norm_filters.append(f)
        elif isinstance(f, (list, tuple)) and len(f) == 3:
            norm_filters.append({'col': f[0], 'op': f[1], 'value': f[2]})
        else:
            raise HTTPException(status_code=400, detail='Invalid filter format')

    allowed_ops = {'=', '!=', '<', '<=', '>', '>=', 'like', 'ilike'}
    for f in norm_filters:
        col = f['col']
        op = str(f['op']).lower()
        val = f['value']
        if not _col_ok(col):
            raise HTTPException(status_code=400, detail='Invalid filter column')
        if op not in allowed_ops:
            raise HTTPException(status_code=400, detail='Operator not allowed')
        where_clauses.append(f'"{col}" {op} %s')
        params.append(val)

    cols_sql = ','.join(cols) if cols != ['*'] else '*'

    # order_by validation: allow 'col' or 'col DESC'
    order_sql = ''
    if req.order_by:
        order_parts = []
        for ob in req.order_by:
            parts = ob.split()
            col = parts[0]
            dir = parts[1].upper() if len(parts) > 1 else 'ASC'
            if dir not in ('ASC', 'DESC'):
                raise HTTPException(status_code=400, detail='Invalid order direction')
            if not _col_ok(col):
                raise HTTPException(status_code=400, detail='Invalid order_by column')
            order_parts.append(f'"{col}" {dir}')
        order_sql = ' ORDER BY ' + ', '.join(order_parts)

    offset_sql = f' OFFSET {int(req.offset or 0)}' if req.offset else ''

    def _encode_cursor(obj: dict) -> str:
        return base64.urlsafe_b64encode(json.dumps(obj, default=str).encode()).decode()

    def _decode_cursor(token: str) -> dict:
        try:
            # base64.urlsafe_b64decode requires correct padding; tolerate tokens with padding stripped
            padded = token + ('=' * (-len(token) % 4))
            raw = base64.urlsafe_b64decode(padded.encode()).decode()
            return json.loads(raw)
        except Exception:
            raise HTTPException(status_code=400, detail='Invalid cursor')

    # handle cursor for keyset pagination when order_by matches created_at,id DESC pattern
    if req.cursor:
        cur_obj = _decode_cursor(req.cursor)
        # support cursor containing created_at and id
        if 'created_at' in cur_obj and 'id' in cur_obj:
            # keyset pagination expression for DESC: created_at < cursor_created_at OR (created_at = cursor_created_at AND id < cursor_id)
            # use three %s placeholders; duplicate created_at value for both comparisons
            where_clauses.append('("created_at" < %s OR ("created_at" = %s AND "id" < %s))')
            params.append(cur_obj['created_at'])
            params.append(cur_obj['created_at'])
            params.append(cur_obj['id'])

    # now build final where/order/offset and SQL after cursor handling
    where_sql = (' WHERE ' + ' AND '.join(where_clauses)) if where_clauses else ''
    sql = f'SELECT {cols_sql} FROM "{schema}"."{table}"{where_sql}{order_sql} LIMIT {limit}{offset_sql}'

    try:
        # use app connection for queries (tests and allowed app reads)
        with get_app_conn() as conn:
            with conn.cursor() as cur:
                cur.execute(sql, tuple(params))
                rows = cur.fetchall()

                # produce next_cursor if rows length equals limit
                next_cursor = None
                if rows and len(rows) >= limit:
                    last = rows[-1]
                    if 'created_at' in last and 'id' in last:
                        next_cursor = _encode_cursor({'created_at': last['created_at'], 'id': last['id']})

                resp = {'rows': rows}
                if next_cursor:
                    resp['next_cursor'] = next_cursor
                return resp
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

