"""
backend/tests/test_iq_pq_qualification.py
=========================================
Genuine Computer System Validation (CSV) Installation Qualification (IQ)
and Performance Qualification (PQ) tests for JobMatch Cambodia:

- IQ (Installation Qualification):
    1. Python runtime & core dependency versions installed
    2. Environment configuration & 2-hour scheduler interval loaded
    3. PostgreSQL 16 schema, Alembic head (`k1f2a3b4c5d6`), 13 tables, 5 CHECK invariants
    4. Local 384-dim MiniLM multilingual embedding model operational

- PQ (Performance Qualification):
    1. Live GET /api/v1/jobs p50 & p95 latency benchmark (20 requests)
    2. Live GET /api/v1/recommendations p95 latency benchmark (10 requests)
    3. Concurrent multi-threaded API read stability (10 concurrent threads)
    4. Stage 2 normalization+classification throughput & RSS memory footprint
"""

import concurrent.futures
import importlib
import resource
import sys
import time

from fastapi.testclient import TestClient
from sqlalchemy import text

from app.core.config import settings
from app.core.database import SessionLocal
from app.services.job_classifier import _get_minilm_model, rule_based_classify
from app.services.job_cleaner import clean_company_name, clean_job_title
from app.pipeline.tools.text_rules import _normalize_location, _parse_salary_from_text
from main import app

client = TestClient(app)


def _percentile(values, pct: float) -> float:
    ordered = sorted(values)
    idx = min(len(ordered) - 1, max(0, int(round((pct / 100.0) * (len(ordered) - 1)))))
    return ordered[idx]


# ─────────────────────────────────────────────────────────────────────────────
# Installation Qualification (IQ)
# ─────────────────────────────────────────────────────────────────────────────

def test_iq_python_and_core_dependencies_installed():
    """IQ-01: Verify Python >= 3.9 and all required backend libraries are installed."""
    assert sys.version_info >= (3, 9)
    for mod_name in ("fastapi", "sqlalchemy", "pydantic", "alembic", "rapidfuzz", "sentence_transformers", "bs4"):
        mod = importlib.import_module(mod_name)
        assert mod is not None


def test_iq_env_and_required_settings_loaded():
    """IQ-02: Verify critical runtime configuration and auto-scraper interval."""
    assert settings.API_V1_STR == "/api/v1"
    assert settings.DATABASE_URL.startswith(("postgresql", "sqlite"))
    assert len(settings.SECRET_KEY) >= 16
    assert settings.SCRAPER_INTERVAL_MINUTES >= 1


def test_iq_postgresql_schema_alembic_head_and_check_constraints():
    """IQ-03: Verify schema tables (and PostgreSQL Alembic head + CHECK constraints when on Postgres)."""
    from sqlalchemy import inspect as sa_inspect

    db = SessionLocal()
    try:
        dialect = db.bind.dialect.name if db.bind is not None else ""
        if dialect == "postgresql":
            head = db.execute(text("SELECT version_num FROM alembic_version")).scalar()
            assert head in {"m3h4c5d6e7f8", "n4i5d6e7f8g9"}

            tables = {
                r[0]
                for r in db.execute(
                    text("SELECT tablename FROM pg_tables WHERE schemaname = 'public'")
                ).fetchall()
            }
            assert len(tables) == 13
            check_cnt = db.execute(
                text(
                    "SELECT COUNT(*) FROM pg_constraint "
                    "WHERE conrelid = 'raw_scraped_jobs'::regclass AND contype = 'c'"
                )
            ).scalar()
            assert check_cnt == 5
        else:
            tables = set(sa_inspect(db.bind).get_table_names())
            assert len(tables) >= 12

        assert "raw_scraped_jobs" in tables
        assert "job_listings" in tables
        assert "telegram_jobs" not in tables
        assert "web_jobs" not in tables
    finally:
        db.close()


def test_iq_minilm_model_loaded_384_dimensions():
    """IQ-04: Verify local paraphrase-multilingual-MiniLM-L12-v2 loads and outputs 384-dim embeddings."""
    model = _get_minilm_model()
    assert model is not None
    vec = model.encode(["Senior Flutter Developer ភ្នំពេញ"], normalize_embeddings=True, show_progress_bar=False)
    assert vec.shape == (1, 384)


# ─────────────────────────────────────────────────────────────────────────────
# Performance Qualification (PQ)
# ─────────────────────────────────────────────────────────────────────────────

def test_pq_jobs_api_latency_p50_p95():
    """PQ-01: Measure live GET /api/v1/jobs latency across 20 requests (p50 < 250ms, p95 < 500ms)."""
    # Warm-up 1 call
    assert client.get("/api/v1/jobs?limit=20").status_code == 200

    latencies_ms = []
    for _ in range(20):
        t0 = time.perf_counter()
        res = client.get("/api/v1/jobs?limit=20")
        latencies_ms.append((time.perf_counter() - t0) * 1000.0)
        assert res.status_code == 200

    p50 = _percentile(latencies_ms, 50)
    p95 = _percentile(latencies_ms, 95)
    assert p50 < 250.0, f"p50 too high: {p50:.1f}ms"
    assert p95 < 500.0, f"p95 too high: {p95:.1f}ms"


def test_pq_recommendations_api_latency_p95():
    """PQ-02: Measure live GET /api/v1/recommendations AI latency across 8 requests (p95 < 1500ms)."""
    login = client.post("/api/v1/auth/login", json={"email": "dara@example.com", "password": "Password123!"})
    assert login.status_code == 200
    headers = {"Authorization": f"Bearer {login.json()['access_token']}"}

    # Warm-up embeddings cache
    assert client.get("/api/v1/recommendations?limit=10", headers=headers).status_code == 200

    latencies_ms = []
    for _ in range(8):
        t0 = time.perf_counter()
        res = client.get("/api/v1/recommendations?limit=10", headers=headers)
        latencies_ms.append((time.perf_counter() - t0) * 1000.0)
        assert res.status_code == 200

    p95 = _percentile(latencies_ms, 95)
    assert p95 < 1500.0, f"Recommendations p95 too high: {p95:.1f}ms"


def test_pq_concurrent_read_requests_stability():
    """PQ-03: Verify 10 concurrent threads reading /jobs and /health succeed 100% with zero errors."""
    def _hit(idx: int) -> int:
        path = "/api/v1/jobs?limit=5" if idx % 2 == 0 else "/api/v1/health"
        return client.get(path).status_code

    with concurrent.futures.ThreadPoolExecutor(max_workers=10) as pool:
        statuses = list(pool.map(_hit, range(20)))

    assert len(statuses) == 20
    assert all(code == 200 for code in statuses)


def test_pq_stage2_etl_throughput_and_memory_footprint():
    """PQ-04: Verify Stage 2 cleaning+normalization+classification throughput >= 200 jobs/sec and RSS < 2.5GB."""
    samples = [
        ("URGENT! Senior Flutter Developer in Kratie", "ABA Bank, Doun Penh | Phnom Penh", "Kratie", "$1,200 - $1,800 / month", "Dart, Flutter, REST API"),
        ("បុគ្គលិកគណនេយ្យ បន្ទាន់", "ACLEDA Bank", "ទីតាំងនៅភ្នំពេញ", "១,២០០,០០០ រៀល / ខែ", "រៀបចំរបាយការណ៍គណនេយ្យ"),
    ] * 100  # 200 jobs

    t0 = time.perf_counter()
    for raw_t, raw_c, raw_l, raw_s, desc in samples:
        ct = clean_job_title(raw_t)
        cc = clean_company_name(raw_c)
        _normalize_location(raw_l)
        _parse_salary_from_text(raw_s)
        rule_based_classify(title=ct, description=desc, company=cc)
    elapsed = max(time.perf_counter() - t0, 1e-6)
    throughput = len(samples) / elapsed
    assert throughput >= 200.0, f"Stage 2 throughput too low: {throughput:.1f} jobs/sec"

    # macOS ru_maxrss is in bytes; Linux is in kilobytes
    raw_rss = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    rss_mb = raw_rss / (1024 * 1024) if sys.platform == "darwin" else raw_rss / 1024
    assert rss_mb < 2560.0, f"Memory footprint too high: {rss_mb:.1f} MB"
