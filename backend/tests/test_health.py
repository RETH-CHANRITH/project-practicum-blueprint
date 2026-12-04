import pytest
from fastapi.testclient import TestClient
from main import app

client = TestClient(app)

def test_health_check_ep01():
    """Test EP-01 Health Check endpoint contract"""
    response = client.get("/api/v1/health")
    assert response.status_code == 200
    data = response.json()
    assert data["status"] == "ok"
    assert "timestamp" in data

def test_root():
    response = client.get("/")
    assert response.status_code == 200
    assert "JobMatch" in response.json()["message"]


def test_swagger_docs_and_openapi_schema_available():
    """Verify Swagger UI and OpenAPI JSON are live and expose JobMatch title."""
    docs = client.get("/docs")
    assert docs.status_code == 200

    spec = client.get("/api/v1/openapi.json")
    assert spec.status_code == 200
    body = spec.json()
    assert "JobMatch" in body["info"]["title"]


@pytest.mark.parametrize(
    "required_path",
    [
        "/api/v1/health",
        "/api/v1/auth/login",
        "/api/v1/jobs",
        "/api/v1/recommendations",
        "/api/v1/companies",
        "/api/v1/sources",
        "/api/v1/chat",
        "/api/v1/admin/raw-jobs",
        "/api/v1/admin/raw-jobs/process",
    ],
)
def test_openapi_registers_core_endpoints(required_path):
    """Verify every core JobMatch Cambodia API contract route is registered in OpenAPI."""
    spec = client.get("/api/v1/openapi.json").json()
    assert required_path in spec["paths"]


def test_unknown_api_route_returns_404():
    """Verify unknown API paths return 404 Not Found cleanly."""
    res = client.get("/api/v1/does-not-exist")
    assert res.status_code == 404
