"""
backend/tests/test_linkedin_client.py
=====================================
Unit and isolated Bronze -> Gold ETL integration tests for the modular
authorized LinkedIn client (linkedin_client.py + ingest_authorized_linkedin_jobs)
using mocked API responses and a dedicated in-memory test database.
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
from app.services import linkedin_client
from app.services import scraper as scraper_service
from app.services.raw_processor import process_pending_raw_jobs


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


SAMPLE_AUTHORIZED_FEED_RESPONSE = {
    "elements": [
        {
            "jobPostingId": "555001122",
            "title": "Flutter Mobile Developer",
            "companyName": "Angkor Digital Bank",
            "formattedLocation": "Phnom Penh, Cambodia",
            "description": (
                "We are hiring a Flutter Mobile Developer to build our Cambodia mobile banking app. "
                "Experience with Flutter, Dart, and REST APIs. Salary: $900 - $1400/month. Hybrid."
            ),
            "employmentStatus": "Full-time",
            "experienceLevel": "Mid-Senior level",
            "jobPostingUrl": "https://www.linkedin.com/jobs/view/flutter-mobile-developer-555001122?trk=partner",
            "listedAt": "2026-11-28T08:00:00Z",
        },
        {
            "jobPostingId": "555001133",
            "title": "Data Analyst",
            "companyName": "Siem Reap Hospitality Group",
            "formattedLocation": "Siem Reap, Cambodia",
            "description": (
                "We are seeking a Data Analyst in Siem Reap, Cambodia to analyze tourism and booking KPIs "
                "using SQL, Python, and Power BI. Requirements: 1+ year analytics experience, strong reporting skills."
            ),
            "employmentStatus": "Full-time",
            "experienceLevel": "Associate",
            "jobPostingUrl": "https://www.linkedin.com/jobs/view/data-analyst-555001133",
            "listedAt": "2026-11-27",
            "salary": {"min": 700, "max": 1000, "currency": "USD", "period": "monthly"},
        },
        {
            # Should be filtered out because location is outside Cambodia
            "jobPostingId": "555009999",
            "title": "Backend Engineer",
            "companyName": "Singapore Tech Pte Ltd",
            "formattedLocation": "Singapore",
            "description": "Based in Singapore.",
            "jobPostingUrl": "https://www.linkedin.com/jobs/view/backend-engineer-555009999",
        },
        {
            # Should be rejected because private profile URLs are forbidden
            "jobPostingId": "555008888",
            "title": "Private Profile Entry",
            "companyName": "Unknown",
            "formattedLocation": "Phnom Penh, Cambodia",
            "description": "Profile data",
            "jobPostingUrl": "https://www.linkedin.com/in/some-private-user/",
        },
    ]
}


def test_unconfigured_linkedin_client_reports_limitation_cleanly(monkeypatch):
    monkeypatch.setattr(settings, "LINKEDIN_PARTNER_API_ENABLED", False)
    monkeypatch.setattr(settings, "LINKEDIN_API_BASE_URL", "")
    monkeypatch.setattr(settings, "LINKEDIN_ACCESS_TOKEN", "")
    monkeypatch.setattr(settings, "LINKEDIN_AUTHORIZED_FEED_URL", "")

    assert linkedin_client.is_authorized_linkedin_configured() is False
    res = linkedin_client.fetch_authorized_linkedin_jobs(location="Cambodia")
    assert res.ok is False
    assert res.status == "not_configured"
    assert "public Jobs Search API" in (res.error or "")


def test_authorized_partner_api_fetches_and_filters_cambodia_jobs(monkeypatch):
    monkeypatch.setattr(settings, "LINKEDIN_PARTNER_API_ENABLED", True)
    monkeypatch.setattr(settings, "LINKEDIN_API_BASE_URL", "https://api.linkedin.com/v2/partnerJobs")
    monkeypatch.setattr(settings, "LINKEDIN_ACCESS_TOKEN", "oauth-partner-token-xyz")
    monkeypatch.setattr(settings, "LINKEDIN_AUTHORIZED_FEED_URL", "")

    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = SAMPLE_AUTHORIZED_FEED_RESPONSE

    with patch("app.services.linkedin_client.requests.get", return_value=mock_resp) as mock_get:
        res = linkedin_client.fetch_authorized_linkedin_jobs(keywords="developer", location="Cambodia", limit=10)

    assert res.ok is True
    assert res.status == "success"
    assert res.source_mode == "partner_api"
    assert res.filtered_non_cambodia == 1
    assert len(res.jobs) == 2
    assert res.jobs[0]["title"] == "Flutter Mobile Developer"
    assert res.jobs[0]["source_url"] == "https://www.linkedin.com/jobs/view/flutter-mobile-developer-555001122"
    assert res.jobs[1]["salary_min"] == 700
    assert res.jobs[1]["salary_max"] == 1000

    _, kwargs = mock_get.call_args
    assert kwargs["headers"]["Authorization"] == "Bearer oauth-partner-token-xyz"
    assert kwargs["params"]["location"] == "Cambodia"
    assert kwargs["params"]["keywords"] == "developer"


@pytest.mark.parametrize(
    "status_code,expected_status",
    [(401, "auth_failed"), (403, "blocked"), (429, "rate_limited"), (999, "rate_limited")],
)
def test_authorized_linkedin_stops_immediately_on_auth_or_rate_limit(monkeypatch, status_code, expected_status):
    monkeypatch.setattr(settings, "LINKEDIN_PARTNER_API_ENABLED", True)
    monkeypatch.setattr(settings, "LINKEDIN_API_BASE_URL", "https://api.linkedin.com/v2/partnerJobs")
    monkeypatch.setattr(settings, "LINKEDIN_ACCESS_TOKEN", "oauth-secret-token")

    mock_resp = MagicMock()
    mock_resp.status_code = status_code

    with patch("app.services.linkedin_client.requests.get", return_value=mock_resp) as mock_get:
        res = linkedin_client.fetch_authorized_linkedin_jobs(location="Cambodia")

    assert res.ok is False
    assert res.status == expected_status
    assert res.status_code == status_code
    # Strictly zero retries on block/rate-limit
    assert mock_get.call_count == 1


def test_authorized_linkedin_timeout_and_token_redaction(monkeypatch):
    monkeypatch.setattr(settings, "LINKEDIN_PARTNER_API_ENABLED", True)
    monkeypatch.setattr(settings, "LINKEDIN_API_BASE_URL", "https://api.linkedin.com/v2/partnerJobs")
    monkeypatch.setattr(settings, "LINKEDIN_ACCESS_TOKEN", "very-secret-linkedin-token")

    with patch("app.services.linkedin_client.requests.get", side_effect=requests.Timeout("timed out")):
        res_to = linkedin_client.fetch_authorized_linkedin_jobs()
    assert res_to.ok is False
    assert res_to.status == "timeout"

    with patch(
        "app.services.linkedin_client.requests.get",
        side_effect=requests.ConnectionError("failed using very-secret-linkedin-token"),
    ):
        res_err = linkedin_client.fetch_authorized_linkedin_jobs()
    assert res_err.ok is False
    assert "very-secret-linkedin-token" not in (res_err.error or "")
    assert "[REDACTED]" in (res_err.error or "")


def test_ingest_authorized_linkedin_bronze_to_gold_and_dedup(monkeypatch, isolated_db):
    monkeypatch.setattr(settings, "LINKEDIN_PARTNER_API_ENABLED", True)
    monkeypatch.setattr(settings, "LINKEDIN_API_BASE_URL", "https://api.linkedin.com/v2/partnerJobs")
    monkeypatch.setattr(settings, "LINKEDIN_ACCESS_TOKEN", "oauth-partner-token-xyz")
    monkeypatch.setattr(scraper_service, "enrich_companies_safely", lambda db: None)

    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = SAMPLE_AUTHORIZED_FEED_RESPONSE

    with patch("app.services.linkedin_client.requests.get", return_value=mock_resp):
        first = scraper_service.ingest_authorized_linkedin_jobs(
            isolated_db,
            location="Cambodia",
            max_jobs=10,
            process_immediately=True,
        )
        second = scraper_service.ingest_authorized_linkedin_jobs(
            isolated_db,
            location="Cambodia",
            max_jobs=10,
            process_immediately=True,
        )

    assert first["status"] == "success"
    assert first["new_jobs_added"] == 2
    assert first["filtered_non_cambodia"] == 1
    assert second["new_jobs_added"] == 0
    assert second["duplicates_skipped"] == 2

    gold_jobs = isolated_db.query(JobListing).order_by(JobListing.id.asc()).all()
    raw_jobs = isolated_db.query(RawScrapedJob).all()
    assert len(gold_jobs) == 2
    assert len(raw_jobs) == 2
    assert {j.title for j in gold_jobs} == {"Flutter Mobile Developer", "Data Analyst"}
    assert all(j.source == "LinkedIn" for j in gold_jobs)
    assert all(r.processing_status == "processed" and r.processed_job_id is not None for r in raw_jobs)

    data_analyst = next(j for j in gold_jobs if j.title == "Data Analyst")
    assert float(data_analyst.salary_min) == 700.0
    assert float(data_analyst.salary_max) == 1000.0
    assert "Siem Reap" in (data_analyst.normalized_location or data_analyst.location)


def test_ingest_authorized_linkedin_two_stage_bronze_then_gold(monkeypatch, isolated_db):
    monkeypatch.setattr(settings, "LINKEDIN_PARTNER_API_ENABLED", True)
    monkeypatch.setattr(settings, "LINKEDIN_API_BASE_URL", "")
    monkeypatch.setattr(settings, "LINKEDIN_ACCESS_TOKEN", "")
    monkeypatch.setattr(settings, "LINKEDIN_AUTHORIZED_FEED_URL", "https://partners.example.com/linkedin-kh.json")
    monkeypatch.setattr(scraper_service, "enrich_companies_safely", lambda db: None)

    mock_resp = MagicMock()
    mock_resp.status_code = 200
    mock_resp.json.return_value = SAMPLE_AUTHORIZED_FEED_RESPONSE

    with patch("app.services.linkedin_client.requests.get", return_value=mock_resp):
        stage1 = scraper_service.ingest_authorized_linkedin_jobs(
            isolated_db,
            location="Cambodia",
            max_jobs=10,
            process_immediately=False,
        )

    assert stage1["status"] == "staged_pending"
    assert stage1["staged_pending"] == 2
    assert isolated_db.query(JobListing).count() == 0
    assert isolated_db.query(RawScrapedJob).filter(RawScrapedJob.processing_status == "pending").count() == 2

    # Stage 2: promote pending Bronze rows to Gold via existing raw_processor
    stage2 = process_pending_raw_jobs(isolated_db, limit=10)
    assert stage2["processed"] == 2
    assert isolated_db.query(JobListing).count() == 2
    assert isolated_db.query(RawScrapedJob).filter(RawScrapedJob.processing_status == "processed").count() == 2
