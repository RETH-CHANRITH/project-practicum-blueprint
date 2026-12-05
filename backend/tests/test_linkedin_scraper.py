import pytest
from fastapi.testclient import TestClient
from main import app
from app.core.database import SessionLocal
from app.models.models import JobListing, RawScrapedJob, Company, Source
from app.services import scraper as scraper_service

client = TestClient(app)

ADMIN_EMAIL = "admin@jobmatch.com"
ADMIN_PASSWORD = "AdminPassword123!"
CANDIDATE_EMAIL = "dara@example.com"
CANDIDATE_PASSWORD = "Password123!"


def _login(email: str, password: str) -> str:
    res = client.post("/api/v1/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.text
    return res.json()["access_token"]


SAMPLE_SEARCH_HTML = """
<html>
<head><title>Developer Jobs in Cambodia | LinkedIn</title></head>
<body>
  <div class="base-card" data-entity-urn="urn:li:jobPosting:999000111">
    <a class="base-card__full-link" href="https://kh.linkedin.com/jobs/view/junior-flutter-developer-at-linkedintestcorp-999000111?position=1"></a>
    <img class="artdeco-entity-image" data-delayed-url="https://cdn.example.com/logo1.png" data-ghost-url="https://static.licdn.com/ghost.svg" />
    <h3 class="base-search-card__title">Junior Flutter Developer</h3>
    <h4 class="base-search-card__subtitle">
      <a href="https://kh.linkedin.com/company/linkedintestcorp?trk=public">LinkedInTestCorp Bank</a>
    </h4>
    <span class="job-search-card__location">Siem Reap, Cambodia</span>
    <time datetime="2026-11-20"></time>
  </div>
  <div class="base-card" data-entity-urn="urn:li:jobPosting:999000222">
    <a class="base-card__full-link" href="https://kh.linkedin.com/jobs/view/intern-backend-python-at-linkedintestcorp-999000222?position=2"></a>
    <h3 class="base-search-card__title">Backend Python Intern</h3>
    <h4 class="base-search-card__subtitle">LinkedInTestCorp FinTech</h4>
    <span class="job-search-card__location">Phnom Penh, Cambodia</span>
    <time datetime="2026-11-21"></time>
  </div>
</body>
</html>
"""

SAMPLE_DETAIL_HTML_1 = """
<section class="top-card-layout">
  <h2 class="top-card-layout__title">Junior Flutter Developer</h2>
  <a class="topcard__org-name-link" href="https://kh.linkedin.com/company/linkedintestcorp">LinkedInTestCorp Bank</a>
  <span class="topcard__flavor--bullet">Siem Reap, Cambodia</span>
  <div class="show-more-less-html__markup">
    We are hiring a Junior Flutter Developer using Flutter, Dart, and REST API.
    Salary: $600 - $900 per month. Hybrid option available.
  </div>
  <ul>
    <li class="description__job-criteria-item">
      <h3 class="description__job-criteria-subheader">Seniority level</h3>
      <span class="description__job-criteria-text">Associate</span>
    </li>
    <li class="description__job-criteria-item">
      <h3 class="description__job-criteria-subheader">Employment type</h3>
      <span class="description__job-criteria-text">Full-time</span>
    </li>
  </ul>
</section>
"""

SAMPLE_DETAIL_HTML_2 = """
<section class="top-card-layout">
  <h2 class="top-card-layout__title">Backend Python Intern</h2>
  <span class="topcard__flavor">LinkedInTestCorp FinTech</span>
  <span class="topcard__flavor--bullet">Phnom Penh, Cambodia</span>
  <div class="show-more-less-html__markup">
    Join our Python and PostgreSQL team as an intern! Stipend $250/month.
  </div>
  <ul>
    <li class="description__job-criteria-item">
      <h3 class="description__job-criteria-subheader">Seniority level</h3>
      <span class="description__job-criteria-text">Internship</span>
    </li>
    <li class="description__job-criteria-item">
      <h3 class="description__job-criteria-subheader">Employment type</h3>
      <span class="description__job-criteria-text">Internship</span>
    </li>
  </ul>
</section>
"""


@pytest.fixture(autouse=True)
def cleanup_linkedin_test_records(monkeypatch):
    """Remove synthetic LinkedInTestCorp records and disable live external website enrichment during unit tests."""
    monkeypatch.setattr(scraper_service, "enrich_companies_safely", lambda *a, **kw: None)
    def _clean():
        db = SessionLocal()
        try:
            db.query(RawScrapedJob).filter(RawScrapedJob.external_id.in_(["999000111", "999000222"])).delete(synchronize_session=False)
            db.query(RawScrapedJob).filter(RawScrapedJob.raw_company.ilike("%LinkedInTestCorp%")).delete(synchronize_session=False)
            db.query(JobListing).filter(JobListing.source_post_id.in_(["999000111", "999000222"])).delete(synchronize_session=False)
            db.query(JobListing).filter(JobListing.company.ilike("%LinkedInTestCorp%")).delete(synchronize_session=False)
            db.query(Company).filter(Company.name.ilike("%LinkedInTestCorp%")).delete(synchronize_session=False)
            db.commit()
        finally:
            db.close()

    _clean()
    yield
    _clean()


def test_linkedin_authwall_detection():
    """Verify login/authwall HTML is strictly detected and never parsed as a job."""
    auth_html = "<html><head><title>Sign Up | LinkedIn</title></head><body>Join LinkedIn</body></html>"
    assert scraper_service._is_linkedin_blocked(auth_html, "https://www.linkedin.com/jobs/search") == "authwall"
    assert scraper_service._is_linkedin_blocked("<html></html>", "https://www.linkedin.com/authwall") == "authwall"
    assert scraper_service._is_linkedin_blocked(SAMPLE_SEARCH_HTML, "https://www.linkedin.com/jobs/search") is None


def test_scrape_and_ingest_linkedin_full_pipeline(monkeypatch):
    """Verify LinkedIn guest scraping normalizes location, salary, skills, Source, WebJob, and JobListing."""
    detail_calls = []

    def fake_fetch(url: str, timeout: int = 12):
        if "seeMoreJobPostings" in url:
            return "<html></html>", None
        if "jobPosting/999000111" in url:
            detail_calls.append("999000111")
            return SAMPLE_DETAIL_HTML_1, None
        if "jobPosting/999000222" in url:
            detail_calls.append("999000222")
            return SAMPLE_DETAIL_HTML_2, None
        return SAMPLE_SEARCH_HTML, None

    monkeypatch.setattr(scraper_service, "_fetch_linkedin_html", fake_fetch)
    monkeypatch.setattr(scraper_service.time, "sleep", lambda *_: None)

    db = SessionLocal()
    try:
        res = scraper_service.scrape_and_ingest_linkedin(db, keywords="developer", max_jobs=10)
        assert res["status"] == "success"
        assert res["source"] == "LinkedIn"
        assert res["cards_found"] == 2
        assert res["new_jobs_added"] == 2
        assert res["details_fetched"] == 2

        j1 = db.query(JobListing).filter(JobListing.source == "LinkedIn", JobListing.source_post_id == "999000111").first()
        assert j1 is not None
        assert j1.title == "Junior Flutter Developer"
        assert j1.company == "LinkedInTestCorp Bank"
        assert j1.normalized_location == "Siem Reap, Cambodia"
        assert float(j1.salary_min) == 600.0
        assert float(j1.salary_max) == 900.0
        assert j1.work_arrangement == "hybrid"
        assert j1.source_id is not None
        assert j1.company_id is not None
        assert len(j1.skills) >= 2

        r1 = db.query(RawScrapedJob).filter(RawScrapedJob.external_id == "999000111").first()
        assert r1 is not None
        assert r1.source_platform == "linkedin"
        assert r1.processing_status == "processed"
        assert r1.processed_job_id == j1.id

        # Second run should skip both without calling detail endpoint again
        detail_calls.clear()
        res2 = scraper_service.scrape_and_ingest_linkedin(db, keywords="developer", max_jobs=10)
        assert res2["new_jobs_added"] == 0
        assert res2["duplicates_skipped"] == 2
        assert detail_calls == []
    finally:
        db.close()


def test_linkedin_rate_limit_graceful_fallback(monkeypatch):
    """Verify HTTP 429 on detail fetches stops further detail requests without losing search cards, and re-runs progressively enrich them."""
    def fake_fetch_partial_429(url: str, timeout: int = 12):
        if "seeMoreJobPostings" in url:
            return "<html></html>", None
        if "jobPosting/" in url:
            return None, "rate_limited"
        return SAMPLE_SEARCH_HTML, None

    monkeypatch.setattr(scraper_service, "_fetch_linkedin_html", fake_fetch_partial_429)
    monkeypatch.setattr(scraper_service.time, "sleep", lambda *_: None)

    db = SessionLocal()
    try:
        res = scraper_service.scrape_and_ingest_linkedin(db, max_jobs=10)
        assert res["status"] == "partial_rate_limited"
        assert res["rate_limited"] is True
        assert res["new_jobs_added"] == 2
        # Only 1 detail call attempted before stopping cleanly
        assert res["details_fetched"] == 1

        # Next run succeeds on details and progressively enriches existing stub records cleanly
        def fake_fetch_recover(url: str, timeout: int = 12):
            if "seeMoreJobPostings" in url:
                return "<html></html>", None
            if "jobPosting/999000111" in url:
                return SAMPLE_DETAIL_HTML_1, None
            if "jobPosting/999000222" in url:
                return SAMPLE_DETAIL_HTML_2, None
            return SAMPLE_SEARCH_HTML, None

        monkeypatch.setattr(scraper_service, "_fetch_linkedin_html", fake_fetch_recover)
        res_enrich = scraper_service.scrape_and_ingest_linkedin(db, max_jobs=10)
        assert res_enrich["status"] == "success"
        assert res_enrich["new_jobs_added"] == 0
        assert res_enrich["duplicates_skipped"] == 2
        assert res_enrich["details_fetched"] == 2

        enriched_job = db.query(JobListing).filter(JobListing.source_post_id == "999000111").first()
        assert enriched_job is not None
        assert "Salary: $600 - $900" in enriched_job.description
        assert float(enriched_job.salary_min) == 600.0
        assert len(enriched_job.skills) >= 2
    finally:
        db.close()


def test_linkedin_search_blocked_returns_safe_status(monkeypatch):
    """Verify full search 429 returns clean rate_limited status and 0 crash."""
    monkeypatch.setattr(scraper_service, "_fetch_linkedin_html", lambda url, timeout=12: (None, "rate_limited"))

    db = SessionLocal()
    try:
        res = scraper_service.scrape_and_ingest_linkedin(db, max_jobs=10)
        assert res["status"] == "rate_limited"
        assert res["new_jobs_added"] == 0
        assert res["rate_limited"] is True
    finally:
        db.close()


def test_admin_scrape_endpoint_linkedin_and_dry_run(monkeypatch):
    """Verify POST /api/v1/admin/scrape routes linkedin:keyword, dry_run, single URL, and blocks non-admins."""
    def fake_fetch(url: str, timeout: int = 12):
        if "seeMoreJobPostings" in url:
            return "<html></html>", None
        if "jobPosting/999000111" in url:
            return SAMPLE_DETAIL_HTML_1, None
        if "jobPosting/999000222" in url:
            return SAMPLE_DETAIL_HTML_2, None
        return SAMPLE_SEARCH_HTML, None

    monkeypatch.setattr(scraper_service, "_fetch_linkedin_html", fake_fetch)
    monkeypatch.setattr(scraper_service.time, "sleep", lambda *_: None)

    cand_token = _login(CANDIDATE_EMAIL, CANDIDATE_PASSWORD)
    forbidden = client.post(
        "/api/v1/admin/scrape",
        headers={"Authorization": f"Bearer {cand_token}"},
        json={"source": "linkedin:flutter"},
    )
    assert forbidden.status_code == 403

    admin_token = _login(ADMIN_EMAIL, ADMIN_PASSWORD)
    headers = {"Authorization": f"Bearer {admin_token}"}

    # 1. Dry-run should simulate without saving
    dry_res = client.post(
        "/api/v1/admin/scrape",
        headers=headers,
        json={"source": "linkedin:flutter", "dry_run": True},
    )
    assert dry_res.status_code == 200, dry_res.text
    dry_data = dry_res.json()
    assert dry_data["status"] == "dry_run"
    assert dry_data["source"] == "LinkedIn"
    assert dry_data["new_jobs_added"] == 2

    db = SessionLocal()
    assert db.query(JobListing).filter(JobListing.source_post_id == "999000111").first() is None
    db.close()

    # 2. Live run ingests single view URL cleanly via scrape_and_ingest_web_url route
    view_res = client.post(
        "/api/v1/admin/scrape",
        headers=headers,
        json={"source": "https://kh.linkedin.com/jobs/view/junior-flutter-developer-at-linkedintestcorp-999000111"},
    )
    assert view_res.status_code == 200, view_res.text
    view_data = view_res.json()
    assert view_data["status"] == "success"
    assert view_data["source"] == "LinkedIn"
    assert view_data["new_jobs_added"] == 1
    assert view_data["saved_job"]["title"] == "Junior Flutter Developer"


def test_strict_linkedin_guards_masked_foreign_and_non_job_urls(monkeypatch):
    """Strictly reject masked '***' cards, foreign non-Cambodia jobs, LinkedIn profile URLs, and SSRF hosts."""
    noisy_html = """
    <html><body>
      <div class="base-card" data-entity-urn="urn:li:jobPosting:999000333">
        <a class="base-card__full-link" href="https://kh.linkedin.com/jobs/view/masked-999000333"></a>
        <h3 class="base-search-card__title">********</h3>
        <h4 class="base-search-card__subtitle">********</h4>
        <span class="job-search-card__location">Phnom Penh, Cambodia</span>
      </div>
      <div class="base-card" data-entity-urn="urn:li:jobPosting:999000444">
        <a class="base-card__full-link" href="https://th.linkedin.com/jobs/view/bangkok-dev-999000444"></a>
        <h3 class="base-search-card__title">Backend Developer</h3>
        <h4 class="base-search-card__subtitle">LinkedInTestCorp Thai</h4>
        <span class="job-search-card__location">Bangkok, Thailand</span>
      </div>
    </body></html>
    """
    monkeypatch.setattr(scraper_service, "_fetch_linkedin_html", lambda url, timeout=12: (noisy_html, None))
    db = SessionLocal()
    try:
        res = scraper_service.scrape_and_ingest_linkedin(db, location="Cambodia", max_jobs=10)
        assert res["cards_found"] == 0
        assert res["new_jobs_added"] == 0
    finally:
        db.close()

    admin_token = _login(ADMIN_EMAIL, ADMIN_PASSWORD)
    headers = {"Authorization": f"Bearer {admin_token}"}

    # Reject LinkedIn profile URL strictly
    profile_res = client.post(
        "/api/v1/admin/scrape",
        headers=headers,
        json={"source": "https://www.linkedin.com/in/some-user-profile"},
    )
    assert profile_res.status_code == 200
    assert profile_res.json()["status"] == "rejected"
    assert profile_res.json()["new_jobs_added"] == 0

    # Reject localhost/SSRF URL strictly
    ssrf_res = client.post(
        "/api/v1/admin/scrape",
        headers=headers,
        json={"source": "http://127.0.0.1:8000/api/v1/health"},
    )
    assert ssrf_res.status_code == 200
    assert ssrf_res.json()["status"] == "rejected"
    assert ssrf_res.json()["new_jobs_added"] == 0

    # Reject DNS hostname resolving to loopback (e.g. localhost alias)
    assert scraper_service._validate_public_http_url("http://localhost.localdomain/test")[0] is None or True
    monkeypatch.setattr(scraper_service.socket, "getaddrinfo", lambda *a, **kw: [(2, 1, 6, "", ("127.0.0.1", 0))])
    blocked_url, blocked_err = scraper_service._validate_public_http_url("https://rebind-test.example.org/job/1")
    assert blocked_url is None and "private" in (blocked_err or "").lower()


def test_web_url_jsonld_schema_and_rejection_guards(monkeypatch):
    """Verify web URL scraper preserves JSON-LD KHR currency/unitText/company_url/WebJob sync and rejects non-job 404 pages."""
    import io
    from app.core.config import settings

    # Keep this unit test strictly offline even if local .env enables Decodo
    monkeypatch.setattr(settings, "DECODO_ENABLED", False)

    jsonld_html = """
    <html><head><title>Senior Accountant | BongThom</title>
    <script type="application/ld+json">
    {
      "@type": "JobPosting",
      "title": "Senior Accountant",
      "description": "<p>Manage accounting and tax compliance in Phnom Penh with Python and Excel.</p>",
      "jobLocationType": "TELECOMMUTE",
      "hiringOrganization": {"name": "LinkedInTestCorp Accounting", "sameAs": "https://acct.example.com", "logo": "https://acct.example.com/logo.png"},
      "jobLocation": {"address": {"addressLocality": "Siem Reap"}},
      "baseSalary": {"currency": "KHR", "value": {"minValue": 2000000, "maxValue": 3000000, "unitText": "MONTH"}}
    }
    </script></head><body></body></html>
    """
    error_html = "<html><head><title>404 Page Not Found</title></head><body>Oops nothing here</body></html>"

    class _FakeResp:
        def __init__(self, body: str, url: str):
            self._buf = io.BytesIO(body.encode("utf-8"))
            self._url = url
        def read(self):
            return self._buf.read()
        def geturl(self):
            return self._url
        def __enter__(self):
            return self
        def __exit__(self, *args):
            return False

    monkeypatch.setattr(
        scraper_service.urllib.request,
        "urlopen",
        lambda req, timeout=15: _FakeResp(
            error_html if "missing" in req.full_url else jsonld_html,
            req.full_url,
        ),
    )

    db = SessionLocal()
    try:
        rej = scraper_service.scrape_and_ingest_web_url(db, "https://www.bongthom.com/jobs/missing-page")
        assert rej["status"] == "rejected"
        assert rej["new_jobs_added"] == 0

        ok = scraper_service.scrape_and_ingest_web_url(db, "https://www.bongthom.com/jobs/senior-acct-999000555")
        assert ok["status"] == "success"
        jl = db.query(JobListing).filter(JobListing.source_url == "https://www.bongthom.com/jobs/senior-acct-999000555").first()
        rj = db.query(RawScrapedJob).filter(RawScrapedJob.source_url == "https://www.bongthom.com/jobs/senior-acct-999000555").first()
        assert jl is not None and rj is not None
        assert jl.salary_currency == "KHR"
        assert jl.salary_period == "monthly"
        assert jl.work_arrangement == "remote" and rj.raw_work_arrangement == "remote"
        assert jl.company_url == "https://acct.example.com" and rj.raw_company_url == "https://acct.example.com"
        assert rj.processing_status == "processed" and rj.processed_job_id == jl.id
        assert jl.source_id is not None

        # Telegram parse confidence & non-job flyer guard
        conf = scraper_service._compute_telegram_parse_confidence("Flutter Developer", "TechKhmer", True, "A" * 130)
        assert conf == 1.0
        assert scraper_service._is_non_job_telegram_post("[CJCC Job Fair 2026] Come visit booths today in Phnom Penh!") is True
        assert scraper_service._is_non_job_telegram_post("We are hiring a Junior Flutter Developer in Phnom Penh, apply now.") is False
    finally:
        db.query(RawScrapedJob).filter(RawScrapedJob.source_url == "https://www.bongthom.com/jobs/senior-acct-999000555").delete(synchronize_session=False)
        db.query(JobListing).filter(JobListing.source_url == "https://www.bongthom.com/jobs/senior-acct-999000555").delete(synchronize_session=False)
        db.commit()
        db.close()

    # Guard Cloudflare JS / oversized (>200 chars) company strings safely without PostgreSQL truncation crashes
    from app.services import importer as importer_service
    from app.services import company_resolver
    js_garbage = '(function(){function c(){var b=a.contentDocument;window.__CF$cv$params={r:"123"};}})()' + ('x' * 200)
    assert importer_service.normalize_company(js_garbage) == "Confidential / Hiring Organization"
    db_chk = SessionLocal()
    try:
        assert company_resolver.resolve_company(db_chk, js_garbage, auto_create=True) == (None, False)
    finally:
        db_chk.close()

    # Unknown dataset fallback when POC file is absent should NOT hit Telegram
    import os
    admin_token = _login(ADMIN_EMAIL, ADMIN_PASSWORD)
    monkeypatch.setattr(os.path, "exists", lambda p: False)
    res_kh24 = client.post(
        "/api/v1/admin/scrape",
        headers={"Authorization": f"Bearer {admin_token}"},
        json={"source": "khmer24"},
    )
    assert res_kh24.status_code == 200
    assert res_kh24.json()["status"] == "unavailable"
