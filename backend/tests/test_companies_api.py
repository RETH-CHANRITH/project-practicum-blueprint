import pytest
from fastapi.testclient import TestClient
from main import app
from app.core.database import SessionLocal
from app.models.models import Company, CompanyAlias, JobListing

client = TestClient(app)


def test_list_companies_endpoint():
    response = client.get("/api/v1/companies")
    assert response.status_code == 200
    assert isinstance(response.json(), list)


def test_resolve_company_api_endpoint():
    payload = {
        "raw_name": "ABA Bank (Cambodia) Plc."
    }
    response = client.post("/api/v1/companies/resolve", json=payload)
    assert response.status_code == 200
    data = response.json()
    assert data["resolved"] is True
    assert data["normalized_name"] == "aba bank"
    assert "ABA Bank" in data["company"]["name"]
    assert data["company"]["slug"] == "aba-bank"


def test_get_company_detail_and_jobs_endpoint():
    # 1. Resolve to ensure company exists in DB
    client.post("/api/v1/companies/resolve", json={"raw_name": "Smart Axiata Co., Ltd."})

    with SessionLocal() as db:
        comp = db.query(Company).filter(Company.normalized_name == "smart axiata").first()
        assert comp is not None
        comp_id = comp.id

    # 2. Get company detail
    response = client.get(f"/api/v1/companies/{comp_id}")
    assert response.status_code == 200
    data = response.json()
    assert data["id"] == comp_id
    assert "active_jobs_count" in data

    # 3. Get company jobs
    jobs_resp = client.get(f"/api/v1/companies/{comp_id}/jobs")
    assert jobs_resp.status_code == 200
    assert isinstance(jobs_resp.json(), list)


def test_get_nonexistent_company_returns_404():
    response = client.get("/api/v1/companies/99999999")
    assert response.status_code == 404
    data = response.json()
    assert data["detail"]["error"]["code"] == "COMPANY_NOT_FOUND"


@pytest.mark.parametrize(
    "raw_name,expected_norm",
    [
        ("ABA Bank (Cambodia) Plc.", "aba bank"),
        ("Smart Axiata Co., Ltd.", "smart axiata"),
        ("Wing Bank (Cambodia) Plc.", "wing bank"),
        ("Phillip Bank, Doun Penh | Phnom Penh", "phillip bank"),
        ("KB PRASAC Bank, Chamkar Mon | Phnom Penh", "kb prasac bank"),
    ],
)
def test_resolve_major_cambodian_employers_api(raw_name, expected_norm):
    """Verify EP-20 resolves major Cambodian employers consistently via API."""
    res = client.post("/api/v1/companies/resolve", json={"raw_name": raw_name})
    assert res.status_code == 200
    body = res.json()
    assert body["resolved"] is True
    assert body["normalized_name"] == expected_norm


def test_companies_list_search_and_nonexistent_jobs_404():
    """Verify EP-18 search/limit params and EP-19 404 on unknown company jobs."""
    res = client.get("/api/v1/companies", params={"search": "Bank", "limit": 5})
    assert res.status_code == 200
    companies = res.json()
    assert isinstance(companies, list)
    assert len(companies) <= 5
    for c in companies:
        assert "id" in c and "name" in c and "slug" in c

    missing_jobs = client.get("/api/v1/companies/99999999/jobs")
    assert missing_jobs.status_code == 404

