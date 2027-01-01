"""
backend/tests/test_four_stage_pipeline.py
=========================================
Tests for the 4-stage re-runnable pipeline using the canonical `app/pipeline/`
modules (`tools/http.py`, `sources/{telegram,bongthom,jobnet}`, `normalize.py`,
`link.py`, `dedup.py`, `save.py`, `run.py`, and `worker.SOURCES`).
"""

from __future__ import annotations

from datetime import date
import types
from unittest.mock import MagicMock, patch
import pytest

from app.models.models import Company, JobListing, JobSkill, RawScrapedJob, Skill
from app.pipeline.link import link
from app.pipeline.normalize import normalize
from app.pipeline.run import connect_all, process_pending, reset_to_pending
from app.pipeline.sources import bongthom, jobnet, telegram
from app.pipeline.tools.http import APP_USER_AGENT, HttpClient, HttpResponse
from app.worker import SOURCES


TELEGRAM_CHANNEL_HTML = """
<div class="tgme_widget_message_wrap">
  <div class="tgme_widget_message" data-post="camhr_jobs/9001">
    <div class="tgme_widget_message_text">
      Position: Backend Python Developer
      Company: Mekong Tech Co., Ltd.
      Location: Phnom Penh
      Salary: $700 - $900 / month
      Skills: Python, FastAPI, PostgreSQL
      Apply: hr@mekongtech.com.kh
    </div>
    <time datetime="2026-11-20T09:00:00Z"></time>
  </div>
</div>
"""

TELEGRAM_EDITED_HTML = """
<div class="tgme_widget_message_wrap">
  <div class="tgme_widget_message" data-post="camhr_jobs/9001">
    <div class="tgme_widget_message_text">
      Position: Backend Python Developer
      Company: Mekong Tech Co., Ltd.
      Location: Phnom Penh
      Salary: $800 - $1100 / month
      Skills: Python, FastAPI, PostgreSQL
      Updated details: Includes annual bonus, health insurance, and flexible hybrid schedule.
      Apply: hr@mekongtech.com.kh
    </div>
    <time datetime="2026-11-20T09:00:00Z"></time>
  </div>
</div>
"""

BONGTHOM_JOB_HTML = """
<html>
<head>
  <title>Backend Python Developer - Mekong Tech</title>
  <script type="application/ld+json">
  {
    "@context": "https://schema.org/",
    "@type": "JobPosting",
    "title": "Backend Python Developer",
    "description": "<p>Build Python and FastAPI microservices with PostgreSQL. Contact hr@mekongtech.com.kh.</p>",
    "datePosted": "2026-11-18",
    "validThrough": "2026-12-30",
    "employmentType": "FULL_TIME",
    "hiringOrganization": {"@type": "Organization", "name": "Mekong Tech Co., Ltd."},
    "jobLocation": {"@type": "Place", "address": {"addressLocality": "Phnom Penh", "addressCountry": "KH"}}
  }
  </script>
</head>
<body>
  <article class="job">
    <h1>Backend Python Developer</h1>
    <div class="description">Build Python and FastAPI microservices with PostgreSQL. Contact hr@mekongtech.com.kh.</div>
  </article>
</body>
</html>
"""

JOBNET_NO_DATE_NO_LOCATION_HTML = """
<html>
<head>
  <title>Data Analyst - Khmer Insights</title>
  <script type="application/ld+json">
  {
    "@context": "https://schema.org/",
    "@type": "JobPosting",
    "title": "Data Analyst",
    "description": "<p>Analyze business metrics using Python and PostgreSQL dashboards.</p>",
    "hiringOrganization": {"@type": "Organization", "name": "Khmer Insights"}
  }
  </script>
</head>
<body>
  <article class="job">
    <h1>Data Analyst</h1>
    <div class="description">Analyze business metrics using Python and PostgreSQL dashboards.</div>
  </article>
</body>
</html>
"""


def test_sources_registry_contains_three_core_plugins():
    from app.pipeline.sources import aseanworks, cambojob, camhr, jobify, khmer24, linkedin, reliefweb, web

    assert SOURCES == [
        telegram,
        bongthom,
        jobnet,
        web,
        linkedin,
        khmer24,
        cambojob,
        camhr,
        jobify,
        reliefweb,
        aseanworks,
    ]


@pytest.mark.parametrize("status_code", [429, 503])
def test_http_client_stops_immediately_on_429_and_503_with_app_user_agent(status_code):
    client = HttpClient(delay=0.0, max_retries=2, proxy=False, respect_robots=False)
    mock_resp = MagicMock(status_code=status_code, url="https://example.com/jobs", text="")
    with patch("app.pipeline.tools.http.requests.get", return_value=mock_resp) as mock_get:
        res = client.get("https://example.com/jobs")

    assert res.ok is False
    assert res.stopped_by_rate_limit is True
    assert res.status_code == status_code
    assert mock_get.call_count == 1
    assert mock_get.call_args.kwargs["headers"]["User-Agent"] == APP_USER_AGENT


def test_http_client_respects_robots_txt_disallow():
    client = HttpClient(delay=0.0, max_retries=0, proxy=False, respect_robots=True)
    robots_resp = MagicMock(status_code=200, text="User-agent: *\nDisallow: /private-jobs/\n")
    with patch("app.pipeline.tools.http.requests.get", return_value=robots_resp) as mock_get:
        res = client.get("https://example.org/private-jobs/123")

    assert res.ok is False
    assert res.error == "disallowed_by_robots_txt"
    assert mock_get.call_count == 1


def test_edited_telegram_post_updates_existing_job_listing(test_db):
    test_db.add_all(
        [
            Skill(name="Python", category="Technical"),
            Skill(name="FastAPI", category="Technical"),
            Skill(name="PostgreSQL", category="Technical"),
        ]
    )
    test_db.commit()

    client1 = MagicMock()
    client1.get.return_value = HttpResponse(ok=True, status_code=200, text=TELEGRAM_CHANNEL_HTML, final_url="https://t.me/s/camhr_jobs")
    src1 = types.SimpleNamespace(
        NAME="telegram",
        parse=telegram.parse,
        fetch=lambda since=None: telegram.fetch(channels=["camhr_jobs"], http_client=client1),
    )
    connect_all(test_db, [src1])
    res1 = process_pending(test_db, sources=[src1], limit=20)
    assert res1["processed"] == 1
    job = test_db.query(JobListing).one()
    assert float(job.salary_min) == 700.0

    # Edited post -> new immutable raw row, canonical job updates in place
    client2 = MagicMock()
    client2.get.return_value = HttpResponse(ok=True, status_code=200, text=TELEGRAM_EDITED_HTML, final_url="https://t.me/s/camhr_jobs")
    src2 = types.SimpleNamespace(
        NAME="telegram",
        parse=telegram.parse,
        fetch=lambda since=None: telegram.fetch(channels=["camhr_jobs"], http_client=client2),
    )
    connect_all(test_db, [src2])
    res2 = process_pending(test_db, sources=[src2], limit=20)
    assert res2["processed"] == 1
    assert test_db.query(JobListing).count() == 1
    test_db.refresh(job)
    assert "health insurance" in job.description
    assert float(job.salary_min) == 800.0


def test_pipeline_sets_and_refreshes_scraped_at(test_db):
    """`scraped_at` = when the scraper last collected the job (never left empty)."""
    test_db.add_all(
        [
            Skill(name="Python", category="Technical"),
            Skill(name="FastAPI", category="Technical"),
            Skill(name="PostgreSQL", category="Technical"),
        ]
    )
    test_db.commit()

    def _src(html):
        client = MagicMock()
        client.get.return_value = HttpResponse(
            ok=True, status_code=200, text=html, final_url="https://t.me/s/camhr_jobs"
        )
        return types.SimpleNamespace(
            NAME="telegram",
            parse=telegram.parse,
            fetch=lambda since=None: telegram.fetch(channels=["camhr_jobs"], http_client=client),
        )

    src1 = _src(TELEGRAM_CHANNEL_HTML)
    connect_all(test_db, [src1])
    process_pending(test_db, sources=[src1], limit=20)
    job = test_db.query(JobListing).one()
    first_scraped_at = job.scraped_at
    assert first_scraped_at is not None

    src2 = _src(TELEGRAM_EDITED_HTML)
    connect_all(test_db, [src2])
    process_pending(test_db, sources=[src2], limit=20)
    test_db.refresh(job)
    assert job.scraped_at is not None
    assert job.scraped_at >= first_scraped_at


def test_parse_does_not_fake_unknown_date_or_location(test_db):
    jn_client = MagicMock()
    jn_client.get.return_value = HttpResponse(
        ok=True, status_code=200, text=JOBNET_NO_DATE_NO_LOCATION_HTML, final_url="https://www.jobnet.com.kh/job/777"
    )
    raw_rows = list(jobnet.fetch(detail_urls=["https://www.jobnet.com.kh/job/777"], http_client=jn_client))
    assert len(raw_rows) == 1
    parsed = jobnet.parse(raw_rows[0])
    assert parsed.posted is None
    assert parsed.location is None

    values = normalize(parsed, raw_rows[0])
    assert values["posted_at"] is None
    assert values["normalized_location"] is None
    assert values["location"] == ""


def test_normalize_and_link_is_in_memory_only_zero_db_writes(test_db):
    test_db.add_all([Skill(name="Python", category="Technical"), Skill(name="FastAPI", category="Technical")])
    test_db.commit()

    bt_client = MagicMock()
    bt_client.get.return_value = HttpResponse(
        ok=True, status_code=200, text=BONGTHOM_JOB_HTML, final_url="https://www.bongthom.com/job_detail/55.html"
    )
    raw = list(bongthom.fetch(detail_urls=["https://www.bongthom.com/job_detail/55.html"], http_client=bt_client))[0]
    parsed = bongthom.parse(raw)
    values = normalize(parsed, raw)
    linked = link(test_db, values)

    assert len(linked["skill_ids"]) == 2
    assert test_db.query(Company).count() == 0
    assert test_db.query(JobListing).count() == 0
    assert test_db.query(JobSkill).count() == 0


def test_full_four_stage_dedup_single_vacancy_and_safe_rerun(test_db):
    test_db.add_all(
        [
            Skill(name="Python", category="Technical"),
            Skill(name="FastAPI", category="Technical"),
            Skill(name="PostgreSQL", category="Technical"),
        ]
    )
    test_db.commit()

    tg_client = MagicMock()
    tg_client.get.return_value = HttpResponse(ok=True, status_code=200, text=TELEGRAM_CHANNEL_HTML, final_url="https://t.me/s/camhr_jobs")
    bt_client = MagicMock()
    bt_client.get.return_value = HttpResponse(
        ok=True, status_code=200, text=BONGTHOM_JOB_HTML, final_url="https://www.bongthom.com/job_detail/55.html"
    )

    tg_src = types.SimpleNamespace(
        NAME="telegram",
        parse=telegram.parse,
        fetch=lambda since=None: telegram.fetch(channels=["camhr_jobs"], http_client=tg_client),
    )
    bt_src = types.SimpleNamespace(
        NAME="bongthom",
        parse=bongthom.parse,
        fetch=lambda since=None: bongthom.fetch(detail_urls=["https://www.bongthom.com/job_detail/55.html"], http_client=bt_client),
    )

    connect_all(test_db, [tg_src, bt_src])
    summary1 = process_pending(test_db, sources=[tg_src, bt_src], limit=20)
    assert summary1["processed"] == 1
    assert summary1["duplicates"] == 1
    assert test_db.query(JobListing).count() == 1

    job = test_db.query(JobListing).one()
    assert job.posted_at == date(2026, 11, 18)  # earliest post wins

    reset_count = reset_to_pending(test_db)
    assert reset_count == 2
    summary2 = process_pending(test_db, sources=[tg_src, bt_src], limit=20)
    assert summary2["scanned"] == 2
    assert test_db.query(JobListing).count() == 1
