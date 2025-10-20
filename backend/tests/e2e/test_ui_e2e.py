import json
from playwright.sync_api import sync_playwright

BASE = 'http://127.0.0.1:8000'


def test_ui_cursor_pagination():
    """End-to-end test that opens the UI, runs a query and pages using next_cursor."""
    with sync_playwright() as p:
        browser = p.chromium.launch(headless=True)
        page = browser.new_page()
        page.goto(f"{BASE}/static/ui.html", wait_until='networkidle')

        # refresh tables and wait for options to be attached to the DOM
        page.click('#refresh')
        page.wait_for_selector('#tables option', state='attached', timeout=5000)

        # pick audit_logs
        opts = page.query_selector_all('#tables option')
        target = None
        for o in opts:
            if 'audit_logs' in o.inner_text():
                target = o.get_attribute('value')
                break
        assert target is not None, 'public.audit_logs not found'
        page.select_option('#tables', target)

        page.fill('#order_by', 'created_at DESC')
        page.fill('#limit', '2')
        page.click('#run')

        page.wait_for_timeout(800)
        out = page.inner_text('#out')
        j = json.loads(out)
        assert 'rows' in j

        if j.get('next_cursor'):
            page.click('#next')
            page.wait_for_timeout(800)
            out2 = page.inner_text('#out')
            k = json.loads(out2)
            assert 'rows' in k

        browser.close()
