"""
backend/tests/test_raw_pipeline.py
==================================
Strict tests verifying the Bronze (`raw_scraped_jobs`) -> Gold (`job_listings`)
2-stage ETL pipeline, PostgreSQL CHECK invariants, Stage 2 quality gates,
idempotent staging, lineage tracking, and Admin API RBAC (EP-29, EP-30).
"""

from unittest.mock import MagicMock, patch
import pytest
from fastapi.testclient import TestClient
from sqlalchemy.exc import IntegrityError

from main import app
from app.core.database import SessionLocal
from app.models.models import Company, JobListing, RawScrapedJob
from app.services.job_classifier import classify_job
from app.services.job_cleaner import (
    clean_company_name,
    clean_job_title,
    is_non_job_post,
    recover_title_from_description,
)
from app.services.raw_processor import process_pending_raw_jobs
from app.services.raw_staging import (
    compute_raw_content_hash,
    mark_raw_job_failed,
    mark_raw_job_processed,
    mark_raw_job_rejected,
    normalize_source_platform,
    stage_raw_job,
)
from app.services.scraper import scrape_and_ingest_web_url

client = TestClient(app)

ADMIN_EMAIL = "admin@jobmatch.com"
ADMIN_PASSWORD = "AdminPassword123!"
CANDIDATE_EMAIL = "dara@example.com"
CANDIDATE_PASSWORD = "Password123!"

TEST_MARKER = "__RAW_PIPELINE_TEST__"


def _login(email: str, password: str) -> str:
    res = client.post("/api/v1/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.text
    return res.json()["access_token"]


@pytest.fixture(autouse=True)
def cleanup_raw_pipeline_test_records():
    """Ensure synthetic test rows never pollute live PostgreSQL."""
    def _clean():
        db = SessionLocal()
        try:
            db.query(RawScrapedJob).filter(
                (RawScrapedJob.source_name.ilike(f"%{TEST_MARKER}%"))
                | (RawScrapedJob.source_url.ilike(f"%{TEST_MARKER}%"))
                | (RawScrapedJob.raw_company.ilike(f"%{TEST_MARKER}%"))
            ).delete(synchronize_session=False)
            db.query(JobListing).filter(
                (JobListing.company.ilike(f"%{TEST_MARKER}%"))
                | (JobListing.source_url.ilike(f"%{TEST_MARKER}%"))
            ).delete(synchronize_session=False)
            db.query(Company).filter(
                Company.name.ilike(f"%{TEST_MARKER}%")
            ).delete(synchronize_session=False)
            db.commit()
        finally:
            db.close()

    _clean()
    yield
    _clean()


def test_db_check_constraints_enforce_strict_invariants():
    """PostgreSQL CHECK constraints must reject invalid status, invalid platform,
    processed without processed_job_id, and rejected without rejection_reason."""
    db = SessionLocal()
    try:
        # 1. Invalid processing_status
        with pytest.raises(IntegrityError):
            with db.begin_nested():
                db.add(RawScrapedJob(
                    source_platform="telegram",
                    source_name=f"ch_{TEST_MARKER}",
                    raw_text="Valid body text for constraint check",
                    content_hash=f"bad_status_{TEST_MARKER}".ljust(64, "0")[:64],
                    processing_status="invalid_status",
                ))
                db.flush()

        # 2. Invalid source_platform
        with pytest.raises(IntegrityError):
            with db.begin_nested():
                db.add(RawScrapedJob(
                    source_platform="tiktok",
                    source_name=f"ch_{TEST_MARKER}",
                    raw_text="Valid body text for platform constraint check",
                    content_hash=f"bad_plat_{TEST_MARKER}".ljust(64, "0")[:64],
                    processing_status="pending",
                ))
                db.flush()

        # 3. processed status WITHOUT processed_job_id violates lineage invariant
        with pytest.raises(IntegrityError):
            with db.begin_nested():
                db.add(RawScrapedJob(
                    source_platform="telegram",
                    source_name=f"ch_{TEST_MARKER}",
                    raw_text="Valid body text for lineage check",
                    content_hash=f"bad_lin_{TEST_MARKER}".ljust(64, "0")[:64],
                    processing_status="processed",
                    processed_job_id=None,
                ))
                db.flush()

        # 4. rejected status WITHOUT rejection_reason violates audit invariant
        with pytest.raises(IntegrityError):
            with db.begin_nested():
                db.add(RawScrapedJob(
                    source_platform="web",
                    source_name=f"ch_{TEST_MARKER}",
                    raw_text="Valid body text for audit check",
                    content_hash=f"bad_aud_{TEST_MARKER}".ljust(64, "0")[:64],
                    processing_status="rejected",
                    rejection_reason=None,
                ))
                db.flush()
    finally:
        db.rollback()
        db.close()


def test_stage1_idempotency_and_stage2_clean_vs_reject_vs_duplicate():
    """Verify Stage 1 lands untouched pending rows and Stage 2 strictly separates
    clean jobs (-> job_listings), duplicates, and rejected non-jobs/stubs."""
    db = SessionLocal()
    try:
        clean_raw_text = (
            f"{TEST_MARKER} Tech Cambodia is urgently hiring a Senior Backend Python Developer "
            "in Phnom Penh. Requirements: Python, FastAPI, PostgreSQL, Docker, REST API. "
            "Salary: $1200 - $1800 per month. Send CV to hr@rawpipelinetest.com.kh."
        )
        # Stage 1: valid job (first time -> new, second time -> idempotent same row)
        raw1, is_new1 = stage_raw_job(
            db,
            source_platform="bongthom",
            source_name=f"BongThom_{TEST_MARKER}",
            external_id=f"bt_{TEST_MARKER}_1",
            source_url=f"https://www.bongthom.com/job/{TEST_MARKER}-1",
            raw_title=f"URGENT! Senior Backend Python Developer with {TEST_MARKER} Tech Cambodia",
            raw_company="Cambodia Hiring Organization",
            raw_location="Phnom Penh",
            raw_salary="$1200 - $1800 / month",
            raw_text=clean_raw_text,
        )
        assert is_new1 is True
        assert raw1.processing_status == "pending"
        assert raw1.processed_job_id is None

        raw1_again, is_new1_again = stage_raw_job(
            db,
            source_platform="bongthom",
            source_name=f"BongThom_{TEST_MARKER}",
            external_id=f"bt_{TEST_MARKER}_1",
            source_url=f"https://www.bongthom.com/job/{TEST_MARKER}-1",
            raw_title="MUTATED TITLE SHOULD BE IGNORED",
            raw_text=clean_raw_text,
        )
        assert is_new1_again is False
        assert raw1_again.id == raw1.id
        assert "URGENT!" in raw1_again.raw_title  # raw row remained immutable

        # Stage 1: stub description -> must be rejected by Stage 2
        raw_stub, _ = stage_raw_job(
            db,
            source_platform="telegram",
            source_name=f"TG_{TEST_MARKER}",
            external_id=f"tg_{TEST_MARKER}_stub",
            raw_title="Short Post",
            raw_text="Hiring now! Call 012345678.",
        )

        # Stage 1: duplicate of raw1 from a different source_url -> must be marked duplicate
        raw_dup, _ = stage_raw_job(
            db,
            source_platform="telegram",
            source_name=f"TG_{TEST_MARKER}",
            external_id=f"tg_{TEST_MARKER}_dup",
            source_url=f"https://t.me/test/{TEST_MARKER}_dup",
            raw_title="Senior Backend Python Developer",
            raw_company=f"{TEST_MARKER} Tech Cambodia",
            raw_location="Phnom Penh",
            raw_text=clean_raw_text + " Apply today!",
        )
        db.commit()

        # Run Stage 2 processor on pending rows
        res = process_pending_raw_jobs(db, limit=50)
        assert res["status"] == "completed"
        assert res["scanned"] >= 3
        assert res["processed"] >= 1
        assert res["rejected"] >= 1
        assert res["duplicates"] >= 1

        db.refresh(raw1)
        db.refresh(raw_stub)
        db.refresh(raw_dup)

        # Verify clean job landed in job_listings with strict lineage
        assert raw1.processing_status == "processed"
        assert raw1.processed_job_id is not None
        assert raw1.processed_at is not None

        clean_job = db.query(JobListing).filter(JobListing.id == raw1.processed_job_id).first()
        assert clean_job is not None
        assert "URGENT" not in clean_job.title
        assert clean_job.company == f"{TEST_MARKER} Tech Cambodia"
        assert float(clean_job.salary_min) == 1200.0
        assert float(clean_job.salary_max) == 1800.0

        # Verify stub was rejected and NEVER entered job_listings
        assert raw_stub.processing_status == "rejected"
        assert raw_stub.processed_job_id is None
        assert raw_stub.rejection_reason == "stub_description"

        # Verify duplicate linked back to clean job
        assert raw_dup.processing_status == "duplicate"
        assert raw_dup.processed_job_id is not None
    finally:
        db.close()


def test_admin_raw_jobs_endpoints_and_rbac():
    """Verify EP-29 (GET /admin/raw-jobs) and EP-30 (POST /admin/raw-jobs/process)
    enforce admin RBAC and return strict schema payloads."""
    cand_token = _login(CANDIDATE_EMAIL, CANDIDATE_PASSWORD)
    admin_token = _login(ADMIN_EMAIL, ADMIN_PASSWORD)

    # Candidate must receive 403 Forbidden
    r_cand_get = client.get(
        "/api/v1/admin/raw-jobs",
        headers={"Authorization": f"Bearer {cand_token}"},
    )
    assert r_cand_get.status_code == 403

    r_cand_post = client.post(
        "/api/v1/admin/raw-jobs/process",
        json={"limit": 5},
        headers={"Authorization": f"Bearer {cand_token}"},
    )
    assert r_cand_post.status_code == 403

    # Admin receives 200 with counts_by_status and items
    r_admin_get = client.get(
        "/api/v1/admin/raw-jobs?limit=5",
        headers={"Authorization": f"Bearer {admin_token}"},
    )
    assert r_admin_get.status_code == 200, r_admin_get.text
    body = r_admin_get.json()
    assert body["total"] >= 1
    assert set(body["counts_by_status"].keys()) == {
        "pending", "processed", "duplicate", "rejected", "failed"
    }
    assert isinstance(body["items"], list)

    # Admin can invoke Stage 2 processor endpoint
    r_admin_post = client.post(
        "/api/v1/admin/raw-jobs/process",
        json={"limit": 10},
        headers={"Authorization": f"Bearer {admin_token}"},
    )
    assert r_admin_post.status_code == 200, r_admin_post.text
    proc = r_admin_post.json()
    assert proc["status"] == "completed"
    assert proc["failed"] == 0


def test_jobnet_cleaner_and_classifier_hardening():
    """Verify province/urgent title cleaning, company suffix cleaning, and accurate classification."""
    assert clean_job_title("IT Supervisor ( Urgent) in Kratie") == "IT Supervisor"
    assert clean_job_title("Production Manager in Svay Rieng") == "Production Manager"
    assert clean_job_title("URGENT! Senior Backend Developer in Battambang") == "Senior Backend Developer"

    assert clean_company_name("Phillip Bank, \r\n ") == "Phillip Bank"
    assert clean_company_name("Phillip Bank, Doun Penh | Phnom Penh") == "Phillip Bank"
    assert clean_company_name("KB PRASAC Bank, Chamkar Mon | Phnom Penh") == "KB PRASAC Bank"
    assert clean_company_name("K.P CEMENT INDUSTRY CO., LTD") == "K.P CEMENT INDUSTRY CO., LTD"

    dw = classify_job(
        title="Data Warehouse Administration Officer",
        description="Manage enterprise SQL data warehouse, ETL jobs, and database performance.",
        company="KB PRASAC Bank",
    )
    assert dw["job_category"] == "Information Technology"
    assert dw["job_subcategory"] == "Data Analysis"

    bm = classify_job(
        title="Branch Manager",
        description="Lead retail banking branch operations, loan growth, and client relationships.",
        company="Phillip Bank",
    )
    assert bm["job_category"] == "Banking"

    dep = classify_job(
        title="Senior Deposit Support Officer",
        description="Support branch deposit operations and banking reconciliation systems.",
        company="KB PRASAC Bank",
    )
    assert dep["job_category"] == "Banking"

    pm = classify_job(
        title="Production Manager",
        description="Oversee factory manufacturing line efficiency, quality control, and plant operations.",
        company="Cambodia Hiring Organization",
    )
    assert pm["job_category"] == "Engineering"


def test_stage1_only_web_scrape_decoupled_from_stage2():
    """Verify process_immediately=False lands strictly in raw_scraped_jobs (pending)
    with 0 writes to job_listings, and Stage 2 promotes cleanly with verified lineage."""
    sample_url = f"https://www.jobnet.com.kh/jobs/detail/{TEST_MARKER.lower()}-991"
    fake_html = f"""
    <html><head>
    <script type="application/ld+json">
    {{
      "@context": "https://schema.org/",
      "@type": "JobPosting",
      "title": "Data Warehouse Administration Officer ( Urgent) in Kratie",
      "description": "<p>{TEST_MARKER} Bank is hiring a Data Warehouse Administration Officer to manage SQL, ETL pipelines, Python scripts, and PostgreSQL analytics in Phnom Penh. Salary $1,400 - $2,000 per month.</p>",
      "hiringOrganization": {{
        "@type": "Organization",
        "name": "{TEST_MARKER} Bank, Chamkar Mon | Phnom Penh"
      }},
      "jobLocation": {{
        "@type": "Place",
        "address": {{
          "@type": "PostalAddress",
          "addressLocality": "Phnom Penh",
          "addressCountry": "KH"
        }}
      }},
      "employmentType": "FULL_TIME"
    }}
    </script>
    </head><body></body></html>
    """.encode("utf-8")

    mock_resp = MagicMock()
    mock_resp.__enter__.return_value.read.return_value = fake_html

    db = SessionLocal()
    try:
        before_gold_count = db.query(JobListing).count()

        with patch("app.services.scraper.urllib.request.urlopen", return_value=mock_resp), \
             patch("app.services.scraper._validate_public_http_url", return_value=(sample_url, None)):
            res = scrape_and_ingest_web_url(
                db,
                sample_url,
                run_enrichment=False,
                process_immediately=False,
            )

        assert res["status"] == "staged_pending"
        assert res["new_jobs_added"] == 0
        assert res["staged_pending"] == 1
        assert db.query(JobListing).count() == before_gold_count

        raw_row = db.query(RawScrapedJob).filter(RawScrapedJob.source_url == sample_url).first()
        assert raw_row is not None
        assert raw_row.processing_status == "pending"
        assert raw_row.processed_job_id is None

        # Stage 2 promotes the staged pending row into clean master job_listings
        stage2 = process_pending_raw_jobs(db, limit=25)
        assert stage2["status"] == "completed"
        assert stage2["processed"] >= 1
        assert stage2["failed"] == 0

        db.refresh(raw_row)
        assert raw_row.processing_status == "processed"
        assert raw_row.processed_job_id is not None

        gold_job = db.query(JobListing).filter(JobListing.id == raw_row.processed_job_id).first()
        assert gold_job is not None
        assert gold_job.title == "Data Warehouse Administration Officer"
        assert gold_job.company == f"{TEST_MARKER} Bank"
        assert gold_job.job_category == "Information Technology"
        assert gold_job.job_subcategory == "Data Analysis"
    finally:
        db.close()


@pytest.mark.parametrize(
    "raw_platform,expected",
    [
        ("telegram", "telegram"),
        ("Telegram Channel", "telegram"),
        ("bongthom", "bongthom"),
        ("BongThom.com", "bongthom"),
        ("linkedin", "linkedin"),
        ("JobNet.com.kh", "jobnet"),
        ("khmer24", "khmer24"),
        ("cambojob", "cambojob"),
        ("custom_career_site", "web"),
    ],
)
def test_normalize_source_platform_mapping(raw_platform, expected):
    """Verify every platform label normalizes to one of the 7 DB-allowed enum values."""
    assert normalize_source_platform(raw_platform) == expected


def test_compute_raw_content_hash_determinism_and_whitespace_invariance():
    """Verify SHA-256 content hash is 64 hex chars, deterministic, and trims outer whitespace."""
    h1 = compute_raw_content_hash("telegram", "msg_1", "https://t.me/ch1/1", "  Hiring now in Phnom Penh  ")
    h2 = compute_raw_content_hash("Telegram Channel", " msg_1 ", "https://t.me/ch1/1", "Hiring now in Phnom Penh")
    h3 = compute_raw_content_hash("telegram", "msg_2", "https://t.me/ch1/2", "Hiring now in Phnom Penh")
    assert len(h1) == 64
    assert h1 == h2
    assert h1 != h3


def test_db_check_constraint_rejects_blank_raw_text_and_duplicate_hash():
    """PostgreSQL must reject whitespace-only raw_text and duplicate content_hash rows."""
    db = SessionLocal()
    try:
        with pytest.raises(IntegrityError):
            with db.begin_nested():
                db.add(RawScrapedJob(
                    source_platform="telegram",
                    source_name=f"blank_{TEST_MARKER}",
                    raw_text="     ",
                    content_hash=f"blank_txt_{TEST_MARKER}".ljust(64, "0")[:64],
                    processing_status="pending",
                ))
                db.flush()

        dup_hash = f"dup_hash_{TEST_MARKER}".ljust(64, "a")[:64]
        db.add(RawScrapedJob(
            source_platform="web",
            source_name=f"dup1_{TEST_MARKER}",
            raw_text="Valid first raw job body text for uniqueness check.",
            content_hash=dup_hash,
            processing_status="pending",
        ))
        db.flush()

        with pytest.raises(IntegrityError):
            with db.begin_nested():
                db.add(RawScrapedJob(
                    source_platform="web",
                    source_name=f"dup2_{TEST_MARKER}",
                    raw_text="Valid second raw job body text colliding on content_hash.",
                    content_hash=dup_hash,
                    processing_status="pending",
                ))
                db.flush()
    finally:
        db.rollback()
        db.close()


@pytest.mark.parametrize(
    "title,company,description,should_reject",
    [
        ("Volunteer Event Coordinator", "Youth NGO", "Join as an unpaid volunteer.", True),
        ("General Staff", "Local Firm", "Contact office for more details.", True),
        ("Software Engineer", "Phnom", "Broken company fragment test.", True),
        ("HR", "Valid Company", "Title shorter than 3 chars.", True),
        ("Senior Python Developer", "Tech Cambodia", "Build FastAPI and PostgreSQL backend APIs in Phnom Penh.", False),
    ],
)
def test_quality_gate_is_non_job_post_matrix(title, company, description, should_reject):
    """Verify Stage 2 quality gate blocks volunteers, generic placeholders, broken companies, and tiny titles."""
    flagged, reason = is_non_job_post(title, company, description)
    assert flagged is should_reject
    if should_reject:
        assert reason != ""


@pytest.mark.parametrize(
    "description,expected_title",
    [
        ("Our law firm is currently recruiting: Legal Assistants to join our Phnom Penh team.", "Legal Assistant"),
        ("Position: Senior Mobile Developer with Flutter and Dart skills.", "Senior Mobile Developer"),
        ("We are currently hiring a Junior Accountant for our branch.", "Junior Accountant"),
    ],
)
def test_recover_title_from_description_cases(description, expected_title):
    """Verify Stage 2 recovers real roles from descriptions when raw title is generic."""
    recovered = recover_title_from_description(description)
    assert recovered is not None
    assert expected_title.lower() in recovered.lower()


def test_raw_staging_status_transitions_preserve_processed_and_audit_failures():
    """Verify mark_raw_job_processed preserves 'processed' on rescrape of same job,
    marks 'duplicate' on a second raw row, and records rejected/failed reasons cleanly."""
    db = SessionLocal()
    try:
        job = JobListing(
            title="Pipeline Transition Engineer",
            company=f"{TEST_MARKER} Transitions Co",
            location="Phnom Penh",
            normalized_location="Phnom Penh, Cambodia",
            description="Testing strict status transitions in raw_staging.",
            source="Web",
            source_url=f"https://example.com/jobs/{TEST_MARKER}-trans",
        )
        db.add(job)
        db.flush()

        raw_a, _ = stage_raw_job(
            db,
            source_platform="web",
            source_name=f"Trans_{TEST_MARKER}",
            raw_title="Pipeline Transition Engineer",
            raw_text="Full description for transition test A.",
        )
        mark_raw_job_processed(db, raw_a, job_id=job.id, is_duplicate=False)
        assert raw_a.processing_status == "processed"
        assert raw_a.processed_job_id == job.id

        # Rescraping the same canonical job must NOT downgrade 'processed' to 'duplicate'
        mark_raw_job_processed(db, raw_a, job_id=job.id, is_duplicate=True)
        assert raw_a.processing_status == "processed"

        # A distinct raw row mapping to the same job becomes 'duplicate'
        raw_b, _ = stage_raw_job(
            db,
            source_platform="telegram",
            source_name=f"Trans_{TEST_MARKER}",
            raw_title="Pipeline Transition Engineer Repost",
            raw_text="Full description for transition test B repost.",
        )
        mark_raw_job_processed(db, raw_b, job_id=job.id, is_duplicate=True)
        assert raw_b.processing_status == "duplicate"
        assert raw_b.processed_job_id == job.id

        # Rejected and failed helpers record reasons
        raw_c, _ = stage_raw_job(
            db,
            source_platform="telegram",
            source_name=f"Trans_{TEST_MARKER}",
            raw_title="Volunteer",
            raw_text="Volunteer event announcement.",
        )
        mark_raw_job_rejected(db, raw_c, reason="volunteer_title")
        assert raw_c.processing_status == "rejected"
        assert raw_c.rejection_reason == "volunteer_title"

        raw_d, _ = stage_raw_job(
            db,
            source_platform="web",
            source_name=f"Trans_{TEST_MARKER}",
            raw_title="Error Case",
            raw_text="Simulated transient parser failure.",
        )
        mark_raw_job_failed(db, raw_d, error="simulated_parse_error")
        assert raw_d.processing_status == "failed"
        assert "simulated_parse_error" in (raw_d.rejection_reason or "")
    finally:
        db.rollback()
        db.close()


def test_stage2_rejects_volunteer_and_generic_posts_without_polluting_gold():
    """Verify Stage 2 blocks volunteer and generic-title raw posts from ever entering job_listings."""
    db = SessionLocal()
    try:
        before_gold = db.query(JobListing).count()
        raw_vol, _ = stage_raw_job(
            db,
            source_platform="telegram",
            source_name=f"Vol_{TEST_MARKER}",
            raw_title="Event Volunteer",
            raw_company=f"{TEST_MARKER} Youth Org",
            raw_text=(
                "We are looking for enthusiastic volunteers to help organize our weekend community "
                "charity event in Phnom Penh. Certificate and lunch provided."
            ),
        )
        db.commit()

        res = process_pending_raw_jobs(db, limit=25)
        assert res["status"] == "completed"
        assert res["rejected"] >= 1
        assert db.query(JobListing).count() == before_gold

        db.refresh(raw_vol)
        assert raw_vol.processing_status == "rejected"
        assert raw_vol.processed_job_id is None
        assert raw_vol.rejection_reason is not None
    finally:
        db.close()


def test_admin_raw_jobs_unauthenticated_and_filters():
    """Verify EP-29 and EP-30 reject unauthenticated callers (401) and support status/platform filters."""
    assert client.get("/api/v1/admin/raw-jobs").status_code == 401
    assert client.post("/api/v1/admin/raw-jobs/process", json={"limit": 5}).status_code == 401

    admin_token = _login(ADMIN_EMAIL, ADMIN_PASSWORD)
    headers = {"Authorization": f"Bearer {admin_token}"}

    r_proc = client.get("/api/v1/admin/raw-jobs?status=processed&limit=3&offset=0", headers=headers)
    assert r_proc.status_code == 200
    proc_body = r_proc.json()
    assert len(proc_body["items"]) <= 3
    for item in proc_body["items"]:
        assert item["processing_status"] == "processed"
        assert item["processed_job_id"] is not None

    r_rej = client.get("/api/v1/admin/raw-jobs?status=rejected&limit=3", headers=headers)
    assert r_rej.status_code == 200
    for item in r_rej.json()["items"]:
        assert item["processing_status"] == "rejected"
        assert item["rejection_reason"] is not None

    r_plat = client.get("/api/v1/admin/raw-jobs?source_platform=linkedin&limit=3", headers=headers)
    assert r_plat.status_code == 200
    for item in r_plat.json()["items"]:
        assert item["source_platform"] == "linkedin"


@pytest.mark.parametrize(
    "status_filter",
    ["pending", "processed", "duplicate", "rejected", "failed"],
)
def test_admin_raw_jobs_every_status_filter_valid(status_filter):
    """Verify EP-29 supports filtering by every valid processing_status enum value."""
    admin_token = _login(ADMIN_EMAIL, ADMIN_PASSWORD)
    res = client.get(
        f"/api/v1/admin/raw-jobs?status={status_filter}&limit=5",
        headers={"Authorization": f"Bearer {admin_token}"},
    )
    assert res.status_code == 200
    body = res.json()
    for item in body["items"]:
        assert item["processing_status"] == status_filter


@pytest.mark.parametrize(
    "platform_filter",
    ["telegram", "bongthom", "linkedin", "jobnet", "web"],
)
def test_admin_raw_jobs_every_platform_filter_valid(platform_filter):
    """Verify EP-29 supports filtering by every major source_platform value."""
    admin_token = _login(ADMIN_EMAIL, ADMIN_PASSWORD)
    res = client.get(
        f"/api/v1/admin/raw-jobs?source_platform={platform_filter}&limit=5",
        headers={"Authorization": f"Bearer {admin_token}"},
    )
    assert res.status_code == 200
    body = res.json()
    for item in body["items"]:
        assert item["source_platform"] == platform_filter
