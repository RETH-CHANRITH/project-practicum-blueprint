"""
Smoke tests for the lightweight Admin Web Dashboard static mount (`/admin`).

Confirms HTML and modular CSS/JS assets are served cleanly and that `/admin`
does not shadow protected `/api/v1/admin/*` endpoints.
"""

from __future__ import annotations

from fastapi.testclient import TestClient

from main import app


def test_admin_ui_index_is_served():
    client = TestClient(app)
    resp = client.get("/admin/")
    assert resp.status_code == 200
    assert "text/html" in resp.headers.get("content-type", "")
    assert "JobMatch" in resp.text
    assert "Pipeline Ingestion Schedule" in resp.text


def test_admin_ui_modular_assets_are_served():
    client = TestClient(app)
    for asset_path in (
        "/admin/css/tokens.css",
        "/admin/css/layout.css",
        "/admin/css/components.css",
        "/admin/css/theme.css",
        "/admin/js/api.js",
        "/admin/js/timeline.js",
        "/admin/js/widgets.js",
        "/admin/js/views.js",
        "/admin/js/job_detail_view.js",
        "/admin/js/admin_views.js",
        "/admin/js/ai_robot.js",
        "/admin/js/theme.js",
        "/admin/js/realtime.js",
        "/admin/js/global_search.js",
        "/admin/js/app.js",
        "/admin/assets/app_logo.png",
        "/admin/assets/dark_earth.jpg",
    ):
        resp = client.get(asset_path)
        assert resp.status_code == 200, f"Expected 200 for {asset_path}, got {resp.status_code}"


def test_admin_ui_does_not_shadow_admin_api():
    client = TestClient(app)
    resp = client.get("/api/v1/admin/stats")
    assert resp.status_code == 401


def test_root_serves_admin_ui_cleanly():
    client = TestClient(app)
    resp = client.get("/")
    assert resp.status_code == 200
    assert "text/html" in resp.headers.get("content-type", "")
    assert "JobMatch" in resp.text
    assert client.get("/css/tokens.css").status_code == 200
    assert client.get("/js/app.js").status_code == 200
    assert client.get("/api/v1/health").status_code == 200
    assert client.get("/docs").status_code == 200
