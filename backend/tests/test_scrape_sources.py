"""
tests/test_scrape_sources.py
============================
Plug-in tests for the generic `web` and authorized `linkedin` sources and the
admin scrape dispatcher. No network: fetchers receive fake HTTP responses.
"""

from __future__ import annotations

import importlib
import json
from pathlib import Path

from app.core.database import SessionLocal
from app.models.models import RawScrapedJob
from app.pipeline.run import connect_source, process_pending
from app.pipeline.sources import linkedin, web
from app.pipeline.tools.http import HttpResponse
from app.services.scrape_service import resolve_target
from app.worker import SOURCES

SAMPLES_DIR = Path(__file__).parent / "samples"
JOB_HTML = (SAMPLES_DIR / "web" / "job_post.html").read_text(encoding="utf-8")
LINKEDIN_RECORD = json.loads((SAMPLES_DIR / "linkedin" / "job_record.json").read_text(encoding="utf-8"))


li_fetch_mod = importlib.import_module("app.pipeline.sources.linkedin.fetch")
web_fetch_mod = importlib.import_module("app.pipeline.sources.web.fetch")


class FakeClient:
    def __init__(self, pages):
        self.pages = pages

    def get(self, url):
        text = self.pages.get(url)
        return HttpResponse(ok=text is not None, status_code=200 if text else 404, text=text, final_url=url)


def test_worker_registers_all_requested_sources():
    names = [s.NAME for s in SOURCES]
    assert {"telegram", "bongthom", "jobnet", "web", "linkedin"} <= set(names)


def test_resolve_target_routes_inputs():
    assert resolve_target("all")[1] == []
    assert resolve_target("https://example.com/jobs")[1:3] == (["web"], {"urls": ["https://example.com/jobs"]})
    assert resolve_target("@internshipscambodia")[2] == {"channels": ["internshipscambodia"]}
    assert resolve_target("https://t.me/s/abc")[1] == ["telegram"]
    assert resolve_target("linkedin:python")[2] == {"keywords": "python"}


def test_web_fetch_yields_raw_row_from_single_job_page():
    url = "https://jobs.example.test/job/123"
    rows = list(web.fetch(urls=[url], http_client=FakeClient({url: JOB_HTML})))
    assert len(rows) == 1
    assert rows[0].source_platform == "web"
    assert rows[0].raw_payload["json_ld"]["title"] == "Junior Flutter Mobile Developer"


def test_web_page_goes_through_full_pipeline_and_rerun_is_idempotent(monkeypatch):
    url = "https://jobs.example.test/job/pipeline-1"
    db = SessionLocal()
    try:
        monkeypatch.setattr(web_fetch_mod, "client", FakeClient({url: JOB_HTML}))
        res = connect_source(db, web, fetch_kwargs={"urls": [url]})
        assert res["inserted"] == 1
        out = process_pending(db, sources=[web], source_platform="web")
        assert out["processed"] + out["duplicates"] >= 1
        raw = db.query(RawScrapedJob).filter(RawScrapedJob.source_url == url).one()
        assert raw.processing_status in ("processed", "duplicate")
        assert raw.processed_job_id is not None
        # Second connect with identical content must not add a new raw row.
        res2 = connect_source(db, web, fetch_kwargs={"urls": [url]})
        assert res2["inserted"] == 0
    finally:
        db.close()


def test_linkedin_source_does_nothing_when_not_authorized(monkeypatch):
    monkeypatch.setattr(li_fetch_mod, "is_authorized_linkedin_configured", lambda: False)
    assert list(linkedin.fetch()) == []


def test_linkedin_authorized_record_is_parsed(monkeypatch):
    from app.services.linkedin_client import LinkedInFetchResult

    record = LINKEDIN_RECORD
    monkeypatch.setattr(li_fetch_mod, "is_authorized_linkedin_configured", lambda: True)
    monkeypatch.setattr(
        li_fetch_mod,
        "fetch_authorized_linkedin_jobs",
        lambda **kw: LinkedInFetchResult(ok=True, status="success", jobs=[record]),
    )
    rows = list(linkedin.fetch())
    assert len(rows) == 1 and rows[0].source_platform == "linkedin"
    post = linkedin.parse(rows[0])
    assert post.title == "Backend Python Engineer" and post.company == "Example Co"


def test_admin_added_telegram_and_web_sources_persist_for_worker():
    from app.services.scrape_service import load_dynamic_fetch_kwargs, register_source_if_new

    db = SessionLocal()
    try:
        register_source_if_new(db, {"channels": ["@camtech_jobs"]})
        register_source_if_new(db, {"urls": ["https://careers.example.test/jobs"]})
        dyn = load_dynamic_fetch_kwargs(db)
        assert "camtech_jobs" in dyn.get("channels", [])
        assert "https://careers.example.test/jobs" in dyn.get("urls", [])
    finally:
        db.close()
