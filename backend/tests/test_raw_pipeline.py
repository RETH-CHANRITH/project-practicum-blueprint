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
from app.pipeline.tools.raw_hash import compute_raw_content_hash, normalize_source_platform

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

    # Seed at least one raw row so EP-29 total >= 1 is self-contained on a fresh DB
    db = SessionLocal()
    try:
        if db.query(RawScrapedJob).count() == 0:
            raw_text = "Hiring Junior Backend Engineer in Phnom Penh with Python and FastAPI."
            db.add(
                RawScrapedJob(
                    source_platform="telegram",
                    source_name="Telegram",
                    external_id="rbac_seed_1",
                    source_url="https://t.me/test/rbac_seed_1",
                    raw_text=raw_text,
                    content_hash=compute_raw_content_hash("telegram", "rbac_seed_1", "https://t.me/test/rbac_seed_1", raw_text),
                    processing_status="pending",
                )
            )
            db.commit()
    finally:
        db.close()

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
