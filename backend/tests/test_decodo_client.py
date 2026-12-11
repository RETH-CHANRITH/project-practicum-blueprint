"""
backend/tests/test_decodo_client.py
===================================
Unit and isolated Bronze -> Gold ETL integration tests for Decodo
(Web Data API and Residential Proxies) using mocked HTTP responses
and a dedicated in-memory test database (never touching production data).
"""

from unittest.mock import MagicMock, patch
import pytest
import requests
from sqlalchemy import create_engine
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.ext.compiler import compiles
from sqlalchemy.orm import sessionmaker

from app.core.config import settings
from app.core.database import Base
from app.models.models import JobListing, RawScrapedJob
from app.services import decodo_client


@compiles(JSONB, "sqlite")
def _compile_jsonb_sqlite(_type, _compiler, **_kw):
    return "JSON"


@pytest.fixture
def isolated_db():
    """Dedicated isolated in-memory test database."""
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
    Base.metadata.create_all(bind=engine)
    TestingSession = sessionmaker(autocommit=False, autoflush=False, bind=engine)
    db = TestingSession()
    try:
        yield db
    finally:
        db.close()
        Base.metadata.drop_all(bind=engine)
        engine.dispose()


SAMPLE_AUTHORIZED_JOB_HTML = """
<!doctype html>
<html>
<head>
  <title>Senior Backend Engineer - CamTech Solutions</title>
  <script type="application/ld+json">
  {
    "@context": "https://schema.org/",
    "@type": "JobPosting",
    "title": "Senior Backend Engineer",
    "description": "<p>Build FastAPI and PostgreSQL services in Phnom Penh, Cambodia. Salary $1200 - $1800 per month.</p>",
    "datePosted": "2026-11-25",
    "employmentType": "FULL_TIME",
    "hiringOrganization": {
      "@type": "Organization",
      "name": "CamTech Solutions Co., Ltd."
    },
    "jobLocation": {
      "@type": "Place",
      "address": {
        "@type": "PostalAddress",
        "addressLocality": "Phnom Penh",
        "addressCountry": "KH"
      }
    }
  }
  </script>
</head>
<body><h1>Senior Backend Engineer</h1></body>
</html>
"""


def test_decodo_disabled_by_default(monkeypatch):
    monkeypatch.setattr(settings, "DECODO_ENABLED", False)
    monkeypatch.setattr(settings, "DECODO_API_KEY", "")
    assert decodo_client.is_decodo_enabled() is False

    res = decodo_client.fetch_html_via_decodo("https://camhr.com/jobs/123")
    assert res.ok is False
    assert res.error == "decodo_not_configured"


def test_linkedin_hard_blocked_even_if_in_allowed_domains(monkeypatch):
    monkeypatch.setattr(settings, "DECODO_ENABLED", True)
    monkeypatch.setattr(settings, "DECODO_MODE", "web_api")
    monkeypatch.setattr(settings, "DECODO_API_KEY", "test-decodo-key-123")
    monkeypatch.setattr(settings, "DECODO_ALLOWED_DOMAINS", "linkedin.com,kh.linkedin.com,camhr.com")

    allowed = decodo_client.parse_allowed_domains()
    assert "linkedin.com" not in allowed
    assert "kh.linkedin.com" not in allowed
    assert "camhr.com" in allowed

    for bad_url in (
        "https://www.linkedin.com/jobs/search?location=Cambodia",
        "https://kh.linkedin.com/jobs/view/123456789",
        "https://linkedin.com/jobs/view/987654321",
    ):
        ok, reason = decodo_client.is_domain_authorized_for_decodo(bad_url)
        assert ok is False
        assert reason == "domain_hard_blocked"

        with patch("app.services.decodo_client.requests.post") as mock_post:
            res = decodo_client.fetch_html_via_decodo(bad_url)
            assert res.ok is False
            assert res.error == "domain_hard_blocked"
            mock_post.assert_not_called()


def test_ssrf_and_non_allowlisted_domains_blocked(monkeypatch):
    monkeypatch.setattr(settings, "DECODO_ENABLED", True)
    monkeypatch.setattr(settings, "DECODO_MODE", "web_api")
    monkeypatch.setattr(settings, "DECODO_API_KEY", "test-decodo-key-123")
    monkeypatch.setattr(settings, "DECODO_ALLOWED_DOMAINS", "camhr.com")

    for ssrf_url in (
        "http://localhost:8000/admin",
        "http://127.0.0.1/secret",
        "http://192.168.1.10/internal",
        "file:///etc/passwd",
    ):
        ok, _ = decodo_client.is_domain_authorized_for_decodo(ssrf_url)
        assert ok is False

    ok_other, reason_other = decodo_client.is_domain_authorized_for_decodo("https://unlisted-site.org/jobs/1")
    assert ok_other is False
    assert reason_other == "domain_not_authorized"


def test_web_api_success_uses_bearer_auth_and_parses_results_json(monkeypatch):
    monkeypatch.setattr(settings, "DECODO_ENABLED", True)
    monkeypatch.setattr(settings, "DECODO_MODE", "web_api")
    monkeypatch.setattr(settings, "DECODO_API_URL", "https://data.decodo.com/v1/scrape")
    monkeypatch.setattr(settings, "DECODO_API_KEY", "secret-decodo-bearer-key")
    monkeypatch.setattr(settings, "DECODO_ALLOWED_DOMAINS", "camhr.com")

    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.headers = {"Content-Type": "application/json"}
    mock_resp.json.return_value = {"results": [{"content": "<html><body>Job OK</body></html>"}]}

    with patch("app.services.decodo_client.requests.post", return_value=mock_resp) as mock_post:
        res = decodo_client.fetch_html_via_decodo("https://www.camhr.com/jobs/12345", timeout=10)

    assert res.ok is True
    assert res.status_code == 200
    assert res.mode == "web_api"
    assert "Job OK" in (res.html or "")
    mock_post.assert_called_once()
    _, kwargs = mock_post.call_args
    assert kwargs["headers"]["Authorization"] == "Bearer secret-decodo-bearer-key"
    assert kwargs["json"] == {"url": "https://www.camhr.com/jobs/12345"}
    assert kwargs["timeout"] == 10


@pytest.mark.parametrize("status_code,expected_err", [(401, "auth_failed"), (403, "auth_failed"), (429, "rate_limited"), (502, "http_502")])
def test_web_api_error_and_rate_limit_stop_without_retry(monkeypatch, status_code, expected_err):
    monkeypatch.setattr(settings, "DECODO_ENABLED", True)
    monkeypatch.setattr(settings, "DECODO_MODE", "web_api")
    monkeypatch.setattr(settings, "DECODO_API_KEY", "secret-decodo-bearer-key")
    monkeypatch.setattr(settings, "DECODO_ALLOWED_DOMAINS", "camhr.com")

    mock_resp = MagicMock()
    mock_resp.status_code = status_code
    mock_resp.headers = {"Content-Type": "application/json"}

    with patch("app.services.decodo_client.requests.post", return_value=mock_resp) as mock_post:
        res = decodo_client.fetch_html_via_decodo("https://camhr.com/jobs/999")

    assert res.ok is False
    assert res.status_code == status_code
    assert res.error == expected_err
    # Must never retry on auth failure or rate limit
    assert mock_post.call_count == 1


def test_web_api_timeout_and_credential_redaction(monkeypatch):
    monkeypatch.setattr(settings, "DECODO_ENABLED", True)
    monkeypatch.setattr(settings, "DECODO_MODE", "web_api")
    monkeypatch.setattr(settings, "DECODO_API_KEY", "super-secret-api-key-999")
    monkeypatch.setattr(settings, "DECODO_ALLOWED_DOMAINS", "camhr.com")

    with patch("app.services.decodo_client.requests.post", side_effect=requests.Timeout("timed out")):
        res_timeout = decodo_client.fetch_html_via_decodo("https://camhr.com/jobs/1")
    assert res_timeout.ok is False
    assert res_timeout.error == "timeout"

    with patch(
        "app.services.decodo_client.requests.post",
        side_effect=requests.ConnectionError("failed with super-secret-api-key-999"),
    ):
        res_err = decodo_client.fetch_html_via_decodo("https://camhr.com/jobs/1")
    assert res_err.ok is False
    assert "super-secret-api-key-999" not in (res_err.error or "")
    assert "[REDACTED]" in (res_err.error or "")


def test_proxy_mode_is_disabled_in_initial_web_api_only_release(monkeypatch):
    monkeypatch.setattr(settings, "DECODO_ENABLED", True)
    monkeypatch.setattr(settings, "DECODO_MODE", "proxy")
    monkeypatch.setattr(settings, "DECODO_PROXY_USERNAME", "myproxyuser")
    monkeypatch.setattr(settings, "DECODO_PROXY_PASSWORD", "myproxypass")
    monkeypatch.setattr(settings, "DECODO_ALLOWED_DOMAINS", "bongthom.com")

    assert decodo_client.is_decodo_enabled() is False
    with patch("app.services.decodo_client.requests.get") as mock_get:
        res = decodo_client.fetch_html_via_decodo("https://bongthom.com/job_detail/101")
    assert res.ok is False
    assert res.error == "proxy_mode_not_enabled"
    mock_get.assert_not_called()


