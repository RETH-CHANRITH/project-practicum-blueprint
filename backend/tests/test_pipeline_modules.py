"""
backend/tests/test_pipeline_modules.py
======================================
Offline verification of Tab 3 (`Modules`) from the advisor's JobMatch
Architecture Review:
  - Exact module layout (`app/pipeline/parsed_post.py`, `sources/<name>/`,
    `tools/`, `normalize.py`, `link.py`, `dedup.py`, `save.py`, `run.py`,
    `app/worker.py`).
  - Rule 1: Source folders NEVER touch the database (`fetch` yields unsaved
    `RawScrapedJob`; `run.py` saves them).
  - Rule 2: Shared tools and shared stages NEVER name a source.
  - Rule 3: Parser returns the post's own words; `normalize.py` standardizes;
    unknown stays empty (no fake today date, no default Phnom Penh).
  - Rule 4: Proxy is a tool (`tools/proxy.py` wrapping `decodo_client.py`),
    off by default (`proxy=False`), NOT a source.
  - Rule 5: Each parser is tested on saved offline sample files in
    `tests/samples/<source>/` with NO network.
"""

from __future__ import annotations

import ast
from datetime import date
from pathlib import Path
import types
import pytest
from sqlalchemy import create_engine
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.ext.compiler import compiles
from sqlalchemy.orm import sessionmaker

from app.core.database import Base
from app.models.models import Company, JobListing, JobSkill, RawScrapedJob, Skill
from app.pipeline.normalize import normalize
from app.pipeline.parsed_post import NotAJob, ParsedPost
from app.pipeline.run import connect_all, process_pending, reset_to_pending
from app.pipeline.sources import bongthom, jobnet, telegram
from app.pipeline.tools.raw_hash import compute_raw_content_hash


@compiles(JSONB, "sqlite")
def _compile_jsonb_sqlite(_type, _compiler, **_kw):
    return "JSON"


BACKEND_ROOT = Path(__file__).resolve().parents[1]
PIPELINE_ROOT = BACKEND_ROOT / "app" / "pipeline"
SAMPLES_ROOT = Path(__file__).resolve().parent / "samples"


@pytest.fixture
def isolated_db():
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
    Base.metadata.create_all(bind=engine)
    TestingSession = sessionmaker(autocommit=False, autoflush=False, bind=engine)
    db = TestingSession()
    try:
        db.add_all(
            [
                Skill(name="Python", category="Technical"),
                Skill(name="FastAPI", category="Technical"),
                Skill(name="PostgreSQL", category="Technical"),
                Skill(name="Flutter", category="Technical"),
                Skill(name="Dart", category="Technical"),
            ]
        )
        db.commit()
        yield db
    finally:
        db.close()
        Base.metadata.drop_all(bind=engine)
        engine.dispose()


# ---------------------------------------------------------------------------
# Architecture & Static Separation Rules (Rules 1, 2, 4)
# ---------------------------------------------------------------------------
def test_exact_modules_directory_layout():
    required_files = [
        PIPELINE_ROOT / "parsed_post.py",
        PIPELINE_ROOT / "sources" / "telegram" / "fetch.py",
        PIPELINE_ROOT / "sources" / "telegram" / "parse.py",
        PIPELINE_ROOT / "sources" / "bongthom" / "fetch.py",
        PIPELINE_ROOT / "sources" / "bongthom" / "parse.py",
        PIPELINE_ROOT / "sources" / "jobnet" / "fetch.py",
        PIPELINE_ROOT / "sources" / "jobnet" / "parse.py",
        PIPELINE_ROOT / "tools" / "http.py",
        PIPELINE_ROOT / "tools" / "proxy.py",
        PIPELINE_ROOT / "tools" / "html.py",
        PIPELINE_ROOT / "tools" / "jsonld.py",
        PIPELINE_ROOT / "tools" / "text_rules.py",
        PIPELINE_ROOT / "normalize.py",
        PIPELINE_ROOT / "link.py",
        PIPELINE_ROOT / "dedup.py",
        PIPELINE_ROOT / "save.py",
        PIPELINE_ROOT / "run.py",
        BACKEND_ROOT / "app" / "worker.py",
    ]
    for path in required_files:
        assert path.exists(), f"Missing required module file: {path}"


def test_rule_1_sources_never_touch_database():
    """Rule 1: No file inside `app/pipeline/sources/` may import SQLAlchemy or call DB session methods."""
    source_files = list((PIPELINE_ROOT / "sources").rglob("*.py"))
    assert len(source_files) >= 6

    forbidden_db_calls = {".query(", ".add(", ".commit(", ".flush(", ".rollback("}
    for py_file in source_files:
        code = py_file.read_text(encoding="utf-8")
        tree = ast.parse(code, filename=str(py_file))
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                for alias in node.names:
                    assert not alias.name.startswith("sqlalchemy"), f"{py_file} imports sqlalchemy"
            elif isinstance(node, ast.ImportFrom):
                mod = node.module or ""
                assert not mod.startswith("sqlalchemy"), f"{py_file} imports from sqlalchemy"
                assert mod != "app.core.database", f"{py_file} imports app.core.database"
        for call in forbidden_db_calls:
            assert call not in code, f"{py_file} contains DB call {call}"


def test_rule_2_tools_and_shared_stages_never_name_a_source():
    """Rule 2: No shared tool or shared pipeline stage may hardcode a source name."""
    shared_files = list((PIPELINE_ROOT / "tools").rglob("*.py")) + [
        PIPELINE_ROOT / "parsed_post.py",
        PIPELINE_ROOT / "normalize.py",
        PIPELINE_ROOT / "link.py",
        PIPELINE_ROOT / "dedup.py",
        PIPELINE_ROOT / "save.py",
        PIPELINE_ROOT / "run.py",
    ]
    forbidden_source_literals = {"telegram", "bongthom", "jobnet"}
    for py_file in shared_files:
        code = py_file.read_text(encoding="utf-8")
        tree = ast.parse(code, filename=str(py_file))
        for node in ast.walk(tree):
            if isinstance(node, ast.Constant) and isinstance(node.value, str):
                val = node.value.strip().lower()
                assert val not in forbidden_source_literals, (
                    f"Rule 2 violation: {py_file} hardcodes source name {node.value!r}"
                )


def test_rule_4_proxy_is_a_tool_off_by_default():
    from app.pipeline.sources.bongthom.fetch import client as bt_client
    from app.pipeline.sources.jobnet.fetch import client as jn_client
    from app.pipeline.sources.telegram.fetch import client as tg_client

    assert tg_client.proxy is False
    assert bt_client.proxy is False
    assert jn_client.proxy is False


# ---------------------------------------------------------------------------
# Rule 5 & Rule 3: Offline Parser Tests on `tests/samples/<source>/`
# ---------------------------------------------------------------------------
def test_telegram_parser_offline_samples():
    job_text = (SAMPLES_ROOT / "telegram" / "job_post.txt").read_text(encoding="utf-8")
    raw_job = RawScrapedJob(
        source_platform="telegram",
        source_name="Telegram",
        external_id="1001",
        source_url="https://t.me/camhr_jobs/1001",
        raw_text=job_text,
        raw_payload={"channel": "camhr_jobs", "message_id": "1001", "posted_at": "2026-11-20T09:00:00Z"},
        content_hash=compute_raw_content_hash("telegram", "1001", "https://t.me/camhr_jobs/1001", job_text),
        processing_status="pending",
    )
    parsed = telegram.parse(raw_job)
    assert isinstance(parsed, ParsedPost)
    assert "Junior Python Backend Developer" in (parsed.title or "")
    assert parsed.posted == "2026-11-20T09:00:00Z"
    assert "careers@angkorfintech.com.kh" in parsed.contacts
    assert "@angkor_hr" in parsed.contacts

    greeting_text = (SAMPLES_ROOT / "telegram" / "non_job_greeting.txt").read_text(encoding="utf-8")
    raw_greeting = RawScrapedJob(
        source_platform="telegram",
        source_name="Telegram",
        external_id="1002",
        source_url="https://t.me/camhr_jobs/1002",
        raw_text=greeting_text,
        raw_payload={"channel": "camhr_jobs", "message_id": "1002"},
        content_hash=compute_raw_content_hash("telegram", "1002", "https://t.me/camhr_jobs/1002", greeting_text),
        processing_status="pending",
    )
    with pytest.raises(NotAJob):
        telegram.parse(raw_greeting)


def test_bongthom_parser_offline_samples():
    html = (SAMPLES_ROOT / "bongthom" / "job_post.html").read_text(encoding="utf-8")
    raw_job = RawScrapedJob(
        source_platform="bongthom",
        source_name="BongThom",
        external_id="https://www.bongthom.com/job_detail/101.html",
        source_url="https://www.bongthom.com/job_detail/101.html",
        raw_text="Junior Python Backend Developer at Angkor FinTech Co., Ltd.",
        raw_payload={"html": html, "url": "https://www.bongthom.com/job_detail/101.html"},
        content_hash="bt-hash-101",
        processing_status="pending",
    )
    parsed = bongthom.parse(raw_job)
    assert parsed.title == "Junior Python Backend Developer (2 positions)"
    assert parsed.company == "Angkor FinTech Co., Ltd."
    assert parsed.location == "Phnom Penh"
    assert parsed.posted == "2026-11-18"
    assert parsed.deadline == "2026-11-30"
    assert "careers@angkorfintech.com.kh" in parsed.contacts

    missing_html = (SAMPLES_ROOT / "bongthom" / "missing_404.html").read_text(encoding="utf-8")
    raw_404 = RawScrapedJob(
        source_platform="bongthom",
        source_name="BongThom",
        external_id="https://www.bongthom.com/job_detail/404.html",
        source_url="https://www.bongthom.com/job_detail/404.html",
        raw_text="Page Not Found",
        raw_payload={"html": missing_html},
        content_hash="bt-hash-404",
        processing_status="pending",
    )
    with pytest.raises(NotAJob) as exc_info:
        bongthom.parse(raw_404)
    assert exc_info.value.reason == "http_404_or_missing_page"


def test_jobnet_parser_offline_samples_and_unknown_stays_empty():
    """Rule 3 + Rule 5: Unknown posted date and unknown location stay empty (no fake today, no Phnom Penh)."""
    html = (SAMPLES_ROOT / "jobnet" / "job_post.html").read_text(encoding="utf-8")
    raw_job = RawScrapedJob(
        source_platform="jobnet",
        source_name="JobNet",
        external_id="https://www.jobnet.com.kh/job/555",
        source_url="https://www.jobnet.com.kh/job/555",
        raw_text="Flutter Mobile Engineer at Mekong Digital Labs",
        raw_payload={"html": html, "url": "https://www.jobnet.com.kh/job/555"},
        content_hash="jn-hash-555",
        processing_status="pending",
    )
    parsed = jobnet.parse(raw_job)
    assert parsed.title == "Flutter Mobile Engineer"
    assert parsed.company == "Mekong Digital Labs"
    assert parsed.posted is None
    assert parsed.location is None

    values = normalize(parsed, raw_job)
    assert isinstance(values, dict)
    assert values["posted_at"] is None  # NEVER faked as date.today()
    assert values["normalized_location"] is None  # NEVER faked as "Phnom Penh"
    assert values["location"] == ""

    missing_html = (SAMPLES_ROOT / "jobnet" / "missing_404.html").read_text(encoding="utf-8")
    raw_404 = RawScrapedJob(
        source_platform="jobnet",
        source_name="JobNet",
        external_id="https://www.jobnet.com.kh/job/404",
        source_url="https://www.jobnet.com.kh/job/404",
        raw_text="404 - Job Not Found",
        raw_payload={"html": missing_html},
        content_hash="jn-hash-404",
        processing_status="pending",
    )
    with pytest.raises(NotAJob):
        jobnet.parse(raw_404)


# ---------------------------------------------------------------------------
# End-to-End 4-Stage Pipeline via `run.py` (Connect -> Parse -> Normalize -> Link -> Dedup -> Save)
# ---------------------------------------------------------------------------
def test_end_to_end_connect_process_dedup_edit_and_rerun(isolated_db):
    tg_text = (SAMPLES_ROOT / "telegram" / "job_post.txt").read_text(encoding="utf-8")
    bt_html = (SAMPLES_ROOT / "bongthom" / "job_post.html").read_text(encoding="utf-8")
    jn_html = (SAMPLES_ROOT / "jobnet" / "job_post.html").read_text(encoding="utf-8")

    # Build offline plug-in wrappers using the real parsers + zero-network `fetch`
    tg_plugin = types.SimpleNamespace(
        NAME="telegram",
        parse=telegram.parse,
        fetch=lambda since=None: iter(
            [
                RawScrapedJob(
                    source_platform="telegram",
                    source_name="Telegram",
                    external_id="tg-1001",
                    source_url="https://t.me/camhr_jobs/1001",
                    raw_text=tg_text,
                    raw_payload={"channel": "camhr_jobs", "message_id": "1001", "posted_at": "2026-11-20T09:00:00Z"},
                    content_hash=compute_raw_content_hash("telegram", "tg-1001", "https://t.me/camhr_jobs/1001", tg_text),
                    processing_status="pending",
                )
            ]
        ),
    )
    bt_plugin = types.SimpleNamespace(
        NAME="bongthom",
        parse=bongthom.parse,
        fetch=lambda since=None: iter(
            [
                RawScrapedJob(
                    source_platform="bongthom",
                    source_name="BongThom",
                    external_id="bt-101",
                    source_url="https://www.bongthom.com/job_detail/101.html",
                    raw_text="Junior Python Backend Developer at Angkor FinTech Co., Ltd.",
                    raw_payload={"html": bt_html},
                    content_hash="bt-hash-101",
                    processing_status="pending",
                )
            ]
        ),
    )
    jn_plugin = types.SimpleNamespace(
        NAME="jobnet",
        parse=jobnet.parse,
        fetch=lambda since=None: iter(
            [
                RawScrapedJob(
                    source_platform="jobnet",
                    source_name="JobNet",
                    external_id="jn-555",
                    source_url="https://www.jobnet.com.kh/job/555",
                    raw_text="Flutter Mobile Engineer at Mekong Digital Labs",
                    raw_payload={"html": jn_html},
                    content_hash="jn-hash-555",
                    processing_status="pending",
                )
            ]
        ),
    )

    plugins = [tg_plugin, bt_plugin, jn_plugin]

    # 1. Connect all 3 sources -> saved to raw_scraped_jobs as pending
    conn_summary = connect_all(isolated_db, plugins)
    assert conn_summary["total_staged_pending"] == 3

    # 2. Process pending -> Telegram + BongThom deduplicate into 1 canonical job; JobNet is 2nd job
    proc_summary = process_pending(isolated_db, sources=plugins, limit=50)
    assert proc_summary["scanned"] == 3
    assert proc_summary["processed"] == 2
    assert proc_summary["duplicates"] == 1
    assert proc_summary["rejected"] == 0
    assert proc_summary["failed"] == 0

    jobs = isolated_db.query(JobListing).order_by(JobListing.id.asc()).all()
    assert len(jobs) == 2

    # Earliest post wins on the deduplicated Telegram+BongThom vacancy (2026-11-18 < 2026-11-20)
    angkor_job = next(j for j in jobs if "Python" in j.title)
    assert angkor_job.posted_at == date(2026, 11, 18)
    assert isolated_db.query(JobSkill).filter(JobSkill.job_id == angkor_job.id).count() >= 2

    # JobNet vacancy has NO posted_at and NO normalized_location (unknown stays empty!)
    flutter_job = next(j for j in jobs if "Flutter" in j.title)
    assert flutter_job.posted_at is None
    assert flutter_job.normalized_location is None
    assert flutter_job.location == ""

    # BongThom raw row marked duplicate with processed_job_id + match_reason
    bt_raw = isolated_db.query(RawScrapedJob).filter(RawScrapedJob.source_platform == "bongthom").first()
    assert bt_raw.processing_status == "duplicate"
    assert bt_raw.processed_job_id == angkor_job.id
    assert bt_raw.match_reason is not None

    # 3. Edited Telegram post -> inserts a NEW immutable raw row (original raw_text NEVER changed!),
    #    updates existing canonical job (including new salary + description), no duplicate job_listings row
    original_tg_raw = (
        isolated_db.query(RawScrapedJob).filter(RawScrapedJob.source_platform == "telegram").first()
    )
    original_tg_raw_text = original_tg_raw.raw_text
    edited_tg_text = (
        tg_text.replace("$400 - $650 / month", "$550 - $800 / month")
        + "\nBonus: Annual performance bonus and health insurance included."
    )
    edited_tg_plugin = types.SimpleNamespace(
        NAME="telegram",
        parse=telegram.parse,
        fetch=lambda since=None: iter(
            [
                RawScrapedJob(
                    source_platform="telegram",
                    source_name="Telegram",
                    external_id="tg-1001",
                    source_url="https://t.me/camhr_jobs/1001",
                    raw_text=edited_tg_text,
                    raw_payload={"channel": "camhr_jobs", "message_id": "1001", "posted_at": "2026-11-20T09:00:00Z"},
                    content_hash=compute_raw_content_hash("telegram", "tg-1001", "https://t.me/camhr_jobs/1001", edited_tg_text),
                    processing_status="pending",
                )
            ]
        ),
    )
    edit_conn = connect_all(isolated_db, [edited_tg_plugin])
    assert edit_conn["total_staged_pending"] == 1
    # Immutable-raw guarantee: original raw_text was NEVER modified
    isolated_db.refresh(original_tg_raw)
    assert original_tg_raw.raw_text == original_tg_raw_text

    edit_proc = process_pending(isolated_db, sources=plugins, limit=50)
    assert edit_proc["processed"] == 1
    assert edit_proc["duplicates"] == 0
    assert isolated_db.query(JobListing).count() == 2
    isolated_db.refresh(angkor_job)
    assert "health insurance included" in angkor_job.description
    assert float(angkor_job.salary_min) == 550.0
    assert float(angkor_job.salary_max) == 800.0

    # 4. Safe re-run without scraping again -> still exactly 2 jobs!
    reset_count = reset_to_pending(isolated_db)
    assert reset_count == 4
    rerun_summary = process_pending(isolated_db, sources=plugins, limit=50)
    assert rerun_summary["scanned"] == 4
    assert isolated_db.query(JobListing).count() == 2


def test_telegram_fetch_stops_immediately_on_429():
    from unittest.mock import MagicMock
    from app.pipeline.tools.http import HttpResponse

    fake_client = MagicMock()
    fake_client.get.return_value = HttpResponse(
        ok=False, status_code=429, error="http_429_stopped", stopped_by_rate_limit=True
    )
    rows = list(
        telegram.fetch(
            channels=["channel_one", "channel_two", "channel_three"],
            http_client=fake_client,
        )
    )
    assert rows == []
    # Stopped immediately after channel_one; never requested channel_two or channel_three
    assert fake_client.get.call_count == 1


def test_connect_source_passes_known_ids_to_stop_at_first_existing_post(isolated_db):
    from unittest.mock import MagicMock
    from app.pipeline.run import connect_source
    from app.pipeline.tools.http import HttpResponse

    # Seed one already-known BongThom post in raw_scraped_jobs
    known_url = "https://www.bongthom.com/job_detail/101.html"
    isolated_db.add(
        RawScrapedJob(
            source_platform="bongthom",
            source_name="BongThom",
            external_id=known_url,
            source_url=known_url,
            raw_text="Already known job",
            content_hash="bt-known-101",
            processing_status="pending",
        )
    )
    isolated_db.commit()

    new_url = "https://www.bongthom.com/job_detail/102.html"
    older_url = "https://www.bongthom.com/job_detail/100.html"
    bt_html = (SAMPLES_ROOT / "bongthom" / "job_post.html").read_text(encoding="utf-8")

    fake_client = MagicMock()
    fake_client.get.return_value = HttpResponse(ok=True, status_code=200, text=bt_html, final_url=new_url)

    src = types.SimpleNamespace(
        NAME="bongthom",
        fetch=lambda since=None, known_ids=None: bongthom.fetch(
            since=since,
            detail_urls=[new_url, known_url, older_url],
            known_ids=known_ids,
            http_client=fake_client,
        ),
    )
    res = connect_source(isolated_db, src)
    assert res["inserted"] == 1
    # Only fetched new_url; stopped immediately at known_url and NEVER fetched older_url!
    assert fake_client.get.call_count == 1
    fake_client.get.assert_called_once_with(new_url)


# ---------------------------------------------------------------------------
# Tab 4 (`Raw formats`): Exact Raw Payload Shapes, Article Block Stripping,
# Image-Only Poster Rejection ("image only"), and Two-Shape Convergence
# ---------------------------------------------------------------------------
def test_raw_formats_telegram_payload_and_image_only_rejection():
    from unittest.mock import MagicMock
    from app.pipeline.tools.http import HttpResponse

    channel_html = (SAMPLES_ROOT / "telegram" / "channel_with_poster.html").read_text(encoding="utf-8")
    fake_client = MagicMock()
    fake_client.get.return_value = HttpResponse(
        ok=True, status_code=200, text=channel_html, final_url="https://t.me/s/internshipscambodia"
    )

    rows = list(telegram.fetch(channels=["internshipscambodia"], http_client=fake_client))
    assert len(rows) == 2

    by_id = {r.external_id: r for r in rows}

    # 1. Text job post keeps exact advisor raw_payload keys
    job_raw = by_id["48213"]
    assert job_raw.raw_payload["format"] == "text"
    assert job_raw.raw_payload["post"] == "internshipscambodia/48213"
    assert job_raw.raw_payload["posted"] == "2026-11-12T09:14:00+07:00"
    assert job_raw.raw_payload["views"] == "1.5K"

    parsed = telegram.parse(job_raw)
    assert parsed.title == "Junior Flutter Mobile Developer (2 positions)"
    assert parsed.company == "Angkor Tech Solutions Co., Ltd."
    assert parsed.location == "PP"
    assert parsed.salary == "$400 - $650 / month"
    assert parsed.posted == "2026-11-12T09:14:00+07:00"
    assert parsed.deadline == "30-Nov-2026"
    assert "hr@angkortech.example" in parsed.contacts
    assert "@angkortech_hr" in parsed.contacts

    # 2. Image-only poster is explicitly rejected with reason "image only"
    poster_raw = by_id["48214"]
    assert poster_raw.raw_payload["format"] == "text"
    assert poster_raw.raw_payload["has_image"] is True
    with pytest.raises(NotAJob) as exc_info:
        telegram.parse(poster_raw)
    assert exc_info.value.reason == "image only"


def test_raw_formats_job_site_keeps_only_article_and_jsonld_no_nav_or_scripts():
    from unittest.mock import MagicMock
    from app.pipeline.tools.http import HttpResponse

    page_html = (SAMPLES_ROOT / "bongthom" / "article_with_nav_and_jsonld.html").read_text(encoding="utf-8")
    job_url = "https://www.bongthom.com/job_detail/48213.html"
    fake_client = MagicMock()
    fake_client.get.return_value = HttpResponse(ok=True, status_code=200, text=page_html, final_url=job_url)

    rows = list(bongthom.fetch(detail_urls=[job_url], http_client=fake_client))
    assert len(rows) == 1
    raw = rows[0]

    # Exact raw_payload shape: format="html", only <article> block (no <nav>/scripts), plus json_ld
    assert raw.raw_payload["format"] == "html"
    assert "<article" in raw.raw_payload["html"]
    assert "<nav>" not in raw.raw_payload["html"]
    assert "menus, ads, other jobs" not in raw.raw_payload["html"]
    assert "tracking script" not in raw.raw_payload["html"]
    assert "menus, ads, other jobs" not in raw.raw_text
    assert isinstance(raw.raw_payload["json_ld"], dict)
    assert raw.raw_payload["json_ld"]["@type"] == "JobPosting"

    # Parser uses JSON-LD first + CSS selectors on <article> (.description) for what JSON-LD left out
    parsed = bongthom.parse(raw)
    assert parsed.title == "Junior Flutter Mobile Developer"
    assert parsed.company == "Angkor Tech Solutions Co., Ltd."
    assert parsed.location == "Phnom Penh"
    assert parsed.posted == "2026-11-12"
    assert parsed.deadline == "2026-11-30"
    assert "We are looking for a Junior Flutter Mobile Developer" in parsed.description
    assert "hr@angkortech.example" in parsed.contacts


def test_raw_formats_two_shapes_converge_to_single_vacancy_and_reject_image_only(isolated_db):
    """Advisor's exact Tab 4 example: Telegram + Job site HTML converge into 1 job; poster rejected as 'image only'."""
    from unittest.mock import MagicMock
    from app.pipeline.tools.http import HttpResponse

    tg_html = (SAMPLES_ROOT / "telegram" / "channel_with_poster.html").read_text(encoding="utf-8")
    bt_html = (SAMPLES_ROOT / "bongthom" / "article_with_nav_and_jsonld.html").read_text(encoding="utf-8")
    job_url = "https://www.bongthom.com/job_detail/48213.html"

    tg_client = MagicMock()
    tg_client.get.return_value = HttpResponse(
        ok=True, status_code=200, text=tg_html, final_url="https://t.me/s/internshipscambodia"
    )
    bt_client = MagicMock()
    bt_client.get.return_value = HttpResponse(ok=True, status_code=200, text=bt_html, final_url=job_url)

    tg_src = types.SimpleNamespace(
        NAME="telegram",
        parse=telegram.parse,
        fetch=lambda since=None: telegram.fetch(channels=["internshipscambodia"], http_client=tg_client),
    )
    bt_src = types.SimpleNamespace(
        NAME="bongthom",
        parse=bongthom.parse,
        fetch=lambda since=None: bongthom.fetch(detail_urls=[job_url], http_client=bt_client),
    )

    connect_all(isolated_db, [tg_src, bt_src])
    summary = process_pending(isolated_db, sources=[tg_src, bt_src], limit=20)

    assert summary["scanned"] == 3
    assert summary["processed"] == 1
    assert summary["duplicates"] == 1
    assert summary["rejected"] == 1
    assert summary["failed"] == 0

    jobs = isolated_db.query(JobListing).all()
    assert len(jobs) == 1
    job = jobs[0]
    assert job.title == "Junior Flutter Mobile Developer"
    assert job.company == "Angkor Tech Solutions Co., Ltd."
    assert job.posted_at == date(2026, 11, 12)
    assert job.deadline == date(2026, 11, 30)
    assert float(job.salary_min) == 400.0
    assert float(job.salary_max) == 650.0
    assert job.normalized_location == "Phnom Penh, Cambodia"
    assert job.apply_email == "hr@angkortech.example"
    assert job.apply_telegram == "@angkortech_hr"

    rejected_raw = (
        isolated_db.query(RawScrapedJob)
        .filter(RawScrapedJob.processing_status == "rejected")
        .first()
    )
    assert rejected_raw is not None
    assert rejected_raw.rejection_reason == "image only"


def test_tab5_example_walkthrough_alias_4_skills_and_two_days_later_dedup(isolated_db):
    """Advisor's exact Tab 5 (`Example`) walkthrough: company alias, 4 skills, openings=2, +2d BongThom dedup."""
    from unittest.mock import MagicMock
    from app.models.models import CompanyAlias
    from app.pipeline.tools.http import HttpResponse
    from app.services.dedup_manager import normalize_company_name

    # Seed the exact company + alias + 4 skills shown in Tab 5 (`Example`)
    comp = Company(
        name="Angkor Tech Solutions",
        normalized_name=normalize_company_name("Angkor Tech Solutions"),
        slug="angkor-tech-solutions",
    )
    isolated_db.add(comp)
    isolated_db.flush()
    isolated_db.add(
        CompanyAlias(
            company_id=comp.id,
            alias_name="Angkor Tech Solutions Co., Ltd.",
            normalized_alias=normalize_company_name("Angkor Tech Solutions Co., Ltd."),
        )
    )
    isolated_db.add_all(
        [
            Skill(name="REST API", category="Technical"),
            Skill(name="Git", category="Technical"),
        ]
    )
    isolated_db.commit()

    tg_html = (SAMPLES_ROOT / "telegram" / "channel_with_poster.html").read_text(encoding="utf-8")
    bt_html = (
        (SAMPLES_ROOT / "bongthom" / "article_with_nav_and_jsonld.html")
        .read_text(encoding="utf-8")
        .replace('"datePosted": "2026-11-12"', '"datePosted": "2026-11-14"')
    )
    bt_url = "https://www.bongthom.com/job_detail/1388.html"

    tg_client = MagicMock()
    tg_client.get.return_value = HttpResponse(
        ok=True, status_code=200, text=tg_html, final_url="https://t.me/s/internshipscambodia"
    )
    bt_client = MagicMock()
    bt_client.get.return_value = HttpResponse(ok=True, status_code=200, text=bt_html, final_url=bt_url)

    tg_src = types.SimpleNamespace(
        NAME="telegram",
        parse=telegram.parse,
        fetch=lambda since=None: telegram.fetch(channels=["internshipscambodia"], http_client=tg_client),
    )
    bt_src = types.SimpleNamespace(
        NAME="bongthom",
        parse=bongthom.parse,
        fetch=lambda since=None: bongthom.fetch(detail_urls=[bt_url], http_client=bt_client),
    )

    # Day 1: Telegram post arrives and is processed
    connect_all(isolated_db, [tg_src])
    tg_raw_before = (
        isolated_db.query(RawScrapedJob)
        .filter(RawScrapedJob.source_platform == "telegram", RawScrapedJob.external_id == "48213")
        .first()
    )
    saved_raw_text = tg_raw_before.raw_text

    res1 = process_pending(isolated_db, sources=[tg_src], limit=20)
    assert res1["processed"] == 1
    assert res1["rejected"] == 1  # image-only poster 48214

    job = isolated_db.query(JobListing).one()
    assert job.title == "Junior Flutter Mobile Developer"
    assert job.openings == 2
    assert job.location == "Phnom Penh"
    assert float(job.salary_min) == 400.0
    assert float(job.salary_max) == 650.0
    assert job.salary_currency == "USD"
    assert job.salary_period == "monthly"
    assert job.posted_at == date(2026, 11, 12)
    assert job.deadline == date(2026, 11, 30)
    assert job.company_id == comp.id  # resolved through CompanyAlias!
    assert job.company == "Angkor Tech Solutions"  # canonical company name from companies table

    linked_skill_names = {
        sk.name
        for sk in isolated_db.query(Skill)
        .join(JobSkill, JobSkill.skill_id == Skill.id)
        .filter(JobSkill.job_id == job.id)
        .all()
    }
    assert linked_skill_names == {"Flutter", "Dart", "REST API", "Git"}

    # Raw text never changed after being saved
    isolated_db.refresh(tg_raw_before)
    assert tg_raw_before.raw_text == saved_raw_text
    assert tg_raw_before.processing_status == "processed"
    assert tg_raw_before.processed_job_id == job.id

    # Two days later (2026-11-14): BongThom posts the same job
    connect_all(isolated_db, [bt_src])
    res2 = process_pending(isolated_db, sources=[tg_src, bt_src], limit=20)
    assert res2["duplicates"] == 1
    assert isolated_db.query(JobListing).count() == 1
    isolated_db.refresh(job)
    assert job.posted_at == date(2026, 11, 12)  # earliest post wins

    bt_raw = isolated_db.query(RawScrapedJob).filter(RawScrapedJob.source_platform == "bongthom").one()
    assert bt_raw.processing_status == "duplicate"
    assert bt_raw.processed_job_id == job.id
    assert bt_raw.match_reason is not None


def test_tab6_plan_conftest_fresh_db_and_canonical_check_constraints(test_db, test_client):
    """Tab 6 (`Plan`): tests run on a fresh DB via conftest.py + CHECK rules enforce 1 spelling per value."""
    from sqlalchemy.exc import IntegrityError

    # Fresh empty test DB via conftest.py get_db override
    resp = test_client.get("/api/v1/jobs")
    assert resp.status_code == 200
    assert resp.json()["total"] == 0

    # Mixed spelling ('On-site' instead of 'on-site') rejected by CHECK constraint
    bad_job = JobListing(
        title="Backend Developer",
        company="Test Co",
        location="Phnom Penh",
        experience_level="entry",
        job_type="full_time",
        work_arrangement="On-site",
        description="Invalid mixed-case work_arrangement spelling.",
        source="Telegram",
        source_url="https://t.me/test/bad-1",
    )
    test_db.add(bad_job)
    with pytest.raises(IntegrityError):
        test_db.commit()
    test_db.rollback()

    # Duplicate row inside job_listings (`duplicate_of IS NOT NULL`) rejected by CHECK constraint
    bad_dup = JobListing(
        title="Backend Developer",
        company="Test Co",
        location="Phnom Penh",
        experience_level="entry",
        job_type="full_time",
        work_arrangement="on-site",
        description="Legacy duplicate row should be blocked.",
        source="BongThom",
        source_url="https://www.bongthom.com/job/bad-dup",
        duplicate_of=1,
    )
    test_db.add(bad_dup)
    with pytest.raises(IntegrityError):
        test_db.commit()
    test_db.rollback()


def test_telegram_rejects_volunteering_only_and_cleans_multiline_emoji_location():
    # 1. Volunteering-only post with contact email must still be rejected
    vol_raw = RawScrapedJob(
        source_platform="telegram",
        source_name="@internshipscambodia",
        external_id="vol-1",
        source_url="https://t.me/internshipscambodia/vol-1",
        raw_text="[Volunteering Opportunity]\nJoin our youth event!\n📍\nLocation:\nApply: hello@youthngo.org",
        raw_payload={"format": "text"},
        content_hash="vol-hash-1",
        processing_status="pending",
    )
    with pytest.raises(NotAJob) as exc_info:
        telegram.parse(vol_raw)
    assert exc_info.value.reason == "volunteering_not_a_job"

    # 2. Multi-line emoji location header ("📍\nLocation:\nSiem Reap") extracts cleanly
    loc_raw = RawScrapedJob(
        source_platform="telegram",
        source_name="@internshipscambodia",
        external_id="loc-1",
        source_url="https://t.me/internshipscambodia/loc-1",
        raw_text=(
            "Position: Junior Accountant\n"
            "Company: Angkor Microfinance\n"
            "📍\n"
            "Location:\n"
            "Siem Reap\n"
            "Salary: $350 - $450 / month\n"
            "Apply: hr@angkormfi.com.kh"
        ),
        raw_payload={"format": "text"},
        content_hash="loc-hash-1",
        processing_status="pending",
    )
    parsed = telegram.parse(loc_raw)
    assert parsed.location == "Siem Reap"

    # 3. Bare emoji/label with no place value ("📍\nLocation:\nSalary: $400") stays None
    bare_raw = RawScrapedJob(
        source_platform="telegram",
        source_name="@internshipscambodia",
        external_id="loc-2",
        source_url="https://t.me/internshipscambodia/loc-2",
        raw_text=(
            "Position: Junior Designer\n"
            "Company: Studio Khmer\n"
            "📍\n"
            "Location:\n"
            "Salary: $400 / month\n"
            "Apply: jobs@studiokhmer.com"
        ),
        raw_payload={"format": "text"},
        content_hash="loc-hash-2",
        processing_status="pending",
    )
    parsed_bare = telegram.parse(bare_raw)
    assert parsed_bare.location is None
