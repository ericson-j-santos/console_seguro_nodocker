import os
import json
import pytest
import httpx

# tests will call the running local server started by the development process
BASE_URL = os.getenv('TEST_BASE_URL', 'http://127.0.0.1:8000')
client = httpx.Client(base_url=BASE_URL, timeout=10.0)


def test_tables_endpoint():
    r = client.get('/tables')
    assert r.status_code == 200
    data = r.json()
    assert 'tables' in data
    assert isinstance(data['tables'], list)
    assert len(data['tables']) >= 0


def test_query_endpoint_readonly_limit():
    # query audit_logs with a very small limit to ensure safety
    payload = {
        'schema_name': 'public',
        'table': 'audit_logs',
        'columns': ['*'],
        'limit': 1,
        'filters': []
    }
    r = client.post('/query', json=payload)
    assert r.status_code == 200
    data = r.json()
    assert 'rows' in data
    assert isinstance(data['rows'], list)


def test_query_pagination_and_offset():
    # request first row then second row using offset
    payload1 = {
        'schema_name': 'public',
        'table': 'audit_logs',
        'columns': ['*'],
        'limit': 1,
        'order_by': ['id ASC'],
        'offset': 0,
        'filters': []
    }
    payload2 = dict(payload1)
    payload2['offset'] = 1

    r1 = client.post('/query', json=payload1)
    r2 = client.post('/query', json=payload2)
    assert r1.status_code == 200
    assert r2.status_code == 200
    rows1 = r1.json().get('rows', [])
    rows2 = r2.json().get('rows', [])
    # if there are at least 2 rows, the two results should differ
    if len(rows1) and len(rows2):
        assert rows1 != rows2


def test_missing_order_by_without_limit_returns_400():
    payload = {
        'schema_name': 'public',
        'table': 'audit_logs',
        'columns': ['*'],
        'filters': []
        # no limit and no order_by
    }
    r = client.post('/query', json=payload)
    assert r.status_code == 400