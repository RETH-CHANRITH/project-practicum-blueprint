import pytest
from fastapi.testclient import TestClient
from main import app

client = TestClient(app)

def test_list_sources():
    """Verify GET /api/v1/sources returns list of recruitment sources"""
    res = client.get("/api/v1/sources")
    assert res.status_code == 200
    sources = res.json()
    assert isinstance(sources, list)
    assert len(sources) >= 10

    first = sources[0]
    for key in ["id", "name", "code", "platform_type", "url", "is_active", "scrape_interval_minutes"]:
        assert key in first

def test_filter_sources_by_platform():
    """Verify filtering sources by platform_type"""
    res_tg = client.get("/api/v1/sources?platform_type=telegram")
    assert res_tg.status_code == 200
    telegram_sources = res_tg.json()
    assert len(telegram_sources) > 0
    for s in telegram_sources:
        assert s["platform_type"] == "telegram"

    res_web = client.get("/api/v1/sources?platform_type=web_portal")
    assert res_web.status_code == 200
    web_sources = res_web.json()
    assert len(web_sources) > 0
    for s in web_sources:
        assert s["platform_type"] == "web_portal"

def test_get_source_detail_and_404():
    """Verify GET /api/v1/sources/{id} and 404 response"""
    # 1. Valid source
    res = client.get("/api/v1/sources/1")
    assert res.status_code == 200
    data = res.json()
    assert data["id"] == 1
    assert data["code"] == "internships_cambodia"

    # 2. Not found
    res_404 = client.get("/api/v1/sources/99999")
    assert res_404.status_code == 404
    err = res_404.json()
    assert "error" in err or "detail" in err

def test_jobs_contain_source_id():
    """Verify that jobs returned by /api/v1/jobs include source_id"""
    res = client.get("/api/v1/jobs")
    assert res.status_code == 200
    jobs = res.json()["jobs"]
    assert len(jobs) > 0
    # Every job should have source_id key
    assert "source_id" in jobs[0]


@pytest.mark.parametrize(
    "expected_code",
    ["internships_cambodia", "bongthom", "linkedin", "jobnet"],
)
def test_core_recruitment_sources_seeded(expected_code):
    """Verify core Cambodian recruitment sources exist in the dynamic sources registry."""
    res = client.get("/api/v1/sources")
    assert res.status_code == 200
    codes = {s["code"] for s in res.json()}
    assert expected_code in codes


def test_sources_active_filter_and_valid_urls():
    """Verify active_only filter returns only active sources with valid http(s) URLs."""
    res = client.get("/api/v1/sources", params={"is_active": True})
    assert res.status_code == 200
    items = res.json()
    assert len(items) >= 5
    for src in items:
        assert src["is_active"] is True
        assert src["url"].startswith(("http://", "https://"))


def test_sources_unknown_platform_returns_empty_list():
    """Verify filtering sources by a non-existent platform_type returns [] safely."""
    res = client.get("/api/v1/sources", params={"platform_type": "nonexistent_platform"})
    assert res.status_code == 200
    assert res.json() == []


def test_sources_invalid_id_type_returns_422():
    """Verify non-integer source ID returns 422 validation error."""
    res = client.get("/api/v1/sources/not-an-int")
    assert res.status_code == 422

